import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'terminal_macro.dart';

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
  late final int authority;
  late final int generation;
  final composer = TextEditingController();
  bool macroMode = false, recording = false;
  String macro = '';
  TextEditingValue previous = TextEditingValue.empty;

  @override
  void initState() {
    super.initState();
    authority = widget.repository.epoch;
    generation = widget.session.input.generation;
    composer.addListener(recordEdit);
  }

  void recordEdit() {
    if (!recording || !composer.value.composing.isCollapsed) return;
    final value = composer.value;
    final input = TerminalMacro.edit(previous, value);
    previous = value;
    appendMacro(input);
  }

  void appendMacro(String value) {
    setState(() {
      if (utf8.encode(macro + value).length > 65536) {
        recording = false;
        message = LocalizedException((l10n) => l10n.auxMacroLimit);
      } else {
        macro += value;
      }
    });
  }

  void toggleRecording() {
    setState(() {
      if (!recording) {
        composer.clear();
        previous = composer.value;
      }
      recording = !recording;
    });
  }

  Future<void> playMacro() async {
    final input = macro;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.auxMacroConfirmTitle),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(context.l10n.auxMacroConfirmNote),
                const Divider(),
                SelectableText(TerminalMacro.preview(input)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.auxCommonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.auxMacroConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      check();
      if (!widget.session.connected || widget.session.input.locked) {
        throw StateError('unavailable');
      }
      widget.session.executions.endInteractive();
      widget.session.interactionEpoch++;
      await widget.session.input.send(
        Uint8List.fromList(utf8.encode(input)),
        generation,
        authorize: check,
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(
          () => message = LocalizedException(
            (l10n) => l10n.auxSnippetsSessionUnavailable,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String query = '';
  LocalizedException? message;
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
    composer.dispose();
    super.dispose();
  }

  Future<void> save({bool remove = false}) async {
    setState(() => busy = true);
    final repo = widget.repository;
    final key = name.text.trim();
    final content = macroMode ? TerminalMacro.encode(macro) : body.text;
    try {
      check();
      if (key.isEmpty ||
          utf8.encode(macroMode ? macro : body.text).length > 65536) {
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.auxSnippetsTitle),
          if (message != null)
            Text(
              message!.resolve(context.l10n),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
      content: SizedBox(
        width: 680,
        height: MediaQuery.sizeOf(context).height * .6,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      onPressed: busy || recording
                          ? null
                          : () => setState(() {
                              name.text = entry.key;
                              final decoded = TerminalMacro.decode(entry.value);
                              macroMode = decoded != null;
                              recording = false;
                              composer.clear();
                              macro = decoded ?? '';
                              body.text = decoded == null ? entry.value : '';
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
              const SizedBox(height: SalpTokens.space3),
              Wrap(
                spacing: SalpTokens.space2,
                children: [
                  ChoiceChip(
                    label: Text(l10n.auxMacroSnippetMode),
                    selected: !macroMode,
                    onSelected: busy || recording
                        ? null
                        : (_) => setState(() => macroMode = false),
                  ),
                  ChoiceChip(
                    label: Text(l10n.auxMacroMode),
                    selected: macroMode,
                    onSelected: busy || recording
                        ? null
                        : (_) => setState(() => macroMode = true),
                  ),
                ],
              ),
              if (macroMode) ...[
                const Divider(),
                Text(l10n.auxMacroNotice),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Icon(
                        recording
                            ? Icons.fiber_manual_record
                            : Icons.stop_circle_outlined,
                        color: recording
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: SalpTokens.space2),
                      Expanded(
                        child: Text(
                          recording
                              ? l10n.auxMacroRecording
                              : l10n.auxMacroIdle,
                        ),
                      ),
                    ],
                  ),
                ),
                TextField(
                  key: const ValueKey('macro-composer'),
                  controller: composer,
                  enabled: !busy,
                  minLines: 2,
                  maxLines: 5,
                  decoration: InputDecoration(labelText: l10n.auxMacroComposer),
                ),
                Wrap(
                  spacing: SalpTokens.space2,
                  children: [
                    OutlinedButton(
                      onPressed: busy ? null : toggleRecording,
                      child: Text(
                        recording ? l10n.auxMacroStop : l10n.auxMacroStart,
                      ),
                    ),
                    TextButton(
                      onPressed: busy || recording
                          ? null
                          : () {
                              appendMacro(TerminalMacro.text(composer.text));
                              composer.clear();
                            },
                      child: Text(l10n.auxMacroAdd),
                    ),
                    for (final key in {
                      l10n.auxMacroEnter: '\r',
                      l10n.auxMacroTab: '\t',
                      l10n.auxMacroBackspace: '\x7f',
                      l10n.auxMacroLeft: '\x1b[D',
                      l10n.auxMacroRight: '\x1b[C',
                    }.entries)
                      TextButton(
                        onPressed: busy || recording
                            ? null
                            : () => appendMacro(key.value),
                        child: Text(key.key),
                      ),
                    TextButton(
                      onPressed: busy || recording
                          ? null
                          : () => setState(() => macro = ''),
                      child: Text(l10n.auxMacroClear),
                    ),
                  ],
                ),
                const Divider(),
                Text(
                  l10n.auxMacroPreview,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                SelectableText(
                  macro.isEmpty
                      ? l10n.auxMacroEmpty
                      : TerminalMacro.preview(macro),
                ),
              ] else ...[
                TextField(
                  controller: body,
                  enabled: !busy,
                  minLines: 5,
                  maxLines: 12,
                  decoration: InputDecoration(
                    labelText: l10n.auxSnippetsBodyLabel,
                  ),
                ),
                Text(l10n.auxSnippetsNote),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        TextButton(
          onPressed: busy || recording ? null : () => save(remove: true),
          child: Text(l10n.auxSnippetsDelete),
        ),
        OutlinedButton(
          onPressed: busy || recording ? null : save,
          child: Text(l10n.auxSnippetsSave),
        ),
        FilledButton(
          onPressed:
              busy ||
                  recording ||
                  !widget.session.connected ||
                  (macroMode && macro.isEmpty)
              ? null
              : macroMode
              ? playMacro
              : insert,
          child: Text(macroMode ? l10n.auxMacroPlay : l10n.auxSnippetsPaste),
        ),
      ],
    );
  }
}
