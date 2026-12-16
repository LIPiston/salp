import 'shortcut_dispatch.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../core/appearance.dart';
import '../core/connection.dart';
import '../core/terminal_search.dart';
import '../core/shell_history.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'mcp_execution_overlay.dart';
import 'terminal_scroll_activity.dart';

/// Owns terminal focus, selection, search and guarded clipboard operations.
class TerminalPane extends StatefulWidget {
  const TerminalPane({
    super.key,
    required this.session,
    required this.appearance,
    required this.onWorkspaceKey,
    this.autofocus = true,
  });

  final TerminalSession session;
  final ValueNotifier<AppearanceSettings> appearance;
  final KeyEventResult Function(KeyEvent) onWorkspaceKey;
  final bool autofocus;

  @override
  State<TerminalPane> createState() => TerminalPaneState();
}

class TerminalPaneState extends State<TerminalPane> {
  final _scrollToken = TerminalScrollActivityToken();
  final _terminalKey = GlobalKey<TerminalViewState>();
  final _controller = TerminalController();
  final _scroll = ScrollController();
  final _terminalFocus = FocusNode();
  final _searchFocus = FocusNode();
  final _query = TextEditingController();
  Timer? _refresh;
  Timer? _scrollIdle;
  Timer? _copySelectionTimer;
  bool _scrollActive = false;
  bool _searching = false, _caseSensitive = false;
  bool _pasting = false, _menuOpen = false;
  bool _pointerSelection = false;
  int _focusGeneration = 0;
  List<BufferRangeLine> _matches = [];
  int _current = 0;
  String? _selectedSuggestion;
  (Size, AppearanceSettings, TextScaler)? _lastLayout;

  @override
  void initState() {
    super.initState();
    widget.session.terminal.addListener(_outputChanged);
    _controller.addListener(_selectionChanged);
    widget.session.terminal.onBell = _bell;
    _terminalFocus.addListener(_focusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.autofocus &&
          _terminalFocus.canRequestFocus &&
          ModalRoute.of(context)?.isCurrent == true) {
        _terminalFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _scrollIdle?.cancel();
    _copySelectionTimer?.cancel();
    // The element can still dispatch through its cached notification tree, so
    // a pane removed mid-scroll tells ancestor background surfaces to release
    // its token. The token is a bare identity object rather than this State, so
    // the notification retains nothing from the disposed widget.
    TerminalScrollActivityNotification(
      token: _scrollToken,
      active: false,
    ).dispatch(context);
    widget.session.terminal.removeListener(_outputChanged);
    _terminalFocus.removeListener(_focusChanged);
    _controller.clearSelection();
    _controller.removeListener(_selectionChanged);
    widget.session.terminal.onBell = null;
    _controller.dispose();
    _scroll.dispose();
    _terminalFocus.dispose();
    _searchFocus.dispose();
    _query.dispose();
    super.dispose();
  }

  void _bell() {
    if (widget.appearance.value.bellSound) {
      unawaited(SystemSound.play(SystemSoundType.alert));
    }
  }

  void _selectionChanged() {
    if (!widget.appearance.value.copyOnSelect ||
        !_pointerSelection ||
        _controller.selection == null) {
      return;
    }
    _copySelectionTimer?.cancel();
    _copySelectionTimer = Timer(const Duration(milliseconds: 180), () {
      _pointerSelection = false;
      unawaited(copySelection(restoreFocus: false));
    });
  }

  Future<void> showHistorySuggestions() async {
    if (!_available ||
        !widget.session.connected ||
        !widget.appearance.value.importShellHistory ||
        widget.appearance.value.autocompleteMode !=
            TerminalAutocomplete.shellHistory) {
      return;
    }
    final session = widget.session;
    final generation = session.input.generation;
    var prefix = '';
    _selectedSuggestion = null;
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) {
          final suggestions = ShellHistory.suggest(
            widget.appearance.value.shellHistory,
            prefix,
          );
          return AlertDialog(
            title: Text(context.l10n.themeAutocompleteTitle),
            content: SizedBox(
              width: 560,
              height: 300,
              child: Column(
                children: [
                  TextField(
                    key: const Key('terminal-history-suggestion-search'),
                    autofocus: true,
                    onChanged: (value) => update(() {
                      prefix = value;
                      _selectedSuggestion = null;
                    }),
                    decoration: InputDecoration(
                      hintText: context.l10n.themeAutocompleteSearchHint,
                      prefixIcon: const Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: suggestions.isEmpty
                        ? Center(
                            child: Text(
                              widget.appearance.value.shellHistory.isEmpty
                                  ? context.l10n.themeAutocompleteNoHistory
                                  : context.l10n.auxTerminalNoMatches,
                            ),
                          )
                        : ListView.builder(
                            itemCount: suggestions.length,
                            itemBuilder: (context, index) {
                              final candidate = suggestions[index];
                              return ListTile(
                                dense: true,
                                selected: candidate == _selectedSuggestion,
                                title: Text(
                                  candidate,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                onTap: () => update(
                                  () => _selectedSuggestion = candidate,
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(context.l10n.auxCommonCancel),
              ),
              FilledButton(
                key: const Key('terminal-history-suggestion-insert'),
                onPressed: _selectedSuggestion == null
                    ? null
                    : () => Navigator.pop(dialogContext, _selectedSuggestion),
                child: Text(context.l10n.themeAutocompleteInsert),
              ),
            ],
          );
        },
      ),
    );
    if (selected == null ||
        !_available ||
        !session.connected ||
        !identical(widget.session, session) ||
        session.input.generation != generation) {
      return;
    }
    if (!selected.startsWith(prefix)) return;
    await session.send(selected.substring(prefix.length));
    _terminalFocus.requestFocus();
  }

  void _focusChanged() {
    // Leaving and returning to a pane must not revive an old clipboard read.
    if (!_terminalFocus.hasFocus) _focusGeneration++;
  }

  bool get _available =>
      mounted &&
      !widget.session.closed &&
      !widget.session.input.locked &&
      ModalRoute.of(context)?.isCurrent == true;

  bool get canCopy => _available && _controller.selection != null;
  bool get canPaste => _available && widget.session.connected;

  void focusInput() {
    if (_available && _terminalFocus.canRequestFocus) {
      _terminalFocus.requestFocus();
    }
  }

  String _shortcutLabel(String id) {
    final apple = Platform.isMacOS || Platform.isIOS;
    final key = switch (id) {
      'terminal-copy' => 'C',
      'terminal-paste' => 'V',
      _ => 'A',
    };
    final defaults = apple
        ? [
            ['Cmd', key],
            ['Cmd', 'Shift', key],
          ]
        : [
            ['Ctrl', 'Shift', key],
          ];
    final settings = widget.appearance.value;
    final keys = configuredShortcuts(settings)
        .alternatives(id, defaults)
        .map((binding) => binding.chords.join('+'))
        .join(' / ');
    return settings.shortcutPrefixMode ? 'Ctrl+B → $keys' : keys;
  }

  String get copyShortcut => _shortcutLabel('terminal-copy');
  String get pasteShortcut => _shortcutLabel('terminal-paste');
  String get selectShortcut => _shortcutLabel('terminal-select-all');

  void _feedback(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.removeCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> copySelection({bool restoreFocus = true}) async {
    if (!_available) return;
    final selection = _controller.selection;
    if (restoreFocus) _terminalFocus.requestFocus();
    if (selection == null) {
      if (restoreFocus) _feedback(context.l10n.auxTerminalSelectFirst);
      return;
    }
    final session = widget.session;
    final generation = session.input.generation;
    final text = session.terminal.buffer.getText(selection);
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted &&
          _available &&
          identical(widget.session, session) &&
          session.input.generation == generation) {
        _feedback(context.l10n.auxTerminalCopied);
      }
    } catch (_) {
      if (mounted && _available && session.input.generation == generation) {
        _feedback(context.l10n.auxTerminalClipboardWriteFailed);
      }
    }
  }

  Future<void> pasteClipboard() async {
    if (!canPaste || _pasting) return;
    _pasting = true;
    final session = widget.session;
    final generation = session.input.generation;
    final focusGeneration = _focusGeneration;
    _terminalFocus.requestFocus();
    bool current() =>
        canPaste &&
        identical(widget.session, session) &&
        session.input.generation == generation &&
        _focusGeneration == focusGeneration &&
        _terminalFocus.hasFocus;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!current()) return;
      if (!mounted) return;
      final text = data?.text;
      if (text == null || text.isEmpty) {
        _feedback(context.l10n.auxTerminalClipboardEmpty);
        return;
      }
      session.executions.endInteractive();
      session.terminal.paste(text);
      _controller.clearSelection();
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    } catch (_) {
      if (mounted && current()) {
        _feedback(context.l10n.auxTerminalClipboardReadFailed);
      }
    } finally {
      _pasting = false;
    }
  }

  void selectAllOutput() {
    if (!_available) return;
    if (_searching) _closeSearch();
    final buffer = widget.session.terminal.buffer;
    var last = buffer.height - 1;
    while (last >= 0 && buffer.lines[last].getTrimmedLength() == 0) {
      last--;
    }
    if (last < 0) {
      _controller.clearSelection();
    } else {
      _controller.setSelection(
        buffer.createAnchor(0, 0),
        buffer.createAnchor(buffer.lines[last].getTrimmedLength(), last),
        mode: SelectionMode.line,
      );
    }
    _terminalFocus.requestFocus();
  }

  PopupMenuItem<String> _menuItem(
    String value,
    String label,
    String shortcut, {
    bool enabled = true,
  }) => PopupMenuItem(
    value: value,
    enabled: enabled,
    child: Row(
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: SalpTokens.space4),
        Text(shortcut, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );

  Future<void> _contextMenu(Offset position) async {
    if (!_available || _menuOpen) return;
    _menuOpen = true;
    final session = widget.session;
    final generation = session.input.generation;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final local = overlay.globalToLocal(position);
    try {
      final action = await showMenu<String>(
        context: context,
        position: RelativeRect.fromSize(
          Rect.fromLTWH(local.dx, local.dy, 0, 0),
          overlay.size,
        ),
        items: [
          _menuItem(
            'copy',
            context.l10n.auxTerminalCopy,
            copyShortcut,
            enabled: canCopy,
          ),
          _menuItem(
            'paste',
            context.l10n.auxTerminalPaste,
            pasteShortcut,
            enabled: canPaste,
          ),
          _menuItem('all', context.l10n.auxTerminalSelectAll, selectShortcut),
          const PopupMenuDivider(),
          _menuItem('search', context.l10n.auxTerminalSearch, 'Ctrl+Shift+F'),
        ],
      );
      if (!_available ||
          !identical(widget.session, session) ||
          generation != session.input.generation) {
        return;
      }
      switch (action) {
        case 'copy':
          await copySelection();
        case 'paste':
          await pasteClipboard();
        case 'all':
          selectAllOutput();
        case 'search':
          toggleSearch();
        default:
          _terminalFocus.requestFocus();
      }
    } finally {
      _menuOpen = false;
    }
  }

  void _secondaryTap(TapUpDetails details) {
    if (widget.appearance.value.rightClickPaste) {
      unawaited(pasteClipboard());
    } else {
      unawaited(_contextMenu(details.globalPosition));
    }
  }

  void toggleSearch() {
    if (_searching) {
      _searchFocus.requestFocus();
      _query.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _query.text.length,
      );
      return;
    }
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searching) {
        _searchFocus.requestFocus();
        _find();
      }
    });
  }

  void _closeSearch() {
    _refresh?.cancel();
    _controller.clearSelection();
    setState(() => _searching = false);
    _terminalFocus.requestFocus();
  }

  void _outputChanged() {
    if (!_searching || _query.text.isEmpty || _refresh?.isActive == true) {
      return;
    }
    // A fixed throttle still updates during an unbroken stream of output.
    _refresh = Timer(
      const Duration(milliseconds: 180),
      () => _find(keepCurrent: true),
    );
  }

  void _scrollChanged(ScrollNotification notification) {
    if (notification is ScrollEndNotification) {
      _scheduleScrollIdle();
      return;
    }
    if (notification is! ScrollStartNotification &&
        notification is! ScrollUpdateNotification &&
        notification is! OverscrollNotification) {
      return;
    }
    _setScrollActive(true);
    _scheduleScrollIdle();
  }

  void _setScrollActive(bool active) {
    if (!mounted || _scrollActive == active) return;
    _scrollActive = active;
    TerminalScrollActivityNotification(
      token: _scrollToken,
      active: active,
    ).dispatch(context);
  }

  void _scheduleScrollIdle() {
    _scrollIdle?.cancel();
    // Keep the degraded frame path through pauses between drag updates, then
    // restore the user's blur once the viewport has been still briefly.
    _scrollIdle = Timer(
      const Duration(milliseconds: 180),
      () => _setScrollActive(false),
    );
  }

  void _find({bool keepCurrent = false, bool reveal = false}) {
    if (!mounted || !_searching) return;
    final old = keepCurrent ? _controller.selection : null;
    final matches = searchTerminal(
      widget.session.terminal,
      _query.text,
      caseSensitive: _caseSensitive,
    );
    setState(() {
      _matches = matches;
      final retained = old == null
          ? -1
          : matches.indexWhere((range) => range == old);
      _current = retained >= 0
          ? retained
          : keepCurrent && matches.isNotEmpty
          ? _current.clamp(0, matches.length - 1)
          : 0;
    });
    _select(scroll: !keepCurrent || reveal);
  }

  void _step(int delta) {
    if (_matches.isEmpty) return;
    setState(() => _current = (_current + delta) % _matches.length);
    _select();
  }

  void _select({bool scroll = true}) {
    if (_matches.isEmpty) {
      _controller.clearSelection();
      return;
    }
    final match = _matches[_current];
    final buffer = widget.session.terminal.buffer;
    _controller.setSelection(
      buffer.createAnchorFromOffset(match.begin),
      buffer.createAnchorFromOffset(match.end),
    );
    if (!scroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_searching || !_scroll.hasClients) return;
      final height = _terminalKey.currentState?.renderTerminal.lineHeight;
      if (height == null) return;
      _scroll.jumpTo(
        (match.begin.y * height - _scroll.position.viewportDimension / 2).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        ),
      );
    });
  }

  KeyEventResult _key(KeyEvent event) {
    final workspace = widget.onWorkspaceKey(event);
    if (workspace != KeyEventResult.ignored) return workspace;
    final result = dispatchShortcuts(
      owner: widget.appearance,
      appearance: widget.appearance.value,
      l10n: context.l10n,
      event: event,
      actions: {
        'terminal-copy': () => unawaited(copySelection()),
        'terminal-paste': () => unawaited(pasteClipboard()),
        'terminal-paste-insert': () => unawaited(pasteClipboard()),
        'terminal-select-all': selectAllOutput,
        'terminal-search': toggleSearch,
        if (_searching) 'terminal-search-close': _closeSearch,
      },
    );
    if (result != KeyEventResult.ignored) return result;
    if (const SingleActivator(
      LogicalKeyboardKey.space,
      control: true,
      includeRepeats: false,
    ).accepts(event, HardwareKeyboard.instance)) {
      if (widget.appearance.value.autocompleteMode ==
          TerminalAutocomplete.disabled) {
        return KeyEventResult.ignored;
      }
      unawaited(showHistorySuggestions());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _searchBar() {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final controls = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          _query.text.isEmpty
              ? l10n.auxTerminalSearch
              : _matches.isEmpty
              ? l10n.auxTerminalNoMatches
              : '${_current + 1} / ${_matches.length}${_matches.length == 2000 ? '+' : ''}',
          key: const Key('terminal-search-count'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        IconButton(
          tooltip: l10n.auxTerminalCaseSensitive,
          isSelected: _caseSensitive,
          onPressed: () {
            setState(() => _caseSensitive = !_caseSensitive);
            _find();
          },
          icon: const Icon(Icons.text_fields, size: 20),
        ),
        IconButton(
          tooltip: l10n.auxTerminalPreviousMatch,
          onPressed: _matches.isEmpty ? null : () => _step(-1),
          icon: const Icon(Icons.keyboard_arrow_up),
        ),
        IconButton(
          tooltip: l10n.auxTerminalNextMatch,
          onPressed: _matches.isEmpty ? null : () => _step(1),
          icon: const Icon(Icons.keyboard_arrow_down),
        ),
        IconButton(
          tooltip: l10n.auxTerminalCloseSearch,
          onPressed: _closeSearch,
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    );
    final input = TextField(
      key: const Key('terminal-search-input'),
      controller: _query,
      focusNode: _searchFocus,
      onChanged: (_) => _find(),

      decoration: InputDecoration(
        hintText: l10n.auxTerminalSearchHint,
        prefixIcon: const Icon(Icons.search, size: 20),
        isDense: true,
      ),
    );
    return Focus(
      onKeyEvent: (_, event) => dispatchShortcuts(
        owner: widget.appearance,
        appearance: widget.appearance.value,
        l10n: l10n,
        event: event,
        actions: {
          'terminal-search-close': _closeSearch,
          'terminal-search-next': () => _step(1),
          'terminal-search-previous': () => _step(-1),
        },
      ),
      child: Container(
        color: colors.surfaceContainerLow,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 580 ||
                MediaQuery.textScalerOf(context).scale(14) > 20) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  input,
                  Align(alignment: Alignment.centerRight, child: controls),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: input),
                const SizedBox(width: 12),
                controls,
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AppearanceSettings>(
        valueListenable: widget.appearance,
        builder: (context, appearance, _) => LayoutBuilder(
          builder: (context, constraints) {
            final layout = (
              constraints.biggest,
              appearance,
              MediaQuery.textScalerOf(context),
            );
            if (_lastLayout != layout) {
              _lastLayout = layout;
              if (_searching) {
                // xterm reflows in layout without notifying output listeners.
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _find(keepCurrent: true, reveal: true),
                );
              }
            }
            return Column(
              children: [
                if (_searching) _searchBar(),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      _scrollChanged(notification);
                      return false;
                    },
                    // The MCP execution frames are painted over this same
                    // terminal by a foreground painter, so no row is added to
                    // this Column and selection, focus and scrolling are
                    // untouched.
                    child: McpExecutionOverlay(
                      session: widget.session,
                      terminalKey: _terminalKey,
                      scrollController: _scroll,
                      child: TerminalView(
                        widget.session.terminal,
                        key: _terminalKey,
                        controller: _controller,
                        scrollController: _scroll,
                        focusNode: _terminalFocus,
                        onKeyEvent: (_, event) {
                          if (event is KeyDownEvent) {
                            widget.session.executions.endInteractive();
                          }
                          return _key(event);
                        },
                        onTapDown: (_) => _pointerSelection = true,
                        onTapUp: (_, _) {
                          if (_controller.selection == null) {
                            _pointerSelection = false;
                          }
                        },
                        // Salp owns clipboard shortcuts and their async
                        // authority. Keep plain Ctrl+A/C/V available to
                        // shells and editors.
                        shortcuts: const {},
                        onSecondaryTapUp: (details, _) =>
                            _secondaryTap(details),
                        autofocus: widget.autofocus,
                        readOnly: !widget.session.connected,
                        deleteDetection: Platform.isAndroid,
                        padding: const EdgeInsets.all(12),
                        textStyle: salpTerminalStyle(appearance),
                        theme: salpTerminalTheme(
                          appearance,
                          brightness: Theme.of(context).brightness,
                        ),
                        backgroundOpacity: appearance.background.applies(true)
                            ? 0
                            : 1,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
}
