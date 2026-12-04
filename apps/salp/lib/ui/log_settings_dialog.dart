import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/log_policy.dart';
import '../core/repository.dart';
import '../core/session_log.dart';
import '../l10n/localization.dart';

class LogSettingsDialog extends StatefulWidget {
  const LogSettingsDialog({super.key, required this.repository});
  final Repository repository;
  @override
  State<LogSettingsDialog> createState() => _LogSettingsDialogState();
}

class _LogSettingsDialogState extends State<LogSettingsDialog> {
  late final authority = widget.repository.epoch;
  late bool enabled = widget.repository.logPolicy.enabled;
  late int days = widget.repository.logPolicy.retentionDays;
  late int total = widget.repository.logPolicy.maxTotalBytes;
  late bool redact = widget.repository.logPolicy.redact;
  late final rules = TextEditingController(
    text: widget.repository.logPolicy.redactRules.join('\n'),
  );
  bool busy = false;
  Object? error;

  @override
  void dispose() {
    rules.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final policy = LogPolicy(
        enabled: enabled,
        retentionDays: days,
        maxTotalBytes: total,
        redact: redact,
        redactRules: rules.text.split('\n').where((s) => s.isNotEmpty).toList(),
      );
      await widget.repository.update(
        (draft) => draft.logPolicy = policy,
        authority: authority,
      );
      await SessionLog.pruneTree(
        Directory('${widget.repository.directory.path}/logs'),
        policy: policy,
      );
      widget.repository.checkAuthority(authority);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e
              : LocalizedException((l10n) => l10n.auxLogsSaveFailed),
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
      title: Text(l10n.auxLogsTitle),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.auxLogsIntro),
              SwitchListTile(
                title: Text(l10n.auxLogsEnabled),
                subtitle: Text(l10n.auxLogsEnabledHelp),
                value: enabled,
                onChanged: busy
                    ? null
                    : (value) => setState(() => enabled = value),
              ),
              DropdownButtonFormField<int>(
                initialValue: days,
                decoration: InputDecoration(labelText: l10n.auxLogsRetention),
                items: [
                  for (final value in LogPolicy.retentionChoices)
                    DropdownMenuItem(
                      value: value,
                      child: Text(l10n.auxLogsDays(value)),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => days = value!),
              ),
              DropdownButtonFormField<int>(
                initialValue: total,
                decoration: InputDecoration(labelText: l10n.auxLogsMaxTotal),
                items: [
                  for (final value in LogPolicy.sizeChoices)
                    DropdownMenuItem(
                      value: value,
                      child: Text('${value ~/ (1024 * 1024)} MiB'),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => total = value!),
              ),
              SwitchListTile(
                title: Text(l10n.auxLogsRedact),
                value: redact,
                onChanged: busy
                    ? null
                    : (value) => setState(() => redact = value),
              ),
              TextField(
                controller: rules,
                enabled: !busy,
                minLines: 3,
                maxLines: 6,
                maxLength: 8224,
                decoration: InputDecoration(
                  labelText: l10n.auxLogsSecretsLabel,
                  helperText: l10n.auxLogsSecretsHelp,
                ),
              ),
              Text(l10n.auxLogsRedactNote),
              if (error != null) Text('$error'),
              if (busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(l10n.auxLogsSave),
        ),
      ],
    );
  }
}
