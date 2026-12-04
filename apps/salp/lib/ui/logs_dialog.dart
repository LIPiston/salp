import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../core/session_log.dart';
import '../core/sftp_browser.dart' show fileModifiedLabel, fileSizeLabel;
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'log_settings_dialog.dart';
import 'sensitive_authentication.dart';

class _LogFile {
  const _LogFile(this.file, this.stat);
  final File file;
  final FileStat stat;
}

enum _LogsError { listFailed, readFailed, deleteFailed }

enum _LogsAuthError { required, expired }

/// Shared encrypted-log file/view model. The dialog and the global resource
/// page render the same widget so there is only one file-management path.
class _LogsView extends StatefulWidget {
  const _LogsView({required this.repository, required this.audit});
  final Repository repository;
  final bool audit;

  @override
  State<_LogsView> createState() => _LogsViewState();
}

class _LogsViewState extends State<_LogsView> {
  late final authority = widget.repository.epoch;
  List<_LogFile> files = [];
  String? content;
  _LogsError? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Directory get _directory => Directory(
    '${widget.repository.directory.path}/${widget.audit ? 'mcp-audit' : 'logs'}',
  );

  Future<void> load() async {
    try {
      final dir = _directory;
      if (widget.audit) {
        await SessionLog.prune(dir);
      } else {
        await SessionLog.pruneTree(dir, policy: widget.repository.logPolicy);
      }
      final list = <_LogFile>[];
      if (await dir.exists()) {
        // Session logs live under logs/<hostId>/, while older builds wrote
        // flat files directly in logs/. Recursive listing keeps both visible.
        await for (final entry in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entry is! File || !entry.path.endsWith('.salp-log')) continue;
          list.add(_LogFile(entry, await entry.stat()));
        }
      }
      list.sort((a, b) => b.stat.modified.compareTo(a.stat.modified));
      if (mounted) setState(() => files = list);
    } catch (_) {
      if (mounted) setState(() => error = _LogsError.listFailed);
    }
  }

  Future<void> open(_LogFile entry) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      widget.repository.checkAuthority(authority);
      final rows = await SessionLog.read(entry.file, widget.repository.key);
      widget.repository.checkAuthority(authority);
      if (mounted) {
        setState(
          () => content = rows.map((r) => '[${r['at']}] ${r['text']}').join(),
        );
      }
    } catch (_) {
      if (mounted) setState(() => error = _LogsError.readFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _openSettings() async {
    await showDialog<bool>(
      context: context,
      builder: (_) => LogSettingsDialog(repository: widget.repository),
    );
    if (mounted) {
      await load();
      if (mounted) setState(() {});
    }
  }

  Future<void> _delete(_LogFile entry) async {
    final l10n = context.l10n;
    if (!await confirmDialog(
      context,
      l10n.toolsLogsDeleteTitle,
      l10n.toolsLogsDeleteBody,
    )) {
      return;
    }
    try {
      widget.repository.checkAuthority(authority);
      await entry.file.delete();
      await load();
    } catch (_) {
      if (mounted) setState(() => error = _LogsError.deleteFailed);
    }
  }

  String _errorText(AppLocalizations l10n) => switch (error!) {
    _LogsError.listFailed => l10n.toolsLogsListFailed,
    _LogsError.readFailed => l10n.toolsLogsReadFailed,
    _LogsError.deleteFailed => l10n.toolsLogsDeleteFailed,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (content != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => content = null),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: Text(l10n.toolsLogsBack),
            ),
          ),
          if (error != null) Text(_errorText(l10n)),
          Expanded(
            child: SingleChildScrollView(
              child: SelectableText(
                content!,
                style: const TextStyle(
                  fontFamily: SalpTokens.monoFontFamily,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                widget.audit
                    ? l10n.toolsAuditDescription
                    : l10n.toolsLogsDescription(
                        widget.repository.logPolicy.description,
                      ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            if (!widget.audit) ...[
              const SizedBox(width: SalpTokens.space2),
              TextButton.icon(
                onPressed: busy ? null : _openSettings,
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: Text(l10n.toolsLogsSettings),
              ),
            ],
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: SalpTokens.space2),
            child: Text(
              _errorText(l10n),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: SalpTokens.space2),
        Expanded(
          child: files.isEmpty
              ? Center(
                  child: Text(
                    l10n.toolsLogsEmpty,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  key: const Key('log-list'),
                  itemCount: files.length,
                  itemBuilder: (context, index) {
                    final entry = files[index];
                    final active = SessionLog.isActive(entry.file);
                    return ListTile(
                      leading: Icon(
                        Icons.description_outlined,
                        color: colors.primary,
                      ),
                      title: Text(
                        entry.file.uri.pathSegments.last,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        l10n.toolsLogsRowMeta(
                          active ? l10n.toolsLogsActive : l10n.toolsLogsStopped,
                          fileSizeLabel(entry.stat.size),
                          fileModifiedLabel(
                            entry.stat.modified.millisecondsSinceEpoch ~/ 1000,
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: busy ? null : () => open(entry),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: active
                            ? l10n.toolsLogsActiveDeleteTooltip
                            : l10n.toolsLogsDeleteTooltip,
                        onPressed: busy || active ? null : () => _delete(entry),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: SalpTokens.space2),
        Text(
          widget.audit ? l10n.toolsAuditFilesNote : l10n.toolsLogsFilesNote,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Dialog form used by session menus and the MCP audit entry. Callers perform
/// the logView authorization before opening; the global [LogsPanel] gates
/// itself with the same action.
class LogsDialog extends StatelessWidget {
  const LogsDialog({super.key, required this.repository, this.audit = false});
  final Repository repository;
  final bool audit;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      audit ? context.l10n.toolsAuditTitle : context.l10n.toolsLogsTitle,
    ),
    content: SizedBox(
      width: 820,
      height: MediaQuery.sizeOf(context).height * .65,
      child: _LogsView(repository: repository, audit: audit),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.toolsClose),
      ),
    ],
  );
}

/// Embedded global log resource. It performs the existing [SensitiveAction.logView]
/// authorization itself before the file list or any content is shown.
class LogsPanel extends StatefulWidget {
  const LogsPanel({super.key, required this.repository, this.audit = false});
  final Repository repository;
  final bool audit;

  @override
  State<LogsPanel> createState() => _LogsPanelState();
}

class _LogsPanelState extends State<LogsPanel> {
  bool checking = true, authorized = false;
  _LogsAuthError? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _authorize();
    });
  }

  Future<void> _authorize() async {
    setState(() {
      checking = true;
      error = null;
    });
    final check = await authorizeSensitiveDialog(
      context,
      widget.repository,
      SensitiveAction.logView,
    );
    if (!mounted) return;
    if (check == null) {
      setState(() {
        checking = false;
        authorized = false;
        error = _LogsAuthError.required;
      });
      return;
    }
    try {
      check();
      setState(() {
        checking = false;
        authorized = true;
      });
    } catch (_) {
      setState(() {
        checking = false;
        authorized = false;
        error = _LogsAuthError.expired;
      });
    }
  }

  String _authErrorText(AppLocalizations l10n) => switch (error!) {
    _LogsAuthError.required => l10n.toolsLogsAuthRequired,
    _LogsAuthError.expired => l10n.toolsLogsAuthExpired,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 640;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? SalpTokens.space4 : SalpTokens.space6,
            SalpTokens.space5,
            compact ? SalpTokens.space4 : SalpTokens.space6,
            SalpTokens.space6,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.audit ? l10n.toolsAuditTitle : l10n.toolsLogsTitle,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: SalpTokens.space1),
              Text(
                l10n.toolsLogsPanelSubtitle,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: SalpTokens.space4),
              Expanded(
                child: checking
                    ? const Center(child: CircularProgressIndicator())
                    : authorized
                    ? _LogsView(
                        repository: widget.repository,
                        audit: widget.audit,
                      )
                    : Center(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_outline,
                                size: 32,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(height: SalpTokens.space3),
                              Text(
                                l10n.toolsLogsReauthTitle,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: SalpTokens.space2),
                              Text(
                                error == null
                                    ? l10n.toolsLogsReauthBody
                                    : _authErrorText(l10n),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: SalpTokens.space4),
                              FilledButton.tonalIcon(
                                onPressed: _authorize,
                                icon: const Icon(Icons.lock_open, size: 18),
                                label: Text(l10n.toolsLogsVerifyAndView),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
