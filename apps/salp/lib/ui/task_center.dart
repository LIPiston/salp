import 'package:material_ui/material_ui.dart';

import '../core/sftp_browser.dart' show fileSizeLabel;
import '../core/sftp_session.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart' show confirmDialog;

/// Opens the live queues owned by the supplied workbench sessions.
Future<void> showTaskCenter(
  BuildContext context,
  List<SftpSession> sessions,
  ValueChanged<SftpSession> select,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) =>
        _TaskCenter(sessions: sessions.toSet().toList(), select: select),
  );
}

class _TaskCenter extends StatefulWidget {
  const _TaskCenter({required this.sessions, required this.select});

  final List<SftpSession> sessions;
  final ValueChanged<SftpSession> select;

  @override
  State<_TaskCenter> createState() => _TaskCenterState();
}

class _TaskCenterState extends State<_TaskCenter> {
  late final Listenable updates = Listenable.merge(widget.sessions);
  String query = '';
  TransferState? filter;

  bool _open(SftpSession session) => !session.closed && !session.locked;
  bool _active(TransferJob job) =>
      job.state == TransferState.running || job.state == TransferState.queued;

  String _state(TransferJob job) {
    if (_active(job) && job.cancelled) return context.l10n.taskCenterCancelling;
    return _stateLabel(job.state);
  }

  String _stateLabel(TransferState state) => switch (state) {
    TransferState.queued => context.l10n.filesStateQueued,
    TransferState.running => context.l10n.filesStateRunning,
    TransferState.complete => context.l10n.filesStateComplete,
    TransferState.cancelled => context.l10n.filesStateCancelled,
    TransferState.failed => context.l10n.filesStateFailed,
  };

  Future<void> _cancel(SftpSession session, TransferJob job) async {
    final confirmed = await confirmDialog(
      context,
      context.l10n.taskCenterCancelTitle,
      context.l10n.taskCenterCancelBody(job.name, session.host.label),
    );
    if (!mounted || !confirmed) return;
    // The transfer may have finished, or its session closed, in the dialog.
    if (_open(session) &&
        session.jobs.contains(job) &&
        _active(job) &&
        !job.cancelled) {
      session.cancel(job);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: updates,
    builder: (context, _) {
      final l10n = context.l10n;
      final theme = Theme.of(context);
      final jobs = [
        for (final session in widget.sessions.where(_open))
          for (final job in session.jobs) (session, job),
      ];
      final visible = jobs.where((entry) {
        final (session, job) = entry;
        return (filter == null || job.state == filter) &&
            '${job.name}\n${session.host.label}\n${session.host.endpoint}'
                .toLowerCase()
                .contains(query);
      }).toList();
      final active = jobs.map((entry) => entry.$2).where(_active).toList();
      final known =
          active.isNotEmpty &&
          active.every((job) => job.total != null && job.total! > 0);
      final total = active.fold<int>(0, (sum, job) => sum + (job.total ?? 0));
      final bytes = active.fold<int>(0, (sum, job) => sum + job.bytes);
      final progress = known
          ? (bytes / total).clamp(0.0, 1.0).toDouble()
          : null;
      return Dialog(
        elevation: 0,
        insetPadding: const EdgeInsets.all(SalpTokens.space3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        child: SizedBox(
          width: 960,
          height: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: SalpTokens.space4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.taskCenterTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.filesClose,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: CustomScrollView(
                  key: const Key('task-center-scroll'),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(SalpTokens.space3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              TransferState.values
                                  .map(
                                    (state) =>
                                        '${_stateLabel(state)} ${jobs.where((entry) => entry.$2.state == state).length}',
                                  )
                                  .join(' · '),
                              key: const Key('task-center-summary'),
                              style: theme.textTheme.bodySmall,
                            ),
                            if (active.isNotEmpty) ...[
                              const SizedBox(height: SalpTokens.space2),
                              Text(
                                l10n.filesTransferProgress(
                                  l10n.taskCenterActiveProgress,
                                  fileSizeLabel(bytes),
                                  known
                                      ? fileSizeLabel(total)
                                      : l10n.filesUnknown,
                                ),
                              ),
                              LinearProgressIndicator(
                                key: const Key('task-center-progress'),
                                value: progress,
                                semanticsLabel: l10n.taskCenterActiveProgress,
                              ),
                            ],
                            const SizedBox(height: SalpTokens.space3),
                            TextField(
                              key: const Key('task-center-search'),
                              decoration: InputDecoration(
                                labelText: l10n.taskCenterSearch,
                                prefixIcon: const Icon(Icons.search),
                              ),
                              onChanged: (value) => setState(
                                () => query = value.trim().toLowerCase(),
                              ),
                            ),
                            const SizedBox(height: SalpTokens.space2),
                            Wrap(
                              spacing: SalpTokens.space2,
                              children: [
                                ChoiceChip(
                                  label: Text(l10n.taskCenterAll),
                                  selected: filter == null,
                                  onSelected: (_) =>
                                      setState(() => filter = null),
                                ),
                                for (final state in TransferState.values)
                                  ChoiceChip(
                                    label: Text(_stateLabel(state)),
                                    selected: filter == state,
                                    onSelected: (_) =>
                                        setState(() => filter = state),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (visible.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(SalpTokens.space4),
                          child: Text(
                            jobs.isEmpty
                                ? l10n.taskCenterEmpty
                                : l10n.taskCenterNoMatches,
                          ),
                        ),
                      )
                    else
                      SliverList.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, index) =>
                            _row(visible[index].$1, visible[index].$2),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _row(SftpSession session, TransferJob job) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final known = job.total != null && job.total! > 0;
    return Container(
      key: ObjectKey(job),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      padding: const EdgeInsets.all(SalpTokens.space3),
      child: Row(
        children: [
          Tooltip(
            message: job.upload ? l10n.filesUpload : l10n.filesDownload,
            child: Icon(job.upload ? Icons.upload : Icons.download, size: 20),
          ),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Tooltip(
                  message: job.name,
                  child: Text(
                    job.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Tooltip(
                  message: '${session.host.label} · ${session.host.endpoint}',
                  child: Text(
                    '${session.host.label} · ${session.host.endpoint}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(
                  l10n.filesTransferProgress(
                    _state(job),
                    fileSizeLabel(job.bytes),
                    job.total == null
                        ? l10n.filesUnknown
                        : fileSizeLabel(job.total),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: job.state == TransferState.failed
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (job.state == TransferState.running)
                  LinearProgressIndicator(
                    value: known
                        ? (job.bytes / job.total!).clamp(0.0, 1.0).toDouble()
                        : null,
                  ),
                if (job.state == TransferState.failed)
                  Text(
                    job.errorText ?? l10n.filesTransferGeneric,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.taskCenterJump,
            onPressed: () {
              if (!_open(session)) return;
              Navigator.pop(context);
              widget.select(session);
            },
            icon: const Icon(Icons.open_in_new),
          ),
          if (_active(job))
            IconButton(
              tooltip: l10n.filesCancelAction,
              onPressed: job.cancelled ? null : () => _cancel(session, job),
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}
