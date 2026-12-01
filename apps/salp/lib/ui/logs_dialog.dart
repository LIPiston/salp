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
      await SessionLog.prune(
        dir,
        policy: widget.audit ? null : widget.repository.logPolicy,
      );
      final list = <_LogFile>[];
      if (await dir.exists()) {
        await for (final entry in dir.list()) {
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
      if (content != null)
        TextButton(
          onPressed: () => setState(() => content = null),
          child: const Text('返回列表'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.toolsClose),
      ),
    ],
  );
}
