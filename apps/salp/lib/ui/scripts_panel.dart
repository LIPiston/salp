import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';

class ScriptTarget {
  const ScriptTarget({required this.label, required this.session});
  final String label;
  final TerminalSession session;
}

enum _ScriptMessage {
  invalidName,
  deleted,
  saved,
  saveFailed,
  nameExists,
  changed,
  selectTarget,
  targetUnavailable,
  pasted,
}

/// Encrypted snippets with a retained draft and an explicit paste destination.
class ScriptsPanel extends StatefulWidget {
  const ScriptsPanel({
    super.key,
    required this.repository,
    required this.targets,
    this.initialSelection,
    this.onSelectionChanged,
  });
  final Repository repository;
  final List<ScriptTarget> targets;
  final String? initialSelection;
  final ValueChanged<String?>? onSelectionChanged;
  @override
  State<ScriptsPanel> createState() => ScriptsPanelState();
}

class ScriptsPanelState extends State<ScriptsPanel> {
  final name = TextEditingController();
  final body = TextEditingController();
  final search = TextEditingController();
  final _editorKey = GlobalKey();
  String? selected;
  String _savedName = '', _savedBody = '';
  int _authority = 0;
  bool editorOpen = false, busy = false, _switching = false;
  TerminalSession? targetSession;
  _ScriptMessage? _status;
  bool get _dirty => name.text != _savedName || body.text != _savedBody;

  @override
  void initState() {
    super.initState();
    widget.repository.revision.addListener(_changed);
    if (widget.initialSelection != null) _select(widget.initialSelection);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(ScriptsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      oldWidget.repository.revision.removeListener(_changed);
      widget.repository.revision.addListener(_changed);
    }
    if (widget.initialSelection != oldWidget.initialSelection &&
        widget.initialSelection != selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(widget.initialSelection);
      });
    }
    if (targetSession != null &&
        !widget.targets.any((item) => identical(item.session, targetSession))) {
      targetSession = null;
    }
  }

  @override
  void dispose() {
    widget.repository.revision.removeListener(_changed);
    name.dispose();
    body.dispose();
    search.dispose();
    super.dispose();
  }

  void _select(String? key) {
    selected = key;
    _savedName = key ?? '';
    _savedBody = key == null ? '' : widget.repository.snippets[key] ?? '';
    name.text = _savedName;
    body.text = _savedBody;
    _authority = widget.repository.epoch;
    editorOpen = true;
    targetSession = null;
    _status = null;
  }

  Future<bool> _canLeave() async =>
      !busy &&
      (!_dirty ||
          await confirmDialog(
            context,
            context.l10n.scriptDiscard,
            context.l10n.scriptDiscardNote,
          ));

  Future<void> _open([String? key]) async {
    if (busy || _switching || widget.repository.locked) return;
    if (editorOpen && key != null && key == selected) return;
    _switching = true;
    try {
      if (editorOpen && !await _canLeave()) return;
      if (!mounted || widget.repository.locked) return;
      setState(() => _select(key));
      widget.onSelectionChanged?.call(key);
    } finally {
      _switching = false;
    }
  }

  Future<bool> back() async {
    if (!editorOpen) return false;
    if (_switching) return true;
    _switching = true;
    try {
      if (!await _canLeave() || !mounted) return true;
      setState(() {
        editorOpen = false;
        selected = null;
        name.clear();
        body.clear();
        targetSession = null;
      });
      widget.onSelectionChanged?.call(null);
    } finally {
      _switching = false;
    }
    return true;
  }

  Future<void> save({bool remove = false}) async {
    if (busy || _switching) return;
    final repo = widget.repository;
    final original = selected;
    final baseline = _savedBody;
    final content = body.text;
    final key = remove ? original : name.text.trim();
    if (key == null || key.isEmpty || utf8.encode(content).length > 65536) {
      setState(() => _status = _ScriptMessage.invalidName);
      return;
    }
    setState(() {
      busy = true;
      _status = null;
    });
    try {
      if (remove &&
          !await confirmDialog(
            context,
            context.l10n.toolsScriptsDelete,
            context.l10n.scriptDeleteNote(key),
          )) {
        return;
      }
      if (!mounted) return;
      await repo.update((draft) {
        if (original != null && draft.snippets[original] != baseline) {
          throw _ScriptMessage.changed;
        }
        if (!remove && key != original && draft.snippets.containsKey(key)) {
          throw _ScriptMessage.nameExists;
        }
        if (remove || (original != null && key != original)) {
          draft.snippets.remove(original);
        }
        if (!remove) draft.snippets[key] = content;
      }, authority: _authority);
      if (!mounted) return;
      setState(() {
        if (remove) {
          editorOpen = false;
          selected = null;
          name.clear();
          body.clear();
          targetSession = null;
        } else {
          selected = key;
          name.text = key;
          _savedName = key;
          _savedBody = content;
        }
        _status = remove ? _ScriptMessage.deleted : _ScriptMessage.saved;
      });
      widget.onSelectionChanged?.call(selected);
    } catch (error) {
      if (mounted) {
        setState(
          () => _status = error is _ScriptMessage
              ? error
              : _ScriptMessage.saveFailed,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void insert() {
    final target = targetSession;
    if (target == null ||
        !widget.targets.any((item) => identical(item.session, target))) {
      setState(() => _status = _ScriptMessage.selectTarget);
      return;
    }
    if (widget.repository.locked ||
        !target.connected ||
        target.closed ||
        target.input.locked) {
      setState(() => _status = _ScriptMessage.targetUnavailable);
      return;
    }
    target.terminal.paste(body.text);
    setState(() => _status = _ScriptMessage.pasted);
  }

  String _messageText(AppLocalizations l10n) => switch (_status!) {
    _ScriptMessage.invalidName => l10n.toolsScriptsInvalidName,
    _ScriptMessage.deleted => l10n.toolsScriptsDeleted,
    _ScriptMessage.saved => l10n.toolsScriptsSaved,
    _ScriptMessage.saveFailed => l10n.toolsScriptsSaveFailed,
    _ScriptMessage.nameExists => l10n.scriptNameExists,
    _ScriptMessage.changed => l10n.scriptChanged,
    _ScriptMessage.selectTarget => l10n.toolsScriptsSelectTarget,
    _ScriptMessage.targetUnavailable => l10n.toolsScriptsTargetUnavailable,
    _ScriptMessage.pasted => l10n.toolsScriptsPasted,
  };

  Widget _message(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      _messageText(context.l10n),
      key: const Key('script-message'),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color:
            _status == _ScriptMessage.saved ||
                _status == _ScriptMessage.pasted ||
                _status == _ScriptMessage.deleted
            ? Theme.of(context).colorScheme.onSurfaceVariant
            : Theme.of(context).colorScheme.error,
      ),
    ),
  );

  Widget _editor(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ColoredBox(
      key: _editorKey,
      color: colors.surface,
      child: Column(
        key: const Key('script-editor'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selected == null ? l10n.scriptNew : l10n.scriptEdit,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  key: const Key('script-editor-close'),
                  tooltip: l10n.toolsClose,
                  onPressed: busy ? null : back,
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  key: const Key('script-name'),
                  controller: name,
                  enabled: !busy,
                  decoration: InputDecoration(
                    labelText: l10n.toolsScriptsNameLabel,
                    hintText: l10n.toolsScriptsNameHint,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('script-body'),
                  controller: body,
                  enabled: !busy,
                  minLines: 6,
                  maxLines: 12,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: SalpTokens.monoFontFamily,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.toolsScriptsContent,
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.toolsScriptsPreviewNote,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  l10n.toolsScriptsTargetTitle,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TerminalSession>(
                  key: ValueKey(targetSession),
                  initialValue: targetSession,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n.toolsScriptsTargetTitle,
                  ),
                  items: [
                    for (final target in widget.targets)
                      DropdownMenuItem(
                        value: target.session,
                        child: Text(
                          target.session.connected
                              ? target.label
                              : l10n.toolsScriptsTargetDisconnected(
                                  target.label,
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() => targetSession = value),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.toolsScriptsTargetNote,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('script-paste'),
                  onPressed: busy ? null : insert,
                  icon: const Icon(Icons.content_paste, size: 18),
                  label: Text(l10n.toolsScriptsPaste),
                ),
                if (_status != null) _message(context),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('script-save'),
                  onPressed: busy ? null : save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(l10n.toolsScriptsSave),
                ),
                TextButton.icon(
                  key: const Key('script-delete'),
                  onPressed: busy || selected == null
                      ? null
                      : () => save(remove: true),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(l10n.toolsScriptsDelete),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _library(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = search.text.trim().toLowerCase();
    final entries =
        widget.repository.snippets.entries
            .where((entry) => entry.key.toLowerCase().contains(query))
            .toList()
          ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('script-new'),
              onPressed: busy ? null : () => _open(),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.scriptNew),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.toolsScriptsTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                l10n.toolsScriptsCount(entries.length),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('script-search'),
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l10n.toolsScriptsSearch,
                  prefixIcon: const Icon(Icons.search, size: 20),
                ),
              ),
              if (!editorOpen && _status != null) _message(context),
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      l10n.toolsScriptsNoMatches,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = ((constraints.maxWidth - 32 + 12) / 300)
                        .floor()
                        .clamp(1, 12);
                    final width =
                        ((constraints.maxWidth - 32 - (columns - 1) * 12) /
                                columns)
                            .clamp(0.0, double.infinity);
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final entry in entries)
                              SizedBox(
                                width: width,
                                child: Material(
                                  color: colors.surfaceContainerLow,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      SalpTokens.radiusControl,
                                    ),
                                    side: BorderSide(
                                      color: editorOpen && selected == entry.key
                                          ? colors.primary
                                          : colors.outlineVariant,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    key: ValueKey('script-card-${entry.key}'),
                                    onTap: busy ? null : () => _open(entry.key),
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            Icons.code,
                                            size: 20,
                                            color: colors.primary,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  entry.key,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .titleSmall,
                                                ),
                                                const SizedBox(height: 8),
                                                Text(
                                                  entry.value.replaceAll(
                                                    RegExp(r'[\r\n]+'),
                                                    '  ',
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        fontFamily: SalpTokens
                                                            .monoFontFamily,
                                                        color: colors
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 740;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            right: editorOpen && wide ? 341 : 0,
            child: Offstage(
              offstage: editorOpen && !wide,
              child: _library(context),
            ),
          ),
          if (editorOpen)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: wide ? 341 : constraints.maxWidth,
              child: Row(
                children: [
                  if (wide) const VerticalDivider(width: 1),
                  Expanded(child: _editor(context)),
                ],
              ),
            ),
        ],
      );
    },
  );
}
