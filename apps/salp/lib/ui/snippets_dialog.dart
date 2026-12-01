import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';

class SnippetsDialog extends StatefulWidget {
  const SnippetsDialog({
    super.key,
    required this.repository,
    required this.session,
  });
  final Repository repository;
  final TerminalSession session;
  @override
  State<SnippetsDialog> createState() => _SnippetsDialogState();
}

class _SnippetsDialogState extends State<SnippetsDialog> {
  final name = TextEditingController(), body = TextEditingController();
  late final authority = widget.repository.epoch;
  late final generation = widget.session.input.generation;
  String query = '';
  Object? message;
  String? selectedGroup;
  String groupOf(String name) {
    final separator = name.indexOf('/');
    return separator < 0 ? '' : name.substring(0, separator).trim();
  }

  bool busy = false;
  void check() {
    widget.repository.checkAuthority(authority);
    if (widget.session.closed ||
        widget.session.input.generation != generation) {
      throw LocalizedStateError((l10n) => l10n.auxSnippetsSessionChanged);
    }
  }

  @override
  void dispose() {
    name.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> save({bool remove = false}) async {
    setState(() => busy = true);
    final repo = widget.repository;
    final key = name.text.trim();
    final content = body.text;
    try {
      check();
      if (key.isEmpty || body.text.length > 65536) {
        throw LocalizedFormatException((l10n) => l10n.auxSnippetsInvalid);
      }
      await repo.update((draft) {
        if (remove) {
          draft.snippets.remove(key);
        } else {
          draft.snippets[key] = content;
        }
      }, authority: authority);
      if (mounted) {
        setState(
          () => message = LocalizedException(
            (l10n) => remove ? l10n.auxSnippetsDeleted : l10n.auxSnippetsSaved,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => message = LocalizedException((l10n) => l10n.auxSnippetsFailed),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void insert() {
    try {
      check();
      if (!widget.session.connected) {
        throw LocalizedStateError((l10n) => l10n.auxSnippetsNotConnected);
      }
      widget.session.terminal.paste(body.text);
      Navigator.pop(context);
    } catch (_) {
      setState(
        () => message = LocalizedException(
          (l10n) => l10n.auxSnippetsSessionUnavailable,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries =
        widget.repository.snippets.entries
            .where(
              (e) =>
                  e.key.toLowerCase().contains(query.toLowerCase()) &&
                  (selectedGroup == null || groupOf(e.key) == selectedGroup),
            )
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final groups = widget.repository.snippets.keys.map(groupOf).toSet().toList()
      ..sort();
    return AlertDialog(
      title: Text(l10n.auxSnippetsTitle),
      content: SizedBox(
        width: 680,
        height: MediaQuery.sizeOf(context).height * .6,
        child: ListView(
          children: [
            TextField(
              onChanged: (v) => setState(() => query = v),
              decoration: InputDecoration(labelText: l10n.auxSnippetsSearch),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l10n.auxSnippetsAll),
                  selected: selectedGroup == null,
                  onSelected: (_) => setState(() => selectedGroup = null),
                ),
                for (final group in groups)
                  ChoiceChip(
                    label: Text(
                      group.isEmpty ? l10n.auxSnippetsUngrouped : group,
                    ),
                    selected: selectedGroup == group,
                    onSelected: (_) => setState(() => selectedGroup = group),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final entry in entries)
                  ActionChip(
                    label: Text(entry.key),
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            name.text = entry.key;
                            body.text = entry.value;
                          }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: name,
              enabled: !busy,
              decoration: InputDecoration(
                labelText: l10n.auxSnippetsNameLabel,
                hintText: l10n.auxSnippetsNameHint,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: body,
              enabled: !busy,
              minLines: 5,
              maxLines: 12,
              decoration: InputDecoration(labelText: l10n.auxSnippetsBodyLabel),
            ),
            Text(l10n.auxSnippetsNote),
            if (message != null) Text('$message'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        TextButton(
          onPressed: busy ? null : () => save(remove: true),
          child: Text(l10n.auxSnippetsDelete),
        ),
        OutlinedButton(
          onPressed: busy ? null : save,
          child: Text(l10n.auxSnippetsSave),
        ),
        FilledButton(
          onPressed: busy || !widget.session.connected ? null : insert,
          child: Text(l10n.auxSnippetsPaste),
        ),
      ],
    );
  }
}
