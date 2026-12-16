import '../core/media_preview.dart';
import 'media_preview.dart';
import '../core/shortcut_bindings.dart';
import 'shortcut_catalog.dart';
import 'shortcut_dispatch.dart';
import '../core/appearance.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../core/platform_files.dart';

import 'package:material_ui/material_ui.dart';

import '../core/local_browser.dart';
import '../core/file_association.dart';
import '../core/repository.dart';
import '../core/sftp_session.dart';
import '../core/sftp_browser.dart';
import '../core/sftp_trash.dart';
import '../core/sftp_browser_state.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'file_associations_dialog.dart';
import 'sftp_editor_dialog.dart';
import 'sftp_transfer_dialog.dart';
import 'sftp_trash_dialog.dart';

class SftpView extends StatefulWidget {
  const SftpView({
    super.key,
    required this.session,
    this.repository,
    this.onReconnect,
    this.workspaceActions,
    this.siblingSessions = const [],
  });
  final SftpSession session;
  final List<SftpSession> siblingSessions;
  final Repository? repository;
  final Widget? workspaceActions;
  final Future<void> Function()? onReconnect;
  @override
  State<SftpView> createState() => _SftpViewState();
}

class _SftpViewState extends State<SftpView> {
  Set<String> get selected => session.browser.selected;
  late final TextEditingController _filter;
  late final ScrollController _scroll;
  late final TextEditingController _localFilter;
  late final ScrollController _localScroll;
  final _pageFocus = FocusNode();
  final _filterFocus = FocusNode();
  final _localFilterFocus = FocusNode();
  bool _filterVisible = true;
  bool _localFilterVisible = true;
  List<SftpName>? _source;
  List<SftpName> _visible = [];
  List<LocalEntry>? _localSource;
  List<LocalEntry> _localVisible = [];
  SftpBrowserState get _browser => session.browser;
  LocalBrowser get _local => session.local;
  bool get _desktopLocal => !Platform.isAndroid;
  bool get _showHidden => _browser.showHidden;
  set _showHidden(bool value) => _browser.showHidden = value;
  SftpSort get _sort => _browser.sort;
  set _sort(SftpSort value) => _browser.sort = value;
  bool get _ascending => _browser.ascending;
  set _ascending(bool value) => _browser.ascending = value;
  bool get _queueCollapsed => _browser.queueCollapsed;
  set _queueCollapsed(bool value) => _browser.queueCollapsed = value;
  late int _browserRevision;
  late int _localRevision;
  String? _localPathSnapshot;
  bool _queuePanelOpen = false;
  late final Listenable _listenable;
  SftpSession get session => widget.session;
  bool get _canBrowse =>
      session.available && !session.loading && !session.connecting;
  bool get _canAct => _canBrowse && session.directoryReady;
  bool get _canLocalBrowse =>
      _desktopLocal && _local.available && !_local.loading;
  SftpPane get _pane => _desktopLocal ? _browser.pane : SftpPane.remote;
  List<SftpName> get _selectedFiles => _visible
      .where(
        (entry) =>
            selected.contains(sftpEntryKey(entry)) && canDownloadEntry(entry),
      )
      .toList();
  List<LocalEntry> get _selectedLocalFiles => _localVisible
      .where((entry) => entry.isFile && _local.selected.contains(entry.path))
      .toList();

  @override
  void initState() {
    super.initState();
    _browserRevision = _browser.revision;
    _localRevision = _local.revision;
    _localPathSnapshot = _local.path;
    _filter = TextEditingController(text: _browser.query);
    _localFilter = TextEditingController(text: _local.query);
    _scroll =
        ScrollController(
          initialScrollOffset: _browser.scrollOffset,
          keepScrollOffset: false,
        )..addListener(() {
          if (!session.closed && !session.locked) {
            _browser.scrollOffset = _scroll.offset;
          }
        });
    _localScroll =
        ScrollController(
          initialScrollOffset: _local.scrollOffset,
          keepScrollOffset: false,
        )..addListener(() {
          if (!_local.closed && !_local.locked) {
            _local.scrollOffset = _localScroll.offset;
          }
        });
    _listenable = Listenable.merge([session, _local]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_desktopLocal) unawaited(_ensureLocal());
      if (_pageFocus.canRequestFocus &&
          ModalRoute.of(context)?.isCurrent == true) {
        _pageFocus.requestFocus();
      }
    });
  }

  Future<void> _ensureLocal() async {
    if (!_desktopLocal || _local.initialized || _local.closed) return;
    try {
      await _local.ensureLoaded();
    } catch (_) {}
  }

  @override
  void dispose() {
    _filter.dispose();
    _scroll.dispose();
    _localFilter.dispose();
    _localScroll.dispose();
    _pageFocus.dispose();
    _filterFocus.dispose();
    _localFilterFocus.dispose();
    super.dispose();
  }

  void _resetScroll() {
    _browser.scrollOffset = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _syncFiles({bool force = false}) {
    if (_browserRevision != _browser.revision) {
      _browserRevision = _browser.revision;
      _filter.text = _browser.query;
      _queuePanelOpen = false;
      _resetScroll();
      force = true;
    }
    if (!listEquals(_browser.selectionPath, session.path)) {
      selected.clear();
      _browser.selectionPath = Uint8List.fromList(session.path);
      _resetScroll();
    }
    if (!force && identical(_source, session.entries)) return;
    _source = session.entries;
    _visible = browseSftpEntries(
      session.entries,
      query: _filter.text,
      showHidden: _showHidden,
      sort: _sort,
      ascending: _ascending,
    );
    final valid = _visible.where(canDownloadEntry).map(sftpEntryKey).toSet();
    selected.retainAll(valid);
    if (_browser.focused != null && !valid.contains(_browser.focused)) {
      _browser.focused = null;
    }
  }

  void _changeView(VoidCallback change) => setState(() {
    change();
    _browser.query = _filter.text;
    _resetScroll();
    _syncFiles(force: true);
  });

  void _resetLocalScroll() {
    _local.scrollOffset = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _localScroll.hasClients) _localScroll.jumpTo(0);
    });
  }

  void _syncLocal({bool force = false}) {
    if (_localRevision != _local.revision) {
      _localRevision = _local.revision;
      _localFilter.text = _local.query;
      _resetLocalScroll();
      force = true;
    }
    if (_localPathSnapshot != _local.path) {
      _localPathSnapshot = _local.path;
      _resetLocalScroll();
      force = true;
    }
    if (!force && identical(_localSource, _local.entries)) return;
    _localSource = _local.entries;
    _localVisible = browseLocalEntries(
      _local.entries,
      query: _localFilter.text,
      showHidden: _local.showHidden,
      sort: _local.sort,
      ascending: _local.ascending,
    );
    final valid = _localVisible
        .where((entry) => entry.isFile)
        .map((entry) => entry.path)
        .toSet();
    _local.selected.retainAll(valid);
    if (_local.focused != null &&
        !_localVisible.any((entry) => entry.path == _local.focused)) {
      _local.focused = null;
    }
  }

  void _changeLocalView(VoidCallback change) => setState(() {
    change();
    _local.query = _localFilter.text;
    _resetLocalScroll();
    _syncLocal(force: true);
  });

  bool get _textInputActive {
    final primary = FocusManager.instance.primaryFocus?.context;
    if (primary == null) return false;
    return primary.widget is EditableText ||
        primary.findAncestorStateOfType<EditableTextState>() != null;
  }

  void _focusFilter(bool local) {
    if (local) {
      _localFilterFocus.requestFocus();
      _localFilter.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _localFilter.text.length,
      );
    } else {
      _filterFocus.requestFocus();
      _filter.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _filter.text.length,
      );
    }
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (session.closed ||
        session.locked ||
        ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    final appearance =
        widget.repository?.appearance.value ?? const AppearanceSettings();
    final prefix = ShortcutPrefix.of(widget.repository?.appearance ?? this);
    if (prefix.prepare(event, appearance.shortcutPrefixMode)) {
      return KeyEventResult.handled;
    }
    if (!prefix.eligible) return KeyEventResult.ignored;
    final bindings = configuredShortcuts(appearance);
    bool accepts(String id) {
      final entry = shortcutCatalog(context.l10n).firstWhere((e) => e.id == id);
      return bindings.matches(
        id,
        entry.pcChords,
        event,
        HardwareKeyboard.instance,
      );
    }

    final localPane = _pane == SftpPane.local;
    if (accepts('files-filter')) {
      if (localPane) {
        if (_localFilterVisible) {
          _focusFilter(true);
        } else {
          unawaited(_localFilterDialog());
        }
      } else if (_filterVisible) {
        _focusFilter(false);
      } else {
        unawaited(_filterDialog());
      }
      return KeyEventResult.handled;
    }
    if (accepts('files-clear-filter')) {
      if (localPane) {
        if (_localFilter.text.isNotEmpty) {
          _changeLocalView(_localFilter.clear);
          return KeyEventResult.handled;
        }
        if (_localFilterFocus.hasFocus) {
          _pageFocus.requestFocus();
          return KeyEventResult.handled;
        }
      } else {
        if (_filter.text.isNotEmpty) {
          _changeView(_filter.clear);
          return KeyEventResult.handled;
        }
        if (_filterFocus.hasFocus) {
          _pageFocus.requestFocus();
          return KeyEventResult.handled;
        }
      }
    }
    // Text fields keep their own editing shortcuts; only the shortcuts above
    // intentionally apply while a filter is focused.
    if (_textInputActive) return KeyEventResult.ignored;
    if (accepts('files-open')) {
      final focused = localPane ? _local.focused : _browser.focused;
      if (focused != null) {
        unawaited(act(_openFocused));
        return KeyEventResult.handled;
      }
    }
    Future<void> Function()? action;
    if (localPane) {
      if (!_canLocalBrowse) return KeyEventResult.ignored;
      if (accepts('files-go-to')) {
        action = _goToLocal;
      } else if (accepts('files-refresh')) {
        action = _local.refresh;
      } else if (accepts('files-back')) {
        action = _local.goBack;
      } else if (accepts('files-forward')) {
        action = _local.goForward;
      } else if (accepts('files-parent')) {
        action = _local.parent;
      }
    } else {
      if (!_canBrowse) return KeyEventResult.ignored;
      if (accepts('files-go-to')) {
        action = _goTo;
      } else if (accepts('files-refresh')) {
        action = () => session.list(session.path);
      } else if (accepts('files-back')) {
        action = session.goBack;
      } else if (accepts('files-forward')) {
        action = session.goForward;
      } else if (accepts('files-parent')) {
        action = session.parent;
      }
    }
    if (action == null) return KeyEventResult.ignored;
    unawaited(act(action));
    return KeyEventResult.handled;
  }

  Future<void> _keyboardHelp() async {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.filesKeyboardShortcutsTitle),
        content: SingleChildScrollView(
          child: Text(context.l10n.filesKeyboardShortcutsBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.filesClose),
          ),
        ],
      ),
    );
    // The menu button can disappear when the responsive toolbar changes.
    // Return focus to the persistent page, not to that transient control.
    if (mounted &&
        _pageFocus.canRequestFocus &&
        ModalRoute.of(context)?.isCurrent == true) {
      _pageFocus.requestFocus();
    }
  }

  void _setPane(SftpPane pane) {
    if (!_desktopLocal && pane == SftpPane.local) return;
    if (_browser.pane == pane) return;
    setState(() => _browser.pane = pane);
    if (_pageFocus.canRequestFocus) _pageFocus.requestFocus();
  }

  void _focusEntry(SftpPane pane, String key) {
    if (!_desktopLocal) pane = SftpPane.remote;
    final current = pane == SftpPane.local ? _local.focused : _browser.focused;
    if (_browser.pane == pane && current == key) return;
    setState(() {
      _browser.pane = pane;
      if (pane == SftpPane.local) {
        _local.focused = key;
      } else {
        _browser.focused = key;
      }
    });
  }

  void _selectRemote(SftpName entry) {
    final key = sftpEntryKey(entry);
    setState(() {
      _browser.pane = SftpPane.remote;
      _browser.focused = key;
      if (canDownloadEntry(entry) && !selected.contains(key)) {
        selected.add(key);
      }
    });
  }

  void _selectLocal(LocalEntry entry) {
    setState(() {
      _browser.pane = SftpPane.local;
      _local.focused = entry.path;
      if (entry.isFile && !_local.selected.contains(entry.path)) {
        _local.selected.add(entry.path);
      }
    });
  }

  KeyEventResult _rowKey(
    KeyEvent event, {
    required VoidCallback open,
    required VoidCallback toggle,
  }) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final appearance =
        widget.repository?.appearance.value ?? const AppearanceSettings();
    final prefix = ShortcutPrefix.of(widget.repository?.appearance ?? this);
    if (prefix.prepare(event, appearance.shortcutPrefixMode)) {
      return KeyEventResult.handled;
    }
    if (!prefix.eligible) return KeyEventResult.ignored;
    if (configuredShortcuts(appearance).matches(
      'files-open',
      const [
        ['Enter'],
      ],
      event,
      HardwareKeyboard.instance,
    )) {
      open();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      toggle();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _openFocused() async {
    if (_pane == SftpPane.local) {
      final path = _local.focused;
      if (path == null) return;
      final entry = _local.entries
          .where((entry) => entry.path == path)
          .firstOrNull;
      if (entry != null) await _openLocalEntry(entry);
      return;
    }
    final key = _browser.focused;
    if (key == null) return;
    final entry = session.entries
        .where((entry) => sftpEntryKey(entry) == key)
        .firstOrNull;
    if (entry != null) await _openRemoteEntry(entry);
  }

  Future<void> _openRemoteEntry(SftpName entry) async {
    if (!_canAct) throw StateError(context.l10n.filesSessionUnavailable);
    if (entry.attr.isDirectory && !entry.attr.isSymbolicLink) {
      selected.clear();
      await session.list(remoteChild(session.path, entry.filenameBytes));
      return;
    }
    final rule = _association(remoteLabel(entry.filenameBytes));
    if (rule != null && canDownloadEntry(entry)) {
      final check = session.captureAction();
      final localCheck = _local.captureAction();
      final repo = widget.repository!;
      final authority = repo.epoch;
      var directory = _local.path;
      directory ??= await _chooseLocalDirectory();
      if (directory == null || !mounted) return;
      check();
      repo.checkAuthority(authority);
      _associationMessage(context.l10n.filesAssociationDownloading);
      session.download(
        entry,
        directory,
        conflict,
        onComplete: (path) async {
          await _launchAssociated(rule, path, () {
            check();
            localCheck();
            repo.checkAuthority(authority);
          });
        },
      );
      return;
    }
    await preview(entry);
  }

  Future<void> _openLocalEntry(LocalEntry entry) async {
    if (entry.isDirectory) {
      await _local.open(entry.path);
      return;
    }
    if (entry.isFile) {
      final rule = _association(entry.name);
      if (rule != null) {
        final check = _local.captureAction();
        final repo = widget.repository!;
        final authority = repo.epoch;
        await _launchAssociated(rule, entry.path, () {
          check();
          repo.checkAuthority(authority);
        });
        return;
      }
      await _previewLocal(entry);
      return;
    }
    throw StateError(context.l10n.filesLinkNotOpenable);
  }

  FileAssociation? _association(String name) => _desktopLocal
      ? FileAssociation.match(widget.repository?.fileAssociations ?? [], name)
      : null;

  void _associationMessage(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _launchAssociated(
    FileAssociation rule,
    String path,
    void Function() authorize,
  ) async {
    if (!mounted) return;
    try {
      await rule.open(path, authorize: authorize);
      if (mounted) _associationMessage(context.l10n.filesAssociationOpened);
    } catch (_) {
      if (mounted) _associationMessage(context.l10n.filesAssociationOpenFailed);
    }
  }

  Future<void> _configureAssociations() async {
    final repo = widget.repository;
    if (repo == null || !_desktopLocal) return;
    await showDialog<void>(
      context: context,
      builder: (_) => FileAssociationsDialog(repository: repo),
    );
  }

  Future<void> _goTo() => act(() async {
    final check = session.captureNavigation();
    // Invalid UTF-8 paths remain byte-exact; their escaped display label is
    // never used as a default operation path.
    String initial;
    try {
      initial = utf8.decode(session.path);
    } catch (_) {
      initial = '';
    }
    final path = await textDialog(
      context,
      context.l10n.filesGoToDirectoryTitle,
      initial: initial,
    );
    if (path == null || !mounted) return;
    check();
    await session.goTo(path);
  });

  Future<void> _goToLocal() => act(() async {
    final check = _local.captureAction();
    final path = await textDialog(
      context,
      context.l10n.filesGoToLocalTitle,
      initial: _local.path ?? '',
    );
    if (path == null || !mounted) return;
    check();
    await _local.open(path);
  });

  Future<void> _filterDialog() async {
    final revision = _browser.revision;
    final query = await textDialog(
      context,
      context.l10n.filesFilterRemoteTitle,
      initial: _filter.text,
    );
    if (query == null ||
        !mounted ||
        session.closed ||
        session.locked ||
        revision != _browser.revision) {
      return;
    }
    _changeView(() => _filter.text = query);
  }

  Future<void> _localFilterDialog() async {
    final check = _local.captureAction();
    final revision = _local.revision;
    final query = await textDialog(
      context,
      context.l10n.filesFilterLocalTitle,
      initial: _localFilter.text,
    );
    if (query == null || !mounted) return;
    check();
    if (revision != _local.revision) return;
    _changeLocalView(() => _localFilter.text = query);
  }

  Future<String?> _chooseLocalDirectory() async {
    final check = _local.captureAction();
    final destination = await PlatformFiles.pickDirectory();
    final directory = destination?.scheme == 'file'
        ? destination!.toFilePath()
        : null;
    if (directory == null || !mounted) return null;
    check();
    await _local.open(directory);
    if (_local.error != null) return null;
    return _local.path;
  }

  Future<void> _chooseLocalFolder() => act(() async {
    await _chooseLocalDirectory();
  });

  Future<void> _uploadLocalSelection() async {
    final check = session.captureAction();
    final files = _selectedLocalFiles.toList();
    if (files.isEmpty) return;
    check();
    for (final file in files) {
      session.uploadLocal(file, conflict);
    }
  }

  Future<void> _transferSelection() async {
    final check = session.captureAction();
    final entries = _selectedFiles.toList();
    if (entries.isEmpty) return;
    final destination = await selectTransferDestination(
      context,
      session,
      widget.siblingSessions,
      entries.length,
    );
    if (destination == null || !mounted) return;
    check();
    if (!widget.siblingSessions.contains(destination)) return;
    session.transferTo(destination, entries, conflict);
  }

  Future<void> act(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.filesOperationFailed)),
        );
      }
    }
  }

  Future<ConflictChoice> conflict(String name) async =>
      await showDialog<ConflictChoice>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.filesConflictTitle),
          content: Text(context.l10n.filesConflictBody(name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, ConflictChoice.skip),
              child: Text(context.l10n.filesSkip),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, ConflictChoice.keepBoth),
              child: Text(context.l10n.filesKeepBoth),
            ),
          ],
        ),
      ) ??
      ConflictChoice.skip;
  Future<void> download(List<SftpName> entries) async {
    if (entries.isEmpty) return;
    final check = session.captureAction();
    if (Platform.isAndroid) {
      final directory = await PlatformFiles.chooseAndroidDirectory();
      if (directory == null || !mounted) return;
      check();
      for (final entry in entries.where(canDownloadEntry)) {
        session.downloadAndroid(entry, directory, conflict);
      }
      return;
    }
    var directory = _local.path;
    if (directory == null) {
      directory = await _chooseLocalDirectory();
      if (directory == null || !mounted) return;
    }
    check();
    for (final entry in entries.where(canDownloadEntry)) {
      session.download(entry, directory, conflict);
    }
  }

  Future<void> preview(SftpName entry) async {
    final name = remoteLabel(entry.filenameBytes);
    if (mediaPreviewKind(name) != null) {
      final bytes = await session.preview(entry, media: true);
      if (mounted && !session.locked && !session.closed) {
        await showMediaPreview(context, name, bytes);
      }
      return;
    }
    final file = session.editorFile(entry);
    final snapshot = await file.read();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SftpEditorDialog(
        title: remoteLabel(entry.filenameBytes),
        file: file,
        snapshot: snapshot,
        session: session,
      ),
    );
  }

  Future<void> _previewLocal(LocalEntry entry) async {
    if (mediaPreviewKind(entry.name) != null) {
      final bytes = await _local.preview(entry, media: true);
      if (mounted && !session.locked && !session.closed) {
        await showMediaPreview(context, entry.name, bytes);
      }
      return;
    }
    final bytes = await _local.preview(entry);
    if (!mounted) return;
    await _showPreview(entry.name, bytes);
  }

  Future<void> _showPreview(String title, Uint8List bytes) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 720,
          height: 480,
          child: SingleChildScrollView(
            child: SelectableText(
              utf8.decode(bytes, allowMalformed: true),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.filesClose),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _pageFocus,
    onKeyEvent: (_, event) => _onKey(event),
    child: Listener(
      onPointerDown: (_) {
        if (!_pageFocus.hasFocus) _pageFocus.requestFocus();
      },
      child: ListenableBuilder(
        listenable: _listenable,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            _syncFiles();
            _syncLocal();
            _filterVisible = constraints.maxHeight >= 420;
            _localFilterVisible = constraints.maxHeight >= 420;
            final textScale =
                MediaQuery.textScalerOf(context).scale(
                  Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14,
                ) /
                14;
            final compact = constraints.maxWidth < 960 * textScale;
            final dual = _desktopLocal && !compact;
            final narrow = constraints.maxWidth < 280;
            final queueListHeight = _queueListHeight(
              constraints.maxHeight,
              compact,
            );
            final crampedQueue =
                session.jobs.isNotEmpty && queueListHeight < 32;
            final queuePanelOpen = crampedQueue && _queuePanelOpen;
            final active = _pane;
            final localActive = _desktopLocal && active == SftpPane.local;
            final toolbar = localActive
                ? _localToolbar(
                    context,
                    compact,
                    narrow,
                    short: constraints.maxHeight < 360,
                  )
                : _toolbar(
                    context,
                    compact,
                    narrow,
                    short: constraints.maxHeight < 360,
                  );
            final localPane = _desktopLocal
                ? _localPane(
                    context,
                    compact: compact,
                    dual: dual,
                    showFilter: _localFilterVisible,
                    availableHeight: constraints.maxHeight,
                  )
                : const SizedBox.shrink();
            final remotePane = _remotePane(
              context,
              compact: compact,
              dual: dual,
              showFilter: _filterVisible,
              availableHeight: constraints.maxHeight,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_desktopLocal && !dual && constraints.maxHeight >= 360)
                  _paneSwitch(context, compact, narrow),
                toolbar,
                Expanded(
                  child: queuePanelOpen
                      ? _transferQueuePanel(context, compact)
                      : dual
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: localPane),
                            VerticalDivider(
                              width: 1,
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                            Expanded(child: remotePane),
                          ],
                        )
                      : localActive
                      ? localPane
                      : remotePane,
                ),
                if (session.jobs.isNotEmpty && !queuePanelOpen)
                  _transferQueue(
                    context,
                    compact,
                    maxListHeight: queueListHeight,
                    cramped: crampedQueue,
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _paneSwitch(BuildContext context, bool compact, bool narrow) {
    final colors = Theme.of(context).colorScheme;
    final height = compact
        ? SalpTokens.controlTouch
        : SalpTokens.controlDesktop;
    Widget tab(SftpPane pane, String label, IconData icon) {
      final active = _browser.pane == pane;
      return Expanded(
        child: Material(
          color: active
              ? colors.primaryContainer.withValues(
                  alpha: SalpTokens.selectionAlpha,
                )
              : Colors.transparent,
          child: InkWell(
            key: Key(
              pane == SftpPane.local
                  ? 'sftp-pane-local-tab'
                  : 'sftp-pane-remote-tab',
            ),
            onTap: () => _setPane(pane),
            child: SizedBox(
              height: height,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: active
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                  ),
                  if (!narrow || active) ...[
                    const SizedBox(width: SalpTokens.space2),
                    Text(
                      label,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: active
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const Key('sftp-pane-switch'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: narrow ? SalpTokens.space1 : SalpTokens.space2,
        vertical: SalpTokens.space1,
      ),
      child: Row(
        children: [
          tab(
            SftpPane.local,
            context.l10n.filesLocalTab,
            Icons.computer_outlined,
          ),
          tab(
            SftpPane.remote,
            context.l10n.filesRemoteTab,
            Icons.cloud_outlined,
          ),
        ],
      ),
    );
  }

  Widget _paneHeader(BuildContext context, SftpPane pane) {
    final colors = Theme.of(context).colorScheme;
    final active = _browser.pane == pane;
    final label = pane == SftpPane.local
        ? context.l10n.filesLocalPaneTitle
        : context.l10n.filesRemotePaneTitle;
    final icon = pane == SftpPane.local
        ? Icons.computer_outlined
        : Icons.cloud_outlined;
    return Material(
      color: active
          ? colors.primaryContainer.withValues(alpha: SalpTokens.selectionAlpha)
          : colors.surfaceContainer,
      child: InkWell(
        key: Key(
          pane == SftpPane.local
              ? 'sftp-local-pane-header'
              : 'sftp-remote-pane-header',
        ),
        onTap: () => _setPane(pane),
        child: Container(
          height: SalpTokens.space8,
          padding: const EdgeInsets.symmetric(horizontal: SalpTokens.space3),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? colors.primary : colors.outlineVariant,
                width: active ? 2 : 1,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: SalpTokens.space2),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: active ? colors.primary : colors.onSurfaceVariant,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _remotePane(
    BuildContext context, {
    required bool compact,
    required bool dual,
    required bool showFilter,
    required double availableHeight,
  }) => Listener(
    key: const Key('sftp-remote-pane'),
    onPointerDown: (_) {
      if (_browser.pane != SftpPane.remote) _setPane(SftpPane.remote);
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dual) _paneHeader(context, SftpPane.remote),
        if (session.loading || session.connecting)
          const LinearProgressIndicator(),
        if (session.error != null || session.phase == SftpPhase.reconnecting)
          _errorBanner(context, compact, condensed: availableHeight < 420),
        Expanded(child: _fileArea(context, compact, showFilter: showFilter)),
      ],
    ),
  );

  Widget _localPane(
    BuildContext context, {
    required bool compact,
    required bool dual,
    required bool showFilter,
    required double availableHeight,
  }) => Listener(
    key: const Key('sftp-local-pane'),
    onPointerDown: (_) {
      if (_browser.pane != SftpPane.local) _setPane(SftpPane.local);
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dual) _paneHeader(context, SftpPane.local),
        if (_local.error != null && _local.entries.isNotEmpty)
          _localErrorBanner(context, compact, condensed: availableHeight < 420),
        Expanded(
          child: _localFileArea(context, compact, showFilter: showFilter),
        ),
      ],
    ),
  );

  Widget _localToolbar(
    BuildContext context,
    bool compact,
    bool narrow, {
    bool short = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final controlSize = narrow
        ? 40.0
        : compact
        ? SalpTokens.controlTouch
        : SalpTokens.controlDesktop;
    final horizontalPadding = narrow
        ? SalpTokens.space2
        : compact
        ? SalpTokens.space3
        : SalpTokens.space4;
    final pathGap = narrow ? SalpTokens.space1 : SalpTokens.space2;
    final canBrowse = _canLocalBrowse;
    final path = _PathField(
      path: _local.path ?? '',
      height: controlSize,
      narrow: narrow,
      onOpen: _local.available ? _goToLocal : null,
      emptyLabel: context.l10n.filesChooseLocalFolder,
      copyTooltip: context.l10n.filesCopyLocalPath,
      openTooltip: context.l10n.filesGoToLocalDirectory,
      canCopy: _local.path != null,
    );
    final back = IconButton(
      tooltip: context.l10n.filesBack,
      onPressed: _local.canGoBack ? () => act(_local.goBack) : null,
      icon: const Icon(Icons.arrow_back),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final forward = IconButton(
      tooltip: context.l10n.filesForward,
      onPressed: _local.canGoForward ? () => act(_local.goForward) : null,
      icon: const Icon(Icons.arrow_forward),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final up = IconButton(
      tooltip: context.l10n.filesParent,
      onPressed: !canBrowse || _local.path == null
          ? null
          : () => act(_local.parent),
      icon: const Icon(Icons.arrow_upward),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final refresh = IconButton(
      tooltip: context.l10n.filesRefreshLocal,
      onPressed: !canBrowse ? null : () => act(_local.refresh),
      icon: const Icon(Icons.refresh),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final VoidCallback? chooseFolder = _local.available
        ? () => unawaited(_chooseLocalFolder())
        : null;
    final VoidCallback? uploadSelected =
        _canAct && _selectedLocalFiles.isNotEmpty
        ? () => unawaited(act(_uploadLocalSelection))
        : null;
    final VoidCallback filter = _localFilterVisible
        ? () {
            _localFilterFocus.requestFocus();
            _localFilter.selection = TextSelection(
              baseOffset: 0,
              extentOffset: _localFilter.text.length,
            );
          }
        : () => unawaited(_localFilterDialog());
    final options = _localViewOptions(
      compact: compact,
      chooseFolder: chooseFolder,
      uploadSelected: uploadSelected,
    );
    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        SalpTokens.space2,
        horizontalPadding,
        SalpTokens.space2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: compact
          ? Column(
              children: [
                Row(
                  children: [
                    if (short)
                      SizedBox.square(
                        dimension: controlSize,
                        child: _localViewOptions(
                          compact: true,
                          chooseFolder: chooseFolder,
                          uploadSelected: uploadSelected,
                        ),
                      )
                    else
                      back,
                    SizedBox(width: pathGap),
                    Expanded(child: path),
                    SizedBox(width: pathGap),
                    refresh,
                    if (widget.workspaceActions != null)
                      widget.workspaceActions!,
                  ],
                ),
                if (!short) const SizedBox(height: SalpTokens.space1),
                if (!short)
                  Row(
                    children: [
                      _compactAction(
                        icon: Icons.arrow_upward,
                        tooltip: context.l10n.filesParent,
                        controlSize: controlSize,
                        onPressed: !canBrowse || _local.path == null
                            ? null
                            : () => act(_local.parent),
                      ),
                      _compactAction(
                        icon: Icons.folder_open_outlined,
                        tooltip: context.l10n.filesChooseLocalFolder,
                        controlSize: controlSize,
                        onPressed: chooseFolder,
                      ),
                      _compactAction(
                        icon: Icons.upload,
                        tooltip: context.l10n.filesUploadSelected,
                        controlSize: controlSize,
                        onPressed: uploadSelected,
                      ),
                      _compactAction(
                        icon: _localFilter.text.isEmpty
                            ? Icons.search
                            : Icons.filter_alt,
                        tooltip: context.l10n.filesFilterLocalTitle,
                        controlSize: controlSize,
                        onPressed: filter,
                      ),
                      SizedBox.square(dimension: controlSize, child: options),
                    ],
                  ),
              ],
            )
          : Row(
              children: [
                back,
                forward,
                up,
                const SizedBox(width: SalpTokens.space2),
                Expanded(child: path),
                const SizedBox(width: SalpTokens.space2),
                refresh,
                const SizedBox(width: SalpTokens.space1),
                _toolbarAction(
                  icon: Icons.folder_open_outlined,
                  label: context.l10n.filesChooseFolder,
                  tooltip: context.l10n.filesChooseLocalFolder,
                  onPressed: chooseFolder,
                ),
                _toolbarAction(
                  icon: Icons.upload,
                  label: context.l10n.filesUploadSelected,
                  tooltip: context.l10n.filesUploadSelected,
                  tonal: true,
                  onPressed: uploadSelected,
                ),
                _toolbarAction(
                  icon: Icons.search,
                  label: context.l10n.filesFilter,
                  tooltip: context.l10n.filesFilterLocalTitle,
                  onPressed: filter,
                ),
                options,
                if (widget.workspaceActions != null) widget.workspaceActions!,
              ],
            ),
    );
  }

  Widget _localViewOptions({
    required bool compact,
    required VoidCallback? chooseFolder,
    required VoidCallback? uploadSelected,
  }) => PopupMenuButton<String>(
    tooltip: context.l10n.filesLocalBrowserOptions,
    icon: const Icon(Icons.tune, size: 20),
    onSelected: (action) {
      switch (action) {
        case 'choose':
          chooseFolder?.call();
        case 'upload':
          uploadSelected?.call();
        case 'filter':
          _localFilterDialog();
        case 'parent':
          act(_local.parent);
        case 'back':
          act(_local.goBack);
        case 'forward':
          act(_local.goForward);
        case 'home':
          act(_local.goHome);
        case 'path':
          _goToLocal();
        case 'hidden':
          _changeLocalView(() => _local.showHidden = !_local.showHidden);
        case 'direction':
          _changeLocalView(() => _local.ascending = !_local.ascending);
        case 'select':
          setState(
            () => _local.selected.addAll(
              _localVisible
                  .where((entry) => entry.isFile)
                  .map((entry) => entry.path),
            ),
          );
        case 'clear':
          setState(_local.selected.clear);
        case 'switchPane':
          _setPane(SftpPane.remote);
        case 'keyboard':
          _keyboardHelp();
        case 'associations':
          _configureAssociations();
        default:
          final sort = SftpSort.values
              .where((value) => value.name == action)
              .firstOrNull;
          if (sort != null) _changeLocalView(() => _local.sort = sort);
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 'upload',
        enabled: uploadSelected != null,
        child: Text(context.l10n.filesUploadSelected),
      ),
      PopupMenuItem(
        value: 'choose',
        enabled: chooseFolder != null,
        child: Text(context.l10n.filesChooseLocalFolder),
      ),
      PopupMenuItem(
        value: 'filter',
        child: Text(context.l10n.filesFilterLocalTitle),
      ),
      PopupMenuItem(
        value: 'parent',
        enabled: _local.available && _local.path != null,
        child: Text(context.l10n.filesParent),
      ),
      if (compact) ...[
        PopupMenuItem(
          value: 'back',
          enabled: _local.canGoBack,
          child: Text(context.l10n.filesBack),
        ),
        PopupMenuItem(
          value: 'forward',
          enabled: _local.canGoForward,
          child: Text(context.l10n.filesForward),
        ),
      ],
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'home',
        enabled: _local.available && _local.home != null,
        child: Text(context.l10n.filesInitialDirectory),
      ),
      PopupMenuItem(
        value: 'path',
        enabled: _local.available,
        child: Text(context.l10n.filesGoToLocalDirectory),
      ),
      const PopupMenuDivider(),
      for (final sort in SftpSort.values)
        CheckedPopupMenuItem(
          value: sort.name,
          checked: _local.sort == sort,
          child: Text(_sortLabel(sort)),
        ),
      CheckedPopupMenuItem(
        value: 'direction',
        checked: !_local.ascending,
        child: Text(context.l10n.filesSortDescending),
      ),
      CheckedPopupMenuItem(
        value: 'hidden',
        checked: _local.showHidden,
        child: Text(context.l10n.filesShowHidden),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'select',
        enabled: _localVisible.any((entry) => entry.isFile),
        child: Text(context.l10n.filesSelectAllFiles),
      ),
      PopupMenuItem(
        value: 'clear',
        enabled: _local.selected.isNotEmpty,
        child: Text(context.l10n.filesClearSelection),
      ),
      if (_desktopLocal) ...[
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'switchPane',
          child: Text(context.l10n.filesSwitchToRemote),
        ),
      ],
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'keyboard',
        child: Text(context.l10n.filesKeyboardShortcuts),
      ),
      if (_desktopLocal && widget.repository != null)
        PopupMenuItem(
          value: 'associations',
          child: Text(context.l10n.filesAssociations),
        ),
    ],
  );

  String _sortLabel(SftpSort sort) => switch (sort) {
    SftpSort.name => context.l10n.filesSortName,
    SftpSort.size => context.l10n.filesSortSize,
    SftpSort.modified => context.l10n.filesSortModified,
  };

  Widget _localFileArea(
    BuildContext context,
    bool compact, {
    required bool showFilter,
  }) {
    final colors = Theme.of(context).colorScheme;
    final Widget body;
    if (_local.path == null) {
      body = _SftpState(
        icon: Icons.folder_off_outlined,
        title: context.l10n.filesChooseLocalFolder,
        message: _local.errorText ?? context.l10n.filesNoLocalHome,
        action: FilledButton.tonalIcon(
          onPressed: _local.available ? _chooseLocalFolder : null,
          icon: const Icon(Icons.folder_open_outlined, size: 18),
          label: Text(context.l10n.filesChooseLocalFolder),
        ),
      );
    } else if (_localVisible.isEmpty && _local.entries.isNotEmpty) {
      body = _SftpState(
        icon: Icons.search_off,
        title: context.l10n.filesNoMatches,
        message: _localFilter.text.isEmpty
            ? context.l10n.filesShowHiddenHint
            : context.l10n.filesTryOtherName,
      );
    } else if (_local.entries.isEmpty) {
      if (_local.error != null) {
        body = _SftpState(
          icon: Icons.error_outline,
          title: context.l10n.filesLocalReadFailed,
          message: _local.errorText,
        );
      } else if (_local.loading) {
        body = _SftpState(
          title: context.l10n.filesReadingLocal,
          message: context.l10n.filesLocalListHint,
        );
      } else {
        body = _SftpState(
          icon: Icons.folder_open_outlined,
          title: context.l10n.filesFolderEmpty,
          message: context.l10n.filesLocalEmptyHint,
        );
      }
    } else {
      body = ListView.builder(
        key: const Key('sftp-local-file-list'),
        controller: _localScroll,
        itemCount: _localVisible.length,
        itemBuilder: (context, index) =>
            _localRow(context, _localVisible[index], compact),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        showFilter ? SalpTokens.space3 : SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        showFilter ? SalpTokens.space3 : SalpTokens.space2,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SalpTokens.radiusPanel),
          border: Border.all(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (showFilter)
              Padding(
                padding: const EdgeInsets.all(SalpTokens.space3),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('sftp-local-filter'),
                        controller: _localFilter,
                        focusNode: _localFilterFocus,
                        onChanged: (_) => _changeLocalView(() {}),
                        decoration: InputDecoration(
                          hintText: context.l10n.filesFilterLocalTitle,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _localFilter.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: context.l10n.filesClearLocalFilter,
                                  onPressed: () =>
                                      _changeLocalView(_localFilter.clear),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                        ),
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: SalpTokens.space4),
                      Text(
                        '${context.l10n.filesItemsCount(_localVisible.length, _local.entries.length)}'
                        '${_local.selected.isEmpty ? '' : context.l10n.filesSelectedSuffix(_local.selected.length)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            if (showFilter && compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SalpTokens.space3,
                  0,
                  SalpTokens.space3,
                  SalpTokens.space2,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${context.l10n.filesItemsCount(_localVisible.length, _local.entries.length)}'
                    '${_local.selected.isEmpty ? '' : context.l10n.filesSelectedSuffix(_local.selected.length)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
              ),
            if (_local.notice != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SalpTokens.space3,
                  0,
                  SalpTokens.space3,
                  SalpTokens.space2,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _local.noticeText!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.tertiary),
                  ),
                ),
              ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _localErrorBanner(
    BuildContext context,
    bool compact, {
    bool condensed = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final message = _local.errorText ?? context.l10n.filesLocalReadFailed;
    return Container(
      margin: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        0,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: SalpTokens.space3,
        vertical: condensed ? SalpTokens.space1 : SalpTokens.space3,
      ),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        border: Border.all(color: colors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: condensed
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 20, color: colors.onErrorContainer),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Text(
              condensed ? context.l10n.filesLocalReadFailed : message,
              maxLines: condensed ? 1 : null,
              overflow: condensed ? TextOverflow.ellipsis : null,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onErrorContainer),
            ),
          ),
          if (condensed)
            IconButton(
              tooltip: context.l10n.filesViewLocalError,
              icon: const Icon(Icons.info_outline, size: 20),
              color: colors.onErrorContainer,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(context.l10n.filesLocalReadFailed),
                  content: SingleChildScrollView(child: Text(message)),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.l10n.filesClose),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _localRow(BuildContext context, LocalEntry entry, bool compact) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final entryKey = entry.path;
    final isSelected = _local.selected.contains(entryKey);
    final isFocused = _local.focused == entryKey;
    return Focus(
      onFocusChange: (hasFocus) {
        if (hasFocus) _focusEntry(SftpPane.local, entryKey);
      },
      onKeyEvent: (_, event) => _rowKey(
        event,
        open: () => unawaited(act(() => _openLocalEntry(entry))),
        toggle: () {
          if (!entry.isFile) return;
          setState(() {
            if (!_local.selected.remove(entryKey)) {
              _local.selected.add(entryKey);
            }
          });
        },
      ),
      child: Builder(
        builder: (rowContext) => Material(
          color: isSelected
              ? colors.primaryContainer.withValues(
                  alpha: SalpTokens.selectionAlpha,
                )
              : Colors.transparent,
          child: ConstrainedBox(
            key: ValueKey('sftp-local-entry-$entryKey'),
            constraints: BoxConstraints(
              minHeight: compact ? 56 : SalpTokens.rowDesktop,
            ),
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: isFocused ? colors.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? SalpTokens.space1 : SalpTokens.space2,
                vertical: SalpTokens.space1,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final showType = width >= 520;
                  final showTime = width >= 420;
                  final showSize = width >= 300;
                  return Row(
                    children: [
                      Checkbox(
                        value: isSelected,
                        onChanged: !entry.isFile
                            ? null
                            : (checked) => setState(() {
                                if (checked == true) {
                                  _local.selected.add(entryKey);
                                } else {
                                  _local.selected.remove(entryKey);
                                }
                              }),
                      ),
                      Expanded(
                        child: InkWell(
                          canRequestFocus: false,
                          onTap: !_canLocalBrowse
                              ? null
                              : () {
                                  Focus.of(rowContext).requestFocus();
                                  _selectLocal(entry);
                                },
                          onDoubleTap: !_canLocalBrowse
                              ? null
                              : () => unawaited(
                                  act(() => _openLocalEntry(entry)),
                                ),
                          child: Row(
                            children: [
                              Container(
                                width: SalpTokens.controlDesktop,
                                height: SalpTokens.controlDesktop,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colors.primaryContainer
                                      : colors.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(
                                    SalpTokens.radiusControl,
                                  ),
                                ),
                                child: Icon(
                                  entry.isDirectory
                                      ? Icons.folder_outlined
                                      : entry.isLink
                                      ? Icons.link
                                      : entry.isFile
                                      ? Icons.insert_drive_file_outlined
                                      : Icons.device_unknown_outlined,
                                  size: 19,
                                  color: isSelected
                                      ? colors.onPrimaryContainer
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: SalpTokens.space3),
                              Expanded(
                                child: Text(
                                  entry.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (showType)
                                SizedBox(
                                  width: 72,
                                  child: Text(
                                    entry.typeLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              if (showTime)
                                SizedBox(
                                  width: 128,
                                  child: Text(
                                    _localModifiedLabel(entry.modified),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              if (showSize)
                                SizedBox(
                                  width: 80,
                                  child: Text(
                                    entry.isFile
                                        ? fileSizeLabel(entry.size)
                                        : '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.end,
                                    style: text.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: context.l10n.filesLocalFileActions,
                        enabled: _canLocalBrowse,
                        onSelected: (action) => act(() async {
                          if (action == 'open') await _openLocalEntry(entry);
                          if (action == 'preview') await _previewLocal(entry);
                          if (action == 'upload') {
                            setState(() => _local.selected.add(entryKey));
                            await _uploadLocalSelection();
                          }
                        }),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'open',
                            child: Text(context.l10n.filesOpen),
                          ),
                          if (entry.isFile)
                            PopupMenuItem(
                              value: 'preview',
                              child: Text(
                                mediaPreviewKind(entry.name) != null
                                    ? context.l10n.mediaPreviewOpen
                                    : context.l10n.filesTextPreview,
                              ),
                            ),
                          if (entry.isFile)
                            PopupMenuItem(
                              value: 'upload',
                              enabled: _canAct,
                              child: Text(context.l10n.filesUpload),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Reserves the toolbar, status banners, a usable file area and the queue
  /// header before letting the inline queue grow. Below this budget the queue
  /// keeps only its header and opens a full-height panel on demand.
  double _queueListHeight(double availableHeight, bool compact) {
    final toolbar = compact ? 128.0 : 64.0;
    final banners =
        (session.loading ? 4.0 : 0.0) + (session.error != null ? 72.0 : 0.0);
    final fileReserve = 60.0;
    final queueHeader = compact ? 68.0 : 60.0;
    final listHeight =
        (availableHeight - toolbar - banners - fileReserve - queueHeader)
            .clamp(0.0, 168.0)
            .toDouble();
    return listHeight;
  }

  Widget _toolbar(
    BuildContext context,
    bool compact,
    bool narrow, {
    bool short = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final controlSize = narrow
        ? 40.0
        : compact
        ? SalpTokens.controlTouch
        : SalpTokens.controlDesktop;
    final horizontalPadding = narrow
        ? SalpTokens.space2
        : compact
        ? SalpTokens.space3
        : SalpTokens.space4;
    final pathGap = narrow ? SalpTokens.space1 : SalpTokens.space2;
    final path = _PathField(
      path: remoteLabel(session.path),
      height: controlSize,
      narrow: narrow,
      onOpen: _canBrowse ? _goTo : null,
      copyTooltip: context.l10n.filesCopyRemotePath,
      openTooltip: context.l10n.filesGoToRemoteDirectory,
    );
    final back = IconButton(
      tooltip: context.l10n.filesParent,
      onPressed: !_canBrowse ? null : () => act(session.parent),
      icon: const Icon(Icons.arrow_upward),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final refresh = IconButton(
      tooltip: context.l10n.filesRefresh,
      onPressed: !_canBrowse
          ? null
          : () => act(() => session.list(session.path)),
      icon: const Icon(Icons.refresh),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final createDirectory = !_canAct
        ? null
        : () => act(() async {
            final check = session.captureAction();
            final name = await textDialog(
              context,
              context.l10n.filesNewDirectory,
            );
            if (name != null && name.isNotEmpty && mounted) {
              check();
              await session.mkdir(name);
            }
          });
    final uploadFiles = !_canAct
        ? null
        : () => act(() async {
            final check = session.captureAction();
            final files = await PlatformFiles.pickFiles();
            if (!mounted) return;
            check();
            for (final f in files) {
              session.upload(f, conflict);
            }
          });
    final downloadSelected = !_canAct || _selectedFiles.isEmpty
        ? null
        : () => act(() => download(_selectedFiles));
    final transfer = IconButton(
      visualDensity: VisualDensity.compact,
      key: const Key('sftp-transfer-to-session'),
      tooltip: context.l10n.filesTransferToSession,
      onPressed: !_canAct || _selectedFiles.isEmpty
          ? null
          : () => act(_transferSelection),
      icon: const Icon(Icons.swap_horiz),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        SalpTokens.space2,
        horizontalPadding,
        SalpTokens.space2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: compact
          ? Column(
              children: [
                Row(
                  children: [
                    if (short)
                      SizedBox.square(
                        dimension: controlSize,
                        child: _viewOptions(
                          compact: true,
                          actions: true,
                          createDirectory: createDirectory,
                          uploadFiles: uploadFiles,
                          downloadSelected: downloadSelected,
                        ),
                      )
                    else
                      back,
                    SizedBox(width: pathGap),
                    Expanded(child: path),
                    SizedBox(width: pathGap),
                    if (widget.siblingSessions.length > 1 ||
                        _selectedFiles.isNotEmpty)
                      transfer,
                    refresh,
                    if (widget.workspaceActions != null)
                      widget.workspaceActions!,
                  ],
                ),
                if (!short) const SizedBox(height: SalpTokens.space1),
                if (!short)
                  Row(
                    children: [
                      _compactAction(
                        icon: Icons.create_new_folder_outlined,
                        tooltip: context.l10n.filesNewDirectory,
                        controlSize: controlSize,
                        onPressed: createDirectory,
                      ),
                      _compactAction(
                        icon: Icons.upload,
                        tooltip: context.l10n.filesUploadFiles,
                        controlSize: controlSize,
                        onPressed: uploadFiles,
                      ),
                      _compactAction(
                        icon: Icons.download,
                        tooltip: context.l10n.filesDownloadSelected,
                        controlSize: controlSize,
                        onPressed: downloadSelected,
                      ),
                      _compactAction(
                        icon: _filter.text.isEmpty
                            ? Icons.search
                            : Icons.filter_alt,
                        tooltip: context.l10n.filesFilterFiles,
                        controlSize: controlSize,
                        onPressed: _filterDialog,
                      ),
                      SizedBox.square(
                        dimension: controlSize,
                        child: _viewOptions(compact: true),
                      ),
                    ],
                  ),
              ],
            )
          : Row(
              children: [
                IconButton(
                  tooltip: context.l10n.filesBack,
                  onPressed: session.canGoBack
                      ? () => act(session.goBack)
                      : null,
                  icon: const Icon(Icons.arrow_back),
                ),
                IconButton(
                  tooltip: context.l10n.filesForward,
                  onPressed: session.canGoForward
                      ? () => act(session.goForward)
                      : null,
                  icon: const Icon(Icons.arrow_forward),
                ),
                back,
                const SizedBox(width: SalpTokens.space2),
                Expanded(child: path),
                const SizedBox(width: SalpTokens.space2),
                if (widget.siblingSessions.length > 1 ||
                    _selectedFiles.isNotEmpty)
                  transfer,
                refresh,
                const SizedBox(width: SalpTokens.space1),
                _toolbarAction(
                  icon: Icons.create_new_folder_outlined,
                  label: context.l10n.filesNewDirectory,
                  tooltip: context.l10n.filesNewDirectory,
                  onPressed: createDirectory,
                ),
                _toolbarAction(
                  icon: Icons.upload,
                  label: context.l10n.filesUploadFiles,
                  tooltip: context.l10n.filesUploadFiles,
                  tonal: true,
                  onPressed: uploadFiles,
                ),
                _toolbarAction(
                  icon: Icons.download,
                  label: context.l10n.filesDownloadSelected,
                  tooltip: context.l10n.filesDownloadSelected,
                  onPressed: downloadSelected,
                ),
                _viewOptions(compact: false),
                if (widget.workspaceActions != null) widget.workspaceActions!,
              ],
            ),
    );
  }

  Widget _viewOptions({
    required bool compact,
    bool actions = false,
    VoidCallback? createDirectory,
    VoidCallback? uploadFiles,
    VoidCallback? downloadSelected,
  }) => PopupMenuButton<String>(
    tooltip: context.l10n.filesBrowseOptions,
    icon: const Icon(Icons.tune, size: 20),
    onSelected: (action) {
      switch (action) {
        case 'trash':
          act(() async {
            final trash = sftpTrashFor(session);
            await showDialog<void>(
              context: context,
              builder: (_) => SftpTrashDialog(trash: trash, session: session),
            );
            trash.check();
            await session.list(session.path);
          });
        case 'mkdir':
          createDirectory?.call();
        case 'upload':
          uploadFiles?.call();
        case 'download':
          downloadSelected?.call();
        case 'filter':
          _filterDialog();
        case 'parent':
          act(session.parent);
        case 'back':
          act(session.goBack);
        case 'forward':
          act(session.goForward);
        case 'home':
          act(session.goHome);
        case 'path':
          _goTo();
        case 'hidden':
          _changeView(() => _showHidden = !_showHidden);
        case 'direction':
          _changeView(() => _ascending = !_ascending);
        case 'select':
          setState(
            () => selected.addAll(
              _visible.where(canDownloadEntry).map(sftpEntryKey),
            ),
          );
        case 'clear':
          setState(selected.clear);
        case 'switchPane':
          _setPane(SftpPane.local);
        case 'keyboard':
          _keyboardHelp();
        case 'associations':
          _configureAssociations();
        default:
          final sort = SftpSort.values
              .where((value) => value.name == action)
              .firstOrNull;
          if (sort != null) _changeView(() => _sort = sort);
      }
    },
    itemBuilder: (_) => [
      if (_desktopLocal) ...[
        PopupMenuItem(
          value: 'switchPane',
          child: Text(context.l10n.filesSwitchToLocal),
        ),
        const PopupMenuDivider(),
      ],
      if (actions) ...[
        PopupMenuItem(
          value: 'upload',
          enabled: uploadFiles != null,
          child: Text(context.l10n.filesUploadFiles),
        ),
        PopupMenuItem(
          value: 'download',
          enabled: downloadSelected != null,
          child: Text(context.l10n.filesDownloadSelected),
        ),
        PopupMenuItem(
          value: 'mkdir',
          enabled: createDirectory != null,
          child: Text(context.l10n.filesNewDirectory),
        ),
        PopupMenuItem(
          value: 'filter',
          child: Text(context.l10n.filesFilterFiles),
        ),
        PopupMenuItem(
          value: 'parent',
          enabled: _canBrowse,
          child: Text(context.l10n.filesParent),
        ),
        const PopupMenuDivider(),
      ],
      if (compact) ...[
        PopupMenuItem(
          value: 'back',
          enabled: session.canGoBack,
          child: Text(context.l10n.filesBack),
        ),
        PopupMenuItem(
          value: 'forward',
          enabled: session.canGoForward,
          child: Text(context.l10n.filesForward),
        ),
      ],
      PopupMenuItem(
        value: 'trash',
        enabled: _canAct,
        child: Text(context.l10n.filesTrash),
      ),
      PopupMenuItem(
        value: 'home',
        enabled: _canBrowse,
        child: Text(context.l10n.filesInitialDirectory),
      ),
      PopupMenuItem(
        value: 'path',
        enabled: _canBrowse,
        child: Text(context.l10n.filesGoToRemoteDirectory),
      ),
      const PopupMenuDivider(),
      for (final sort in SftpSort.values)
        CheckedPopupMenuItem(
          value: sort.name,
          checked: _sort == sort,
          child: Text(_sortLabel(sort)),
        ),
      CheckedPopupMenuItem(
        value: 'direction',
        checked: !_ascending,
        child: Text(context.l10n.filesSortDescending),
      ),
      CheckedPopupMenuItem(
        value: 'hidden',
        checked: _showHidden,
        child: Text(context.l10n.filesShowHidden),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'select',
        enabled: _visible.any(canDownloadEntry),
        child: Text(context.l10n.filesSelectAllDownloadable),
      ),
      PopupMenuItem(
        value: 'clear',
        enabled: selected.isNotEmpty,
        child: Text(context.l10n.filesClearSelection),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'keyboard',
        child: Text(context.l10n.filesKeyboardShortcuts),
      ),
      if (_desktopLocal && widget.repository != null)
        PopupMenuItem(
          value: 'associations',
          child: Text(context.l10n.filesAssociations),
        ),
    ],
  );

  Widget _compactAction({
    required IconData icon,
    required String tooltip,
    required double controlSize,
    required VoidCallback? onPressed,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    style: IconButton.styleFrom(
      minimumSize: Size.square(controlSize),
      tapTargetSize: controlSize < SalpTokens.controlTouch
          ? MaterialTapTargetSize.shrinkWrap
          : null,
    ),
  );

  Widget _toolbarAction({
    required IconData icon,
    required String label,
    required String tooltip,
    required VoidCallback? onPressed,
    bool tonal = false,
  }) {
    final child = tonal
        ? FilledButton.tonalIcon(
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label),
          )
        : TextButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label),
          );
    return Tooltip(message: tooltip, child: child);
  }

  Widget _errorBanner(
    BuildContext context,
    bool compact, {
    bool condensed = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final reconnecting = session.phase == SftpPhase.reconnecting;
    final disconnected =
        session.phase == SftpPhase.disconnected ||
        session.phase == SftpPhase.connectFailed ||
        reconnecting;
    final canReconnect =
        widget.onReconnect != null && disconnected && !session.closed;
    final foreground = reconnecting
        ? colors.onSurfaceVariant
        : colors.onErrorContainer;
    final message = reconnecting
        ? context.l10n.filesReconnectingHint
        : session.errorText ?? context.l10n.filesDirectoryReadFailed;
    final summary = reconnecting
        ? context.l10n.filesReconnectingShort
        : disconnected
        ? session.status
        : context.l10n.filesCannotReadDirectory;
    return Container(
      margin: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        0,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: SalpTokens.space3,
        vertical: condensed ? SalpTokens.space1 : SalpTokens.space3,
      ),
      decoration: BoxDecoration(
        color: reconnecting
            ? colors.surfaceContainerHigh
            : colors.errorContainer,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        border: Border.all(
          color: reconnecting
              ? colors.outlineVariant
              : colors.error.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: condensed
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Icon(
            reconnecting ? Icons.sync : Icons.error_outline,
            size: 20,
            color: foreground,
          ),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Text(
              condensed ? summary : message,
              maxLines: condensed ? 1 : null,
              overflow: condensed ? TextOverflow.ellipsis : null,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: foreground),
            ),
          ),
          if (canReconnect)
            Tooltip(
              message: context.l10n.filesReconnectSession,
              child: condensed
                  ? IconButton(
                      onPressed: session.connecting || session.locked
                          ? null
                          : () => act(widget.onReconnect!),
                      icon: const Icon(Icons.refresh, size: 20),
                    )
                  : FilledButton.tonal(
                      onPressed: session.connecting || session.locked
                          ? null
                          : () => act(widget.onReconnect!),
                      child: Text(
                        reconnecting
                            ? context.l10n.filesReconnecting
                            : context.l10n.filesReconnect,
                      ),
                    ),
            ),
          if (condensed && !reconnecting)
            IconButton(
              tooltip: context.l10n.filesViewDirectoryError,
              icon: const Icon(Icons.info_outline, size: 20),
              color: colors.onErrorContainer,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(
                    disconnected
                        ? session.status
                        : context.l10n.filesCannotReadDirectory,
                  ),
                  content: SingleChildScrollView(child: Text(message)),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.l10n.filesClose),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fileArea(
    BuildContext context,
    bool compact, {
    required bool showFilter,
  }) {
    final colors = Theme.of(context).colorScheme;
    final Widget body;
    if (_visible.isEmpty && session.entries.isNotEmpty) {
      body = _SftpState(
        icon: Icons.search_off,
        title: context.l10n.filesNoMatches,
        message: _filter.text.isEmpty
            ? context.l10n.filesShowHiddenHint
            : context.l10n.filesTryOtherName,
      );
    } else if (session.entries.isEmpty) {
      if (session.error != null) {
        body = _SftpState(
          icon: Icons.error_outline,
          title: context.l10n.filesDirectoryReadFailed,
          message: session.errorText,
        );
      } else if (session.loading) {
        body = _SftpState(
          busy: true,
          title: context.l10n.filesReadingDirectory,
          message: context.l10n.filesReadingWait,
        );
      } else if (session.client == null) {
        body = _SftpState(
          busy: session.phase == SftpPhase.connecting,
          icon: Icons.terminal,
          title: session.status,
          message: context.l10n.filesConnectToBrowse,
        );
      } else {
        body = _SftpState(
          icon: Icons.folder_open_outlined,
          title: context.l10n.filesDirectoryEmpty,
          message: context.l10n.filesRemoteEmptyHint,
        );
      }
    } else {
      body = ListView.builder(
        key: const Key('sftp-file-list'),
        controller: _scroll,
        itemCount: _visible.length,
        itemBuilder: (context, index) =>
            _fileRow(context, _visible[index], compact),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        showFilter ? SalpTokens.space3 : SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        showFilter ? SalpTokens.space3 : SalpTokens.space2,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SalpTokens.radiusPanel),
          border: Border.all(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (showFilter)
              Padding(
                padding: const EdgeInsets.all(SalpTokens.space3),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('sftp-filter'),
                        controller: _filter,
                        focusNode: _filterFocus,
                        onChanged: (_) => _changeView(() {}),
                        decoration: InputDecoration(
                          hintText: context.l10n.filesFilterCurrent,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _filter.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: context.l10n.filesClearFilter,
                                  onPressed: () => _changeView(_filter.clear),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                        ),
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: SalpTokens.space4),
                      Text(
                        '${context.l10n.filesItemsCount(_visible.length, session.entries.length)}'
                        '${selected.isEmpty ? '' : context.l10n.filesSelectedSuffix(selected.length)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            if (showFilter && compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SalpTokens.space3,
                  0,
                  SalpTokens.space3,
                  SalpTokens.space2,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${context.l10n.filesItemsCount(_visible.length, session.entries.length)}'
                    '${selected.isEmpty ? '' : context.l10n.filesSelectedSuffix(selected.length)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
              ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _fileRow(BuildContext context, SftpName entry, bool compact) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final label = remoteLabel(entry.filenameBytes);
    final entryKey = sftpEntryKey(entry);
    final isSelected = selected.contains(entryKey);
    final subtitle = entry.attr.isDirectory
        ? context.l10n.filesDirectoryType
        : entry.attr.isSymbolicLink
        ? context.l10n.filesSymlinkType
        : fileSizeLabel(entry.attr.size);
    final modified = fileModifiedLabel(entry.attr.modifyTime);
    return Focus(
      onFocusChange: (hasFocus) {
        if (hasFocus) _focusEntry(SftpPane.remote, entryKey);
      },
      onKeyEvent: (_, event) => _rowKey(
        event,
        open: () => unawaited(act(() => _openRemoteEntry(entry))),
        toggle: () {
          if (!canDownloadEntry(entry)) return;
          setState(() {
            if (!selected.remove(entryKey)) selected.add(entryKey);
          });
        },
      ),
      child: Builder(
        builder: (rowContext) => Material(
          color: isSelected
              ? colors.primaryContainer.withValues(
                  alpha: SalpTokens.selectionAlpha,
                )
              : Colors.transparent,
          child: ConstrainedBox(
            key: ValueKey('sftp-entry-$entryKey'),
            constraints: BoxConstraints(
              minHeight: compact ? 56 : SalpTokens.rowDesktop,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? SalpTokens.space1 : SalpTokens.space2,
                vertical: SalpTokens.space1,
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: isSelected,
                    onChanged: !canDownloadEntry(entry)
                        ? null
                        : (checked) => setState(() {
                            if (checked == true) {
                              selected.add(entryKey);
                            } else {
                              selected.remove(entryKey);
                            }
                          }),
                  ),
                  Expanded(
                    child: InkWell(
                      canRequestFocus: false,
                      onTap: !_canAct
                          ? null
                          : () {
                              Focus.of(rowContext).requestFocus();
                              _selectRemote(entry);
                            },
                      onDoubleTap: !_canAct
                          ? null
                          : () => unawaited(act(() => _openRemoteEntry(entry))),
                      child: Row(
                        children: [
                          Container(
                            width: SalpTokens.controlDesktop,
                            height: SalpTokens.controlDesktop,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.primaryContainer
                                  : colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(
                                SalpTokens.radiusControl,
                              ),
                            ),
                            child: Icon(
                              entry.attr.isDirectory
                                  ? Icons.folder_outlined
                                  : entry.attr.isSymbolicLink
                                  ? Icons.link
                                  : Icons.insert_drive_file_outlined,
                              size: 19,
                              color: isSelected
                                  ? colors.onPrimaryContainer
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: SalpTokens.space3),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$subtitle${!compact && modified.isNotEmpty ? ' · $modified' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: context.l10n.filesFileActions,
                    enabled: _canAct,
                    onSelected: (action) => act(() async {
                      if (action == 'open') {
                        await _openRemoteEntry(entry);
                        return;
                      }
                      if (action == 'preview') {
                        await preview(entry);
                        return;
                      }
                      final check = session.captureAction();
                      if (action == 'download') await download([entry]);
                      if (action == 'rename' && context.mounted) {
                        final name = await textDialog(
                          context,
                          context.l10n.filesRename,
                          initial: label,
                        );
                        if (name != null && mounted) {
                          check();
                          await session.rename(entry, name);
                        }
                      }
                      if (action == 'trash' && context.mounted) {
                        final trash = sftpTrashFor(session);
                        if (await confirmDialog(
                          context,
                          context.l10n.filesTrashConfirm,
                          label,
                        )) {
                          if (!mounted) return;
                          check();
                          await trash.trash(entry);
                          await session.list(session.path);
                        }
                      }
                      if (action == 'delete' &&
                          context.mounted &&
                          await confirmDialog(
                            context,
                            context.l10n.filesDeletePermanently,
                            label,
                          )) {
                        if (!mounted) return;
                        check();
                        await session.remove(entry);
                      }
                    }),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'open',
                        child: Text(context.l10n.filesOpen),
                      ),
                      if (canDownloadEntry(entry))
                        PopupMenuItem(
                          value: 'preview',
                          child: Text(
                            mediaPreviewKind(
                                      remoteLabel(entry.filenameBytes),
                                    ) !=
                                    null
                                ? context.l10n.mediaPreviewOpen
                                : context.l10n.filesEditorOpen,
                          ),
                        ),
                      if (canDownloadEntry(entry))
                        PopupMenuItem(
                          value: 'download',
                          child: Text(context.l10n.filesDownload),
                        ),
                      PopupMenuItem(
                        value: 'rename',
                        child: Text(context.l10n.filesRename),
                      ),
                      PopupMenuItem(
                        value: 'trash',
                        child: Text(context.l10n.filesMoveToTrash),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(context.l10n.filesDeletePermanently),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _transferQueue(
    BuildContext context,
    bool compact, {
    required double maxListHeight,
    required bool cramped,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('sftp-transfer-queue'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      padding: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        SalpTokens.space2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_vert, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: SalpTokens.space2),
              Expanded(child: _queueHeading(context, condensed: cramped)),
              if (session.jobs.any(
                (job) => job.state == TransferState.complete,
              ))
                IconButton(
                  tooltip: context.l10n.filesClearCompleted,
                  onPressed: session.clearCompleted,
                  icon: const Icon(Icons.playlist_remove, size: 20),
                ),
              IconButton(
                tooltip: cramped
                    ? context.l10n.filesOpenQueue
                    : _queueCollapsed
                    ? context.l10n.filesExpandQueue
                    : context.l10n.filesCollapseQueue,
                onPressed: cramped
                    ? () => setState(() => _queuePanelOpen = true)
                    : () => setState(() => _queueCollapsed = !_queueCollapsed),
                icon: Icon(
                  cramped
                      ? Icons.open_in_full
                      : _queueCollapsed
                      ? Icons.expand_less
                      : Icons.expand_more,
                  size: 18,
                ),
                style: IconButton.styleFrom(
                  minimumSize: Size.square(
                    compact
                        ? SalpTokens.controlTouch
                        : SalpTokens.controlDesktop,
                  ),
                ),
              ),
            ],
          ),
          if (!cramped && !_queueCollapsed) ...[
            const SizedBox(height: SalpTokens.space1),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: ListView(
                key: const Key('sftp-transfer-list'),
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final job in session.jobs.reversed)
                    _jobRow(context, job),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _transferQueuePanel(BuildContext context, bool compact) {
    final colors = Theme.of(context).colorScheme;
    final horizontalPadding = compact ? SalpTokens.space3 : SalpTokens.space5;
    return Container(
      key: const Key('sftp-transfer-panel'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        SalpTokens.space2,
        horizontalPadding,
        SalpTokens.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_vert, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: SalpTokens.space2),
              Expanded(child: _queueHeading(context)),
              if (session.jobs.any(
                (job) => job.state == TransferState.complete,
              ))
                IconButton(
                  tooltip: context.l10n.filesClearCompleted,
                  onPressed: session.clearCompleted,
                  icon: const Icon(Icons.playlist_remove, size: 20),
                ),
              IconButton(
                tooltip: context.l10n.filesCloseQueue,
                onPressed: () => setState(() => _queuePanelOpen = false),
                icon: const Icon(Icons.close, size: 18),
                style: IconButton.styleFrom(
                  minimumSize: Size.square(
                    compact
                        ? SalpTokens.controlTouch
                        : SalpTokens.controlDesktop,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: SalpTokens.space1),
          Expanded(
            child: ListView(
              key: const Key('sftp-transfer-list'),
              padding: EdgeInsets.zero,
              children: [
                for (final job in session.jobs.reversed) _jobRow(context, job),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _queueHeading(BuildContext context, {bool condensed = false}) {
    final text = Theme.of(context).textTheme;
    final counts = <TransferState, int>{};
    for (final job in session.jobs) {
      counts.update(job.state, (count) => count + 1, ifAbsent: () => 1);
    }
    final summary = [
      for (final state in TransferState.values)
        if (counts[state] != null) '${_jobState(state)} ${counts[state]}',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: summary,
          child: Text(
            context.l10n.filesTransferQueue,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleMedium,
          ),
        ),
        if (!condensed)
          Tooltip(
            message: summary,
            child: Text(
              summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _jobRow(BuildContext context, TransferJob job) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final active =
        job.state == TransferState.running || job.state == TransferState.queued;
    final retryable =
        job.state == TransferState.failed ||
        job.state == TransferState.cancelled;
    final double? progress = job.total != null && job.total! > 0
        ? (job.bytes / job.total!).clamp(0.0, 1.0).toDouble()
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: SalpTokens.space1),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
            ),
            child: Icon(
              job.upload ? Icons.upload : Icons.download,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(color: colors.onSurface),
                ),
                Tooltip(
                  message:
                      job.errorText ?? '${job.bytes} / ${job.total ?? '?'} B',
                  child: Text(
                    context.l10n.filesTransferProgress(
                      _jobState(job.state),
                      fileSizeLabel(job.bytes),
                      job.total == null
                          ? context.l10n.filesUnknown
                          : fileSizeLabel(job.total),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: job.state == TransferState.failed
                          ? colors.error
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (active &&
                    job.state == TransferState.running &&
                    progress != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                    ),
                  ),
              ],
            ),
          ),
          if (job.state == TransferState.failed)
            IconButton(
              tooltip: context.l10n.filesViewFailureReason,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(context.l10n.filesTransferIncomplete),
                  content: Text(
                    context.l10n.filesTransferFailureDetail(
                      job.name,
                      job.errorText ?? context.l10n.filesRetryHint,
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.l10n.filesClose),
                    ),
                  ],
                ),
              ),
              icon: Icon(Icons.info_outline, size: 18, color: colors.error),
            ),
          if (active)
            IconButton(
              tooltip: context.l10n.filesCancelAction,
              onPressed: () => session.cancel(job),
              icon: const Icon(Icons.close, size: 18),
            )
          else if (retryable)
            IconButton(
              tooltip: context.l10n.filesRetry,
              onPressed: !session.canRetry(job)
                  ? null
                  : () => act(() async => session.retry(job)),
              icon: const Icon(Icons.refresh, size: 18),
            )
          else
            Icon(Icons.check, size: 18, color: colors.primary),
        ],
      ),
    );
  }

  String _jobState(TransferState state) => switch (state) {
    TransferState.queued => context.l10n.filesStateQueued,
    TransferState.running => context.l10n.filesStateRunning,
    TransferState.complete => context.l10n.filesStateComplete,
    TransferState.cancelled => context.l10n.filesStateCancelled,
    TransferState.failed => context.l10n.filesStateFailed,
  };
}

class _PathField extends StatelessWidget {
  const _PathField({
    required this.path,
    required this.height,
    this.narrow = false,
    this.onOpen,
    this.emptyLabel = '/',
    required this.copyTooltip,
    required this.openTooltip,
    this.canCopy = true,
  });
  final String path;
  final double height;
  final bool narrow;
  final VoidCallback? onOpen;
  final String emptyLabel;
  final String copyTooltip;
  final String openTooltip;
  final bool canCopy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = path.isEmpty ? emptyLabel : path;
    return Tooltip(
      message: label,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(
          horizontal: narrow ? SalpTokens.space2 : SalpTokens.space3,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            Expanded(
              child: Tooltip(
                message: openTooltip,
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
                  child: SizedBox(
                    height: height,
                    child: Row(
                      children: [
                        if (!narrow) ...[
                          Icon(
                            Icons.folder_open_outlined,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: SalpTokens.space2),
                        ],
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontFamily: SalpTokens.monoFontFamily,
                                  color: colors.onSurface,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: copyTooltip,
              onPressed: canCopy
                  ? () => Clipboard.setData(ClipboardData(text: label))
                  : null,
              icon: const Icon(Icons.copy_outlined, size: 16),
              style: IconButton.styleFrom(
                minimumSize: Size.square(narrow ? 32 : height),
                padding: narrow ? EdgeInsets.zero : null,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SftpState extends StatelessWidget {
  const _SftpState({
    required this.title,
    this.message,
    this.icon,
    this.busy = false,
    this.action,
  });

  final String title;
  final String? message;
  final IconData? icon;
  final bool busy;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SalpTokens.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(strokeWidth: 3),
              )
            else
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(SalpTokens.radiusPanel),
                ),
                child: Icon(
                  icon ?? Icons.folder_outlined,
                  size: 24,
                  color: colors.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: SalpTokens.space3),
            Text(
              title,
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(color: colors.onSurface),
            ),
            if (message != null) ...[
              const SizedBox(height: SalpTokens.space1),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: SalpTokens.space3),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

String _localModifiedLabel(DateTime? value) {
  if (value == null) return '';
  final time = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}
