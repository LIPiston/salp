import 'package:material_ui/material_ui.dart';

import '../core/sftp_session.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

/// Selection and confirmation share one surface so the destination directory
/// is visible before the user authorizes any writes.
Future<SftpSession?> selectTransferDestination(
  BuildContext context,
  SftpSession source,
  List<SftpSession> sessions,
  int count,
) => showDialog<SftpSession>(
  context: context,
  builder: (_) =>
      _TransferDialog(source: source, sessions: sessions, count: count),
);

class _TransferDialog extends StatefulWidget {
  const _TransferDialog({
    required this.source,
    required this.sessions,
    required this.count,
  });
  final SftpSession source;
  final List<SftpSession> sessions;
  final int count;

  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  SftpSession? selected;
  void Function()? authorizeDestination;
  late final authorizeSource = widget.source.captureAction();

  bool _ready(SftpSession session) =>
      session.available &&
      session.directoryReady &&
      !session.connecting &&
      !session.loading;

  bool get _canConfirm {
    if (selected == null || !_ready(selected!) || !_ready(widget.source)) {
      return false;
    }
    try {
      authorizeSource();
      authorizeDestination!();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.source, ...widget.sessions]),
    builder: (context, _) {
      final targets = widget.sessions
          .where((s) => !identical(s, widget.source))
          .toSet()
          .toList();
      final colors = Theme.of(context).colorScheme;
      return AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
        ),
        title: Text(context.l10n.filesTransferToSession),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.l10n.filesTransferConfirm(widget.count)),
                const SizedBox(height: SalpTokens.space3),
                Text(
                  '${widget.source.host.label}\n${remoteLabel(widget.source.path)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Divider(),
                if (targets.isEmpty) Text(context.l10n.filesTransferNoSessions),
                for (final target in targets) ...[
                  ListTile(
                    key: ObjectKey(target),
                    dense: true,
                    enabled: _ready(target),
                    selected: identical(selected, target),
                    selectedColor: colors.primary,
                    leading: Icon(
                      identical(selected, target)
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(target.host.label, softWrap: true),
                    subtitle: Text(
                      '${target.host.username}@${target.host.endpoint}\n'
                      '${remoteLabel(target.path)}'
                      '${_ready(target) ? '' : '\n${context.l10n.filesSessionUnavailable}'}',
                    ),
                    onTap: !_ready(target)
                        ? null
                        : () => setState(() {
                            selected = target;
                            authorizeDestination = target.captureAction();
                          }),
                  ),
                  const Divider(height: 1),
                ],
                if (selected != null && !_canConfirm)
                  Text(context.l10n.filesTransferContextChanged),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.filesCancelAction),
          ),
          FilledButton(
            key: const Key('sftp-transfer-confirm'),
            onPressed: !_canConfirm
                ? null
                : () {
                    authorizeSource();
                    authorizeDestination!();
                    Navigator.pop(context, selected);
                  },
            child: Text(context.l10n.filesTransferStart),
          ),
        ],
      );
    },
  );
}
