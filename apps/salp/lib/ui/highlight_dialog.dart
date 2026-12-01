import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../core/appearance.dart';
import '../core/highlight.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

class HighlightDialog extends StatefulWidget {
  const HighlightDialog({super.key, required this.repository, this.hostId});
  final String? hostId;
  final Repository repository;
  @override
  State<HighlightDialog> createState() => _HighlightDialogState();
}

class _HighlightDialogState extends State<HighlightDialog> {
  final pattern = TextEditingController();
  final terminal = Terminal()
    ..write(
      'ERROR: connection refused\r\nWARN: retrying\r\nOK: connected 中文\r\n\x1b[34mERROR with explicit ANSI\x1b[0m',
    );
  late final authority = widget.repository.epoch;
  late List<HighlightRule> rules;
  bool inherit = false;
  late final highlighter = TerminalHighlighter(terminal, rules);
  bool enabled = true, regex = false, wholeLine = false, busy = false;
  int color = 0xffe98686;
  Object? error;
  @override
  void initState() {
    super.initState();
    final override = widget.repository.hostHighlight[widget.hostId];
    inherit = widget.hostId != null && override == null;
    enabled = override == null
        ? widget.repository.highlightEnabled
        : override['enabled'] == true;
    rules =
        (override == null
                ? widget.repository.highlightRules
                : (override['rules'] as List).map(
                    (r) => Map<String, dynamic>.from(r as Map),
                  ))
            .map(HighlightRule.fromJson)
            .toList();
    refresh();
  }

  @override
  void dispose() {
    highlighter.dispose();
    pattern.dispose();
    super.dispose();
  }

  void refresh() => highlighter.update(
    inherit
        ? (widget.repository.highlightEnabled
              ? widget.repository.highlightRules
                    .map(HighlightRule.fromJson)
                    .toList()
              : [])
        : enabled
        ? rules
        : [],
  );
  void add() {
    try {
      final rule = HighlightRule(
        pattern.text,
        color,
        regex: regex,
        wholeLine: wholeLine,
      )..validate();
      if (rules.length >= 64) {
        throw LocalizedFormatException((l10n) => l10n.auxHighlightRuleLimit);
      }
      setState(() {
        rules.add(rule);
        pattern.clear();
        error = null;
        refresh();
      });
    } catch (e) {
      setState(
        () => error = e is FormatException
            ? e
            : LocalizedException((l10n) => l10n.auxHighlightInvalid),
      );
    }
  }

  Future<void> save() async {
    final repo = widget.repository;
    final nextRules = rules.map((r) => r.toJson()).toList();
    final nextEnabled = enabled;
    setState(() => busy = true);
    try {
      repo.checkAuthority(authority);
      await repo.update((draft) {
        if (widget.hostId == null) {
          draft.highlightRules = nextRules;
          draft.highlightEnabled = nextEnabled;
        } else if (inherit) {
          draft.hostHighlight.remove(widget.hostId);
        } else {
          draft.hostHighlight[widget.hostId!] = {
            'enabled': nextEnabled,
            'rules': nextRules,
          };
        }
      }, authority: authority);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = LocalizedException((l10n) => l10n.auxHighlightSaveFailed),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.hostId == null
            ? l10n.auxHighlightTitleGlobal
            : l10n.auxHighlightTitleHost,
      ),
      content: SizedBox(
        width: 680,
        height: MediaQuery.sizeOf(context).height * .7,
        child: ListView(
          children: [
            if (widget.hostId != null)
              SwitchListTile(
                title: Text(l10n.auxHighlightInherit),
                value: inherit,
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        inherit = v;
                        refresh();
                      }),
              ),
            if (inherit) Text(l10n.auxHighlightInheritHint),
            SwitchListTile(
              title: Text(l10n.auxHighlightEnable),
              subtitle: Text(l10n.auxHighlightEnableHint),
              value: enabled,
              onChanged: busy || inherit
                  ? null
                  : (v) => setState(() {
                      enabled = v;
                      refresh();
                    }),
            ),
            Text(l10n.auxHighlightOrderInfo),
            for (final (index, rule) in rules.indexed)
              ListTile(
                leading: Icon(Icons.circle, color: Color(rule.color), size: 14),
                title: Text(rule.pattern),
                subtitle: Text(
                  '${rule.regex ? l10n.auxHighlightRegex : l10n.auxHighlightLiteral}'
                  ' · '
                  '${rule.wholeLine ? l10n.auxHighlightWholeLine : l10n.auxHighlightSegment}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: l10n.auxHighlightRaise,
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: busy || inherit || index == 0
                          ? null
                          : () => setState(() {
                              rules.removeAt(index);
                              rules.insert(index - 1, rule);
                              refresh();
                            }),
                    ),
                    IconButton(
                      tooltip: l10n.auxHighlightDelete,
                      icon: const Icon(Icons.close),
                      onPressed: busy || inherit
                          ? null
                          : () => setState(() {
                              rules.removeAt(index);
                              refresh();
                            }),
                    ),
                  ],
                ),
              ),
            TextField(
              controller: pattern,
              enabled: !busy && !inherit,
              maxLength: 256,
              decoration: InputDecoration(
                labelText: l10n.auxHighlightPatternLabel,
              ),
            ),
            Wrap(
              children: [
                FilterChip(
                  label: Text(l10n.auxHighlightRegexExpression),
                  selected: regex,
                  onSelected: busy || inherit
                      ? null
                      : (v) => setState(() => regex = v),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(l10n.auxHighlightWholeLineToggle),
                  selected: wholeLine,
                  onSelected: busy || inherit
                      ? null
                      : (v) => setState(() => wholeLine = v),
                ),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: color,
                  items:
                      {
                            0xffe98686: l10n.auxHighlightColorRed,
                            0xffe1c480: l10n.auxHighlightColorYellow,
                            0xff6bb9aa: l10n.auxHighlightColorTeal,
                            0xff84b6e8: l10n.auxHighlightColorBlue,
                            0xffcda0e8: l10n.auxHighlightColorPurple,
                          }.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                e.value,
                                style: TextStyle(color: Color(e.key)),
                              ),
                            ),
                          )
                          .toList(),
                  onChanged: busy || inherit
                      ? null
                      : (v) => setState(() => color = v!),
                ),
                TextButton(
                  onPressed: busy || inherit ? null : add,
                  child: Text(l10n.auxHighlightAddPreview),
                ),
              ],
            ),
            if (error != null) Text('$error'),
            SizedBox(
              height: 150,
              child: ValueListenableBuilder<AppearanceSettings>(
                valueListenable: widget.repository.appearance,
                builder: (context, appearance, _) => TerminalView(
                  terminal,
                  readOnly: true,
                  textStyle: salpTerminalStyle(appearance),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(l10n.auxHighlightSave),
        ),
      ],
    );
  }
}
