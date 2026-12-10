import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../core/session_log.dart';
import '../core/log_text.dart';
import '../core/log_replay.dart';
import '../core/platform_files.dart';
import '../core/sftp_browser.dart' show fileModifiedLabel, fileSizeLabel;
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'log_settings_dialog.dart';
import 'log_comment_dialog.dart';
import 'log_replay_view.dart';
import 'sensitive_authentication.dart';

class _LogFile {
  const _LogFile(this.file, this.stat, this.metadata, this.metadataFailed);
  final File file;
  final FileStat stat;
  final LogMetadata? metadata;
  final bool metadataFailed;
  DateTime get date => metadata?.startedAt ?? stat.modified;
  String get filename => file.uri.pathSegments.last;

  bool matches(String query) => [
    filename,
    metadata?.title,
    metadata?.host,
    metadata?.username,
    metadata?.address,
    metadata?.port?.toString(),
  ].whereType<String>().any((value) => value.toLowerCase().contains(query));
}

enum _LogsError {
  listFailed,
  readFailed,
  saveFailed,
  exportFailed,
  deleteFailed,
}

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
  final search = TextEditingController();
  int dateFilter = 0;
  int savedFilter = 0;
  String? content;
  String? rawContent;
  bool rawView = false;
  bool replayView = false;
  LogReplay? replay;
  _LogFile? opened;
  _LogsError? error;
  bool busy = false, loading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Directory get _directory => Directory(
    '${widget.repository.directory.path}/${widget.audit ? 'mcp-audit' : 'logs'}',
  );

  Future<void> load() async {
    final generation = ++_loadGeneration;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      widget.repository.checkAuthority(authority);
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
          widget.repository.checkAuthority(authority);
          LogMetadata? metadata;
          var metadataFailed = false;
          if (!widget.audit) {
            try {
              metadata = await SessionLog.readMetadata(
                entry,
                widget.repository.key,
              );
            } catch (_) {
              metadataFailed = true;
            }
          }
          list.add(
            _LogFile(entry, await entry.stat(), metadata, metadataFailed),
          );
        }
      }
      widget.repository.checkAuthority(authority);
      list.sort((a, b) => b.date.compareTo(a.date));
      if (mounted && generation == _loadGeneration) {
        setState(() => files = list);
      }
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          files = [];
          error = _LogsError.listFailed;
        });
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> open(_LogFile entry) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      widget.repository.checkAuthority(authority);
      final events = await SessionLog.read(
        entry.file,
        widget.repository.key,
        includeEvents: true,
      );
      final rows = events.where((row) => row['event'] != 'resize').toList();
      widget.repository.checkAuthority(authority);
      if (mounted) {
        setState(() {
          opened = entry;
          rawContent = rows.map((r) => '[${r['at']}] ${r['text']}').join();
          content = widget.audit
              ? rawContent
              : readableLogText(rows.map((r) => r['text'] as String));
          rawView = false;
          replayView = false;
          replay = widget.audit ? null : LogReplay.parse(events);
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = _LogsError.readFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _toggleSaved(_LogFile entry) async {
    final saved = widget.repository.savedLogs.contains(entry.file.path);
    setState(() => busy = true);
    try {
      widget.repository.checkAuthority(authority);
      await widget.repository.setLogSaved(entry.file.path, !saved, authority);
      widget.repository.checkAuthority(authority);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => error = _LogsError.saveFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _export() async {
    final entry = opened;
    if (entry == null || widget.audit || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      widget.repository.checkAuthority(authority);
      final rows = await SessionLog.read(entry.file, widget.repository.key);
      widget.repository.checkAuthority(authority);
      final text = rows.map((row) => row['text'] as String).join();
      final name = _exportName(entry);
      final saved = await PlatformFiles.saveFile(
        fileName: name,
        bytes: Uint8List.fromList(utf8.encode(text)),
        mimeType: 'text/plain',
      );
      widget.repository.checkAuthority(authority);
      if (saved == null || !mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.toolsLogsExported)));
    } catch (_) {
      if (mounted) setState(() => error = _LogsError.exportFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editComment() async {
    final entry = opened;
    if (entry == null || widget.audit || busy) return;
    await showDialog<bool>(
      context: context,
      builder: (_) => LogCommentDialog(
        repository: widget.repository,
        path: entry.file.path,
        authority: authority,
      ),
    );
    if (mounted) setState(() {});
  }

  String _exportName(_LogFile entry) {
    final source = entry.metadata?.host.isNotEmpty == true
        ? entry.metadata!.host
        : entry.metadata?.title ?? 'session';
    final safe = source
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')
        .replaceAll(RegExp(r'^[-.]+|[-.]+$'), '');
    return '${safe.isEmpty ? 'session' : safe}.txt';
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
      if (SessionLog.isActive(entry.file)) throw StateError('Log is active');
      await entry.file.delete();
      if (widget.repository.savedLogs.contains(entry.file.path) ||
          widget.repository.logComments.containsKey(entry.file.path)) {
        await widget.repository.update((draft) {
          draft.savedLogs.remove(entry.file.path);
          draft.logComments.remove(entry.file.path);
        }, authority: authority);
      }
      await load();
    } catch (_) {
      if (mounted) setState(() => error = _LogsError.deleteFailed);
    }
  }

  String _errorText(AppLocalizations l10n) => switch (error!) {
    _LogsError.listFailed => l10n.toolsLogsListFailed,
    _LogsError.readFailed => l10n.toolsLogsReadFailed,
    _LogsError.saveFailed => l10n.toolsLogsSaveFailed,
    _LogsError.exportFailed => l10n.toolsLogsExportFailed,
    _LogsError.deleteFailed => l10n.toolsLogsDeleteFailed,
  };

  String _title(_LogFile entry, AppLocalizations l10n) => widget.audit
      ? entry.filename
      : entry.metadata?.host.isNotEmpty == true
      ? entry.metadata!.host
      : entry.metadata?.title ?? l10n.toolsLogsLegacy;

  Widget _filters(BuildContext context) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, constraints) {
        final input = TextField(
          key: const Key('log-search'),
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: l10n.toolsLogsSearch,
            prefixIcon: const Icon(Icons.search, size: 20),
          ),
        );
        final date = DropdownButtonFormField<int>(
          key: const Key('log-date-filter'),
          initialValue: dateFilter,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.toolsLogsDateFilter),
          items: [
            for (final days in [0, 1, 7, 30])
              DropdownMenuItem(
                value: days,
                child: Text(switch (days) {
                  1 => l10n.toolsLogsToday,
                  7 => l10n.toolsLogsWeek,
                  30 => l10n.toolsLogsMonth,
                  _ => l10n.toolsLogsAllDates,
                }),
              ),
          ],
          onChanged: (value) => setState(() => dateFilter = value ?? 0),
        );
        final saved = DropdownButtonFormField<int>(
          key: const Key('log-saved-filter'),
          initialValue: savedFilter,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.toolsLogsSavedFilter),
          items: [
            DropdownMenuItem(value: 0, child: Text(l10n.toolsLogsAll)),
            DropdownMenuItem(value: 1, child: Text(l10n.toolsLogsSavedOnly)),
          ],
          onChanged: (value) => setState(() => savedFilter = value ?? 0),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: constraints.maxWidth < 600
              ? Column(
                  children: [
                    input,
                    const SizedBox(height: 12),
                    date,
                    const SizedBox(height: 12),
                    if (!widget.audit) saved,
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: input),
                    const SizedBox(width: 12),
                    SizedBox(width: 200, child: date),
                    if (!widget.audit) ...[
                      const SizedBox(width: 12),
                      SizedBox(width: 160, child: saved),
                    ],
                  ],
                ),
        );
      },
    );
  }

  Widget _row(BuildContext context, _LogFile entry, bool wide) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = SessionLog.isActive(entry.file);
    final date = fileModifiedLabel(entry.date.millisecondsSinceEpoch ~/ 1000);
    final metadata = entry.metadata;
    final endpoint = metadata == null || metadata.address.isEmpty
        ? entry.filename
        : '${metadata.address}${metadata.port == null ? '' : ':${metadata.port}'}';
    Widget line(String text, {bool primary = false}) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: primary
          ? theme.textTheme.bodyMedium
          : theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
    );
    final host = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        line(_title(entry, l10n), primary: true),
        const SizedBox(height: 4),
        line(endpoint),
        if (!widget.audit)
          if (widget.repository.logComments[entry.file.path]
              case final comment?) ...[
            const SizedBox(height: 4),
            line(comment),
          ],
      ],
    );
    final status = entry.metadataFailed
        ? l10n.toolsLogsMetadataFailed
        : active
        ? l10n.toolsLogsActive
        : l10n.toolsLogsStopped;
    final isSaved = widget.repository.savedLogs.contains(entry.file.path);
    final save = IconButton(
      key: ValueKey('log-save-${entry.file.path}'),
      icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_border, size: 20),
      tooltip: isSaved ? l10n.toolsLogsUnsave : l10n.toolsLogsSave,
      onPressed: busy || widget.audit ? null : () => _toggleSaved(entry),
    );
    final delete = IconButton(
      icon: const Icon(Icons.delete_outline, size: 20),
      tooltip: active
          ? l10n.toolsLogsActiveDeleteTooltip
          : l10n.toolsLogsDeleteTooltip,
      onPressed: busy || active ? null : () => _delete(entry),
    );
    return Material(
      color: colors.surfaceContainerLow,
      child: InkWell(
        key: ValueKey('log-row-${entry.file.path}'),
        onTap: busy ? null : () => open(entry),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: wide
              ? Row(
                  children: [
                    SizedBox(width: 170, child: line(date)),
                    SizedBox(
                      width: 140,
                      child: line(
                        metadata?.username.isNotEmpty == true
                            ? metadata!.username
                            : '—',
                      ),
                    ),
                    Expanded(child: host),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 110,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          line(status),
                          const SizedBox(height: 4),
                          line(fileSizeLabel(entry.stat.size)),
                        ],
                      ),
                    ),
                    if (!widget.audit) save,
                    delete,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          host,
                          const SizedBox(height: 8),
                          line(
                            [
                              date,
                              if (metadata?.username.isNotEmpty == true)
                                metadata!.username,
                            ].join(' · '),
                          ),
                          const SizedBox(height: 4),
                          line('$status · ${fileSizeLabel(entry.stat.size)}'),
                        ],
                      ),
                    ),
                    if (!widget.audit) save,
                    delete,
                  ],
                ),
        ),
      ),
    );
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
          Row(
            children: [
              Expanded(
                child: Text(
                  _title(opened!, l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => content = null),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: Text(l10n.toolsLogsBack),
              ),
              if (!widget.audit)
                IconButton(
                  key: const Key('log-comment-edit'),
                  tooltip: l10n.toolsLogsComment,
                  onPressed: busy ? null : _editComment,
                  icon: const Icon(Icons.comment_outlined, size: 20),
                ),
              if (!widget.audit)
                IconButton(
                  key: const Key('log-export'),
                  tooltip: l10n.toolsLogsExport,
                  onPressed: busy ? null : _export,
                  icon: const Icon(Icons.file_download_outlined, size: 20),
                ),
            ],
          ),
          if (!widget.audit) ...[
            if (widget.repository.logComments[opened!.file.path]
                case final comment?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  comment,
                  key: const Key('log-comment-preview'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('log-readable-view'),
                  label: Text(l10n.toolsLogsReadable),
                  selected: !rawView && !replayView,
                  onSelected: (_) => setState(() {
                    rawView = false;
                    replayView = false;
                  }),
                ),
                ChoiceChip(
                  key: const Key('log-raw-view'),
                  label: Text(l10n.toolsLogsRaw),
                  selected: rawView && !replayView,
                  onSelected: (_) => setState(() {
                    rawView = true;
                    replayView = false;
                  }),
                ),
                ChoiceChip(
                  key: const Key('log-replay-view'),
                  label: Text(l10n.toolsLogsReplay),
                  selected: replayView,
                  onSelected: (_) => setState(() => replayView = true),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                replayView
                    ? l10n.toolsLogsReplayNote
                    : rawView
                    ? l10n.toolsLogsRawNote
                    : l10n.toolsLogsReadableNote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
          if (error != null) Text(_errorText(l10n)),
          Expanded(
            child: replayView
                ? LogReplayView(
                    key: ValueKey(opened!.file.path),
                    replay: replay,
                    appearance: widget.repository.appearance.value,
                    checkAuthority: () =>
                        widget.repository.checkAuthority(authority),
                  )
                : SingleChildScrollView(
                    child: SelectableText(
                      rawView ? rawContent! : content!,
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
    final query = search.text.trim().toLowerCase();
    final now = DateTime.now();
    final cutoff = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: dateFilter - 1));
    final visible = files
        .where(
          (entry) =>
              (entry.matches(query) ||
                  (!widget.audit &&
                      (widget.repository.logComments[entry.file.path] ?? '')
                          .toLowerCase()
                          .contains(query))) &&
              (savedFilter == 0 ||
                  widget.repository.savedLogs.contains(entry.file.path)) &&
              (dateFilter == 0 || !entry.date.toLocal().isBefore(cutoff)),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final description = Text(
              widget.audit
                  ? l10n.toolsAuditDescription
                  : compact
                  ? widget.repository.logPolicy.enabled
                        ? l10n.toolsLogsCompactEnabled
                        : l10n.toolsLogsCompactDisabled
                  : l10n.toolsLogsDescription(
                      widget.repository.logPolicy.description,
                    ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            );
            final actions = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.audit)
                  TextButton.icon(
                    onPressed: busy ? null : _openSettings,
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: Text(l10n.toolsLogsSettings),
                  ),
                IconButton(
                  key: const Key('log-refresh'),
                  tooltip: l10n.toolsLogsRefresh,
                  onPressed: busy || loading ? null : load,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            );
            return compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [description, actions],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: description),
                      const SizedBox(width: SalpTokens.space2),
                      actions,
                    ],
                  );
          },
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: SalpTokens.space2),
            child: Text(
              _errorText(l10n),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
        _filters(context),
        if (busy || loading) const LinearProgressIndicator(),
        const SizedBox(height: SalpTokens.space2),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    files.isEmpty ? l10n.toolsLogsEmpty : l10n.toolsLogsNoMatch,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 700;
                    return Column(
                      children: [
                        if (wide)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: DefaultTextStyle(
                              style: theme.textTheme.labelSmall!.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 170,
                                    child: Text(l10n.toolsLogsDateFilter),
                                  ),
                                  SizedBox(
                                    width: 140,
                                    child: Text(l10n.toolsLogsUser),
                                  ),
                                  Expanded(child: Text(l10n.toolsLogsHost)),
                                  const SizedBox(width: 16),
                                  SizedBox(
                                    width: 110,
                                    child: Text(l10n.toolsLogsStatus),
                                  ),
                                  SizedBox(width: widget.audit ? 48 : 96),
                                ],
                              ),
                            ),
                          ),
                        Expanded(
                          child: ListView.builder(
                            key: const Key('log-list'),
                            itemCount: visible.length,
                            itemBuilder: (context, index) =>
                                _row(context, visible[index], wide),
                          ),
                        ),
                      ],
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
                style: theme.textTheme.titleMedium,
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
