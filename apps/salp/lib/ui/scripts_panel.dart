import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';

class ScriptTarget {
  const ScriptTarget({required this.label, required this.session});
  final String label;
  final TerminalSession session;
}

enum _ScriptMessage {
  selectToDelete,
  invalidName,
  deleted,
  saved,
  saveFailed,
  selectTarget,
  targetUnavailable,
  pasted,
}

/// Data-backed script management. Scripts are plain repository snippets:
/// nothing runs automatically, and insertion happens only into an explicitly
/// selected, currently connected terminal.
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
  State<ScriptsPanel> createState() => _ScriptsPanelState();
}

class _ScriptsPanelState extends State<ScriptsPanel> {
  final name = TextEditingController();
  final body = TextEditingController();
  String query = '';
  String? selected;
  TerminalSession? targetSession;
  bool busy = false;
  _ScriptMessage? message;

  @override
  void initState() {
    super.initState();
    _select(widget.initialSelection, notify: false);
  }

  @override
  void didUpdateWidget(ScriptsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSelection != oldWidget.initialSelection &&
        widget.initialSelection != selected) {
      _select(widget.initialSelection, notify: false);
    }
    final current = targetSession;
    if (current != null &&
        !widget.targets.any((target) => identical(target.session, current))) {
      targetSession = null;
    }
  }

  @override
  void dispose() {
    name.dispose();
    body.dispose();
    super.dispose();
  }

  void _select(String? key, {bool notify = true}) {
    selected = key;
    if (key != null && widget.repository.snippets.containsKey(key)) {
      name.text = key;
      body.text = widget.repository.snippets[key]!;
    }
    if (notify) widget.onSelectionChanged?.call(key);
  }

  Future<void> save({bool remove = false}) async {
    if (busy) return;
    final repo = widget.repository;
    final content = body.text;
    final authority = repo.epoch;
    final String key;
    if (remove) {
      final selectedKey = selected;
      if (selectedKey == null || !repo.snippets.containsKey(selectedKey)) {
        setState(() => message = _ScriptMessage.selectToDelete);
        return;
      }
      key = selectedKey;
    } else {
      key = name.text.trim();
      if (key.isEmpty || content.length > 65536) {
        setState(() => message = _ScriptMessage.invalidName);
        return;
      }
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await repo.update((draft) {
        if (remove) {
          draft.snippets.remove(key);
        } else {
          draft.snippets[key] = content;
        }
      }, authority: authority);
      if (!mounted) return;
      setState(() {
        selected = remove ? null : key;
        message = remove ? _ScriptMessage.deleted : _ScriptMessage.saved;
        if (remove) {
          name.clear();
          body.clear();
        }
      });
      widget.onSelectionChanged?.call(selected);
    } catch (_) {
      if (mounted) setState(() => message = _ScriptMessage.saveFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void insert() {
    final target = targetSession;
    if (target == null ||
        !widget.targets.any((item) => identical(item.session, target))) {
      setState(() => message = _ScriptMessage.selectTarget);
      return;
    }
    if (!target.connected || target.input.locked) {
      setState(() => message = _ScriptMessage.targetUnavailable);
      return;
    }
    target.terminal.paste(body.text);
    setState(() => message = _ScriptMessage.pasted);
  }

  void clearForm() {
    setState(() {
      name.clear();
      body.clear();
      selected = null;
      targetSession = null;
      message = null;
    });
    widget.onSelectionChanged?.call(null);
  }

  String _messageText(AppLocalizations l10n) => switch (message!) {
    _ScriptMessage.selectToDelete => l10n.toolsScriptsSelectToDelete,
    _ScriptMessage.invalidName => l10n.toolsScriptsInvalidName,
    _ScriptMessage.deleted => l10n.toolsScriptsDeleted,
    _ScriptMessage.saved => l10n.toolsScriptsSaved,
    _ScriptMessage.saveFailed => l10n.toolsScriptsSaveFailed,
    _ScriptMessage.selectTarget => l10n.toolsScriptsSelectTarget,
    _ScriptMessage.targetUnavailable => l10n.toolsScriptsTargetUnavailable,
    _ScriptMessage.pasted => l10n.toolsScriptsPasted,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries =
        widget.repository.snippets.entries
            .where(
              (entry) => entry.key.toLowerCase().contains(query.toLowerCase()),
            )
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));

    Widget card({required Key key, required Widget child}) => Card(
      key: key,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );

    final editor = card(
      key: const Key('script-editor-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.article_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Text(l10n.toolsScriptsContent, style: theme.textTheme.titleLarge),
              const Spacer(),
              if (selected != null)
                Text(
                  l10n.toolsScriptsSelected(selected!),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: InputDecoration(
              labelText: l10n.toolsScriptsSearch,
              prefixIcon: const Icon(Icons.search, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                l10n.toolsScriptsNoMatches,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in entries)
                  ActionChip(
                    label: Text(entry.key),
                    backgroundColor: selected == entry.key
                        ? colors.primaryContainer
                        : null,
                    labelStyle: selected == entry.key
                        ? theme.textTheme.labelLarge?.copyWith(
                            color: colors.onPrimaryContainer,
                          )
                        : null,
                    onPressed: busy
                        ? null
                        : () => setState(() => _select(entry.key)),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('script-name'),
            controller: name,
            enabled: !busy,
            decoration: InputDecoration(
              labelText: l10n.toolsScriptsNameLabel,
              hintText: l10n.toolsScriptsNameHint,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('script-body'),
            controller: body,
            enabled: !busy,
            minLines: 4,
            maxLines: 10,
            decoration: InputDecoration(
              labelText: l10n.toolsScriptsPreviewLabel,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.toolsScriptsPreviewNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 12),
            Text(
              _messageText(l10n),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : save,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(l10n.toolsScriptsSave),
              ),
              TextButton.icon(
                onPressed: busy || selected == null
                    ? null
                    : () => save(remove: true),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(l10n.toolsScriptsDelete),
              ),
              FilledButton.icon(
                onPressed: busy ? null : insert,
                icon: const Icon(Icons.content_paste, size: 18),
                label: Text(l10n.toolsScriptsPaste),
              ),
              TextButton.icon(
                onPressed: busy ? null : clearForm,
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: Text(l10n.toolsScriptsClear),
              ),
            ],
          ),
        ],
      ),
    );

    final target = card(
      key: const Key('script-target-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.terminal_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Text(
                l10n.toolsScriptsTargetTitle,
                style: theme.textTheme.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.toolsScriptsTargetNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<TerminalSession>(
            // The FormField keeps its own value. Re-key on the selected session
            // so removing that target recreates the field with a null value
            // instead of leaving a value that is no longer in items.
            key: ValueKey(targetSession),
            initialValue: targetSession,
            decoration: InputDecoration(
              labelText: l10n.toolsScriptsTargetLabel,
            ),
            items: [
              for (final target in widget.targets)
                DropdownMenuItem(
                  value: target.session,
                  child: Text(
                    target.session.connected
                        ? target.label
                        : l10n.toolsScriptsTargetDisconnected(target.label),
                  ),
                ),
            ],
            onChanged: busy
                ? null
                : (value) => setState(() => targetSession = value),
          ),
          const SizedBox(height: 12),
          if (targetSession == null)
            Text(
              l10n.toolsScriptsNoTarget,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.secondaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.terminal,
                    size: 20,
                    color: colors.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      targetSession!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.errorContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.error.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.toolsScriptsDanger,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.toolsScriptsTitle,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.toolsScriptsDescription,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      l10n.toolsScriptsCount(entries.length),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: editor),
                    const SizedBox(width: 20),
                    SizedBox(width: 320, child: target),
                  ],
                )
              else ...[
                editor,
                const SizedBox(height: 16),
                target,
              ],
            ],
          ),
        );
      },
    );
  }
}
