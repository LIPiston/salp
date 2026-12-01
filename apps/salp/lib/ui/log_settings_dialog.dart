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
  late int days = widget.repository.logPolicy.retentionDays;
  late int total = widget.repository.logPolicy.maxTotalBytes;
  late bool redact = widget.repository.logPolicy.redact;
  late final words = TextEditingController(
    text: widget.repository.logPolicy.secrets.join('\n'),
  );
  bool busy = false;
  Object? error;

  @override
  void dispose() {
    words.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final policy = LogPolicy(
        retentionDays: days,
        maxTotalBytes: total,
        redact: redact,
        secrets: words.text
            .split('\n')
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList(),
      );
      if (redact && policy.secrets.isEmpty) {
        throw LocalizedFormatException((l10n) => l10n.auxLogsNeedSecret);
      }
      await widget.repository.update(
        (draft) => draft.logPolicy = policy,
        authority: authority,
      );
      await SessionLog.prune(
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
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('终端日志设置'),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '只在主动开启的会话中记录。设置和敏感词仅在本机加密保存，不同步。脱敏设置用于下次开启的日志，不会修改已有日志。保留期和总量清理会立即应用，活动日志停止后可清理。',
            ),
            DropdownButtonFormField<int>(
              initialValue: days,
              decoration: const InputDecoration(labelText: '保留期限'),
              items: [
                for (final value in LogPolicy.retentionChoices)
                  DropdownMenuItem(value: value, child: Text('$value 天')),
              ],
              onChanged: busy ? null : (value) => setState(() => days = value!),
            ),
            DropdownButtonFormField<int>(
              initialValue: total,
              decoration: const InputDecoration(labelText: '日志总量上限'),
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
              title: const Text('脱敏敏感词'),
              value: redact,
              onChanged: busy
                  ? null
                  : (value) => setState(() => redact = value),
            ),
            TextField(
              controller: words,
              enabled: !busy,
              minLines: 3,
              maxLines: 6,
              maxLength: 8224,
              decoration: const InputDecoration(
                labelText: '字面敏感词（每行一个）',
                helperText: '最多32个，每词最多256字符；区分大小写，保留空格，不使用正则',
              ),
            ),
            const Text('仅替换完全匹配的敏感词；未配置的机密仍可能被记录。脱敏仅影响日志，不改变终端显示。'),
            if (error != null) Text(error!),
            if (busy) const LinearProgressIndicator(),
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
          child: Text(l10n.auxLogsSave),
        ),
      ],
    );
  }
}
