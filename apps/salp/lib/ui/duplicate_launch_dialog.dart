import 'package:material_ui/material_ui.dart';

import '../core/duplicate_launch.dart';
import '../l10n/localization.dart';

/// Asks what to do with the already-running hidden instance. The dialog cannot
/// be dismissed without choosing one of the two actions so the window never
/// remains visible without an explicit decision.
Future<DuplicateLaunchDialogResult?> showDuplicateLaunchDialog(
  BuildContext context,
) => showDialog<DuplicateLaunchDialogResult>(
  context: context,
  barrierDismissible: false,
  builder: (context) => const _DuplicateLaunchDialog(),
);

class _DuplicateLaunchDialog extends StatefulWidget {
  const _DuplicateLaunchDialog();

  @override
  State<_DuplicateLaunchDialog> createState() => _DuplicateLaunchDialogState();
}

class _DuplicateLaunchDialogState extends State<_DuplicateLaunchDialog> {
  bool _remember = false;

  void _close(DuplicateLaunchChoice choice) {
    Navigator.pop(
      context,
      DuplicateLaunchDialogResult(choice: choice, remember: _remember),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const Key('duplicate-launch-dialog'),
      title: Text(l10n.duplicateLaunchTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.duplicateLaunchDescription),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const Key('duplicate-launch-remember'),
              value: _remember,
              onChanged: (value) => setState(() => _remember = value ?? false),
              title: Text(l10n.duplicateLaunchRemember),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('duplicate-launch-close'),
          onPressed: () => _close(DuplicateLaunchChoice.close),
          child: Text(l10n.duplicateLaunchClose),
        ),
        FilledButton(
          key: const Key('duplicate-launch-open'),
          onPressed: () => _close(DuplicateLaunchChoice.open),
          child: Text(l10n.duplicateLaunchOpen),
        ),
      ],
    );
  }
}
