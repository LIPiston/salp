import 'package:material_ui/material_ui.dart';

import '../core/repository.dart';
import '../l10n/localization.dart';

class LogCommentDialog extends StatefulWidget {
  const LogCommentDialog({
    super.key,
    required this.repository,
    required this.path,
    required this.authority,
  });

  final Repository repository;
  final String path;
  final int authority;

  @override
  State<LogCommentDialog> createState() => _LogCommentDialogState();
}

class _LogCommentDialogState extends State<LogCommentDialog> {
  late final input = TextEditingController(
    text: widget.repository.logComments[widget.path] ?? '',
  );
  bool busy = false;
  Object? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.setLogComment(
        widget.path,
        input.text,
        widget.authority,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e
              : LocalizedException((l10n) => l10n.toolsLogsCommentFailed),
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
      title: Text(l10n.toolsLogsComment),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('log-comment-input'),
                controller: input,
                enabled: !busy,
                autofocus: true,
                minLines: 3,
                maxLines: 6,
                maxLength: 2000,
                decoration: InputDecoration(
                  labelText: l10n.toolsLogsComment,
                  hintText: l10n.toolsLogsCommentHint,
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.toolsLogsCommentNote),
              if (error != null)
                Text(
                  '$error',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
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
          key: const Key('log-comment-save'),
          onPressed: busy ? null : save,
          child: Text(l10n.hostEditorSave),
        ),
      ],
    );
  }
}
