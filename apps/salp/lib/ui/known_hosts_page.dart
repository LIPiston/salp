import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/known_hosts_import.dart';
import '../core/platform_files.dart';
import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'sensitive_authentication.dart';

class _KnownHostEntry {
  const _KnownHostEntry({
    required this.endpoint,
    required this.algorithm,
    required this.fingerprint,
    required this.hostLabel,
  });

  final String endpoint;
  final String algorithm;
  final String fingerprint;
  final String? hostLabel;

  bool matches(String needle) {
    if (needle.isEmpty) return true;
    return '$endpoint $algorithm $fingerprint ${hostLabel ?? ''}'
        .toLowerCase()
        .contains(needle);
  }
}

/// Local-only known-host trust records. Removal uses the repository's
/// authorized epoch transaction; it never edits the map directly and never
/// touches live authenticated transports or synchronized records.
class KnownHostsPage extends StatefulWidget {
  const KnownHostsPage({super.key, required this.repository});
  final Repository repository;

  @override
  State<KnownHostsPage> createState() => _KnownHostsPageState();
}

class _KnownHostsPageState extends State<KnownHostsPage> {
  String query = '';
  String? removing;
  String? failedEndpoint;
  bool importing = false;
  bool exporting = false;
  String? selectedEndpoint;

  @override
  void initState() {
    super.initState();
    widget.repository.revision.addListener(_refresh);
  }

  @override
  void didUpdateWidget(KnownHostsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      oldWidget.repository.revision.removeListener(_refresh);
      widget.repository.revision.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.repository.revision.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  List<_KnownHostEntry> _entries(AppLocalizations l10n) {
    final hostLabels = <String, String>{};
    for (final host in widget.repository.hosts) {
      hostLabels.putIfAbsent(host.endpoint, () => host.label);
    }
    final needle = query.trim().toLowerCase();
    final entries = <_KnownHostEntry>[];
    for (final entry in widget.repository.knownHosts.entries) {
      final separator = entry.value.indexOf(' ');
      final algorithm = separator < 0
          ? ''
          : entry.value.substring(0, separator);
      final fingerprint = separator < 0
          ? entry.value
          : entry.value.substring(separator + 1);
      final item = _KnownHostEntry(
        endpoint: entry.key,
        algorithm: algorithm.isEmpty
            ? l10n.toolsKnownUnknownAlgorithm
            : algorithm,
        fingerprint: fingerprint,
        hostLabel: hostLabels[entry.key],
      );
      if (item.matches(needle)) entries.add(item);
    }
    entries.sort((a, b) => a.endpoint.compareTo(b.endpoint));
    return entries;
  }

  Future<void> _copy(_KnownHostEntry entry) async {
    await Clipboard.setData(ClipboardData(text: entry.fingerprint));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.toolsKnownCopied)));
    }
  }

  Future<void> _remove(_KnownHostEntry entry) async {
    if (removing != null || exporting) return;
    final l10n = context.l10n;
    final accepted = await confirmDialog(
      context,
      l10n.toolsKnownRemoveTitle,
      l10n.toolsKnownRemoveBody(entry.endpoint, entry.algorithm),
    );
    if (!accepted || !mounted) return;
    final authority = widget.repository.epoch;
    final check = await authorizeSensitiveDialog(
      context,
      widget.repository,
      SensitiveAction.credentialEdit,
    );
    if (check == null || !mounted) return;
    setState(() {
      removing = entry.endpoint;
      failedEndpoint = null;
    });
    try {
      await widget.repository.removeKnownHost(
        entry.endpoint,
        expectedEpoch: authority,
        authorize: check,
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.toolsKnownRemoved)));
      }
    } catch (_) {
      if (mounted) {
        setState(() => failedEndpoint = entry.endpoint);
      }
    } finally {
      if (mounted) setState(() => removing = null);
    }
  }

  Future<void> _import() async {
    if (importing || exporting) return;
    final check = await authorizeSensitiveDialog(
      context,
      widget.repository,
      SensitiveAction.credentialEdit,
    );
    if (check == null || !mounted) return;
    void guard() {
      if (!mounted) throw StateError('closed');
      check();
    }

    setState(() {
      importing = true;
      failedEndpoint = null;
    });
    try {
      guard();
      final files = await PlatformFiles.pickFiles();
      guard();
      if (files.isEmpty) return;
      final preview = await KnownHostsImport.read(
        files.first.readAsByteStream(),
        authorize: guard,
      );
      if (!mounted) return;
      setState(() => importing = false);
      await showDialog<void>(
        context: context,
        builder: (_) => _KnownHostsImportDialog(
          repository: widget.repository,
          preview: preview,
          authorize: guard,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.knownImportFailed)));
      }
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Future<void> _export(List<String> endpoints, {String? endpoint}) async {
    if (exporting || importing || removing != null) return;
    final repository = widget.repository;
    setState(() => exporting = true);
    try {
      final check = await authorizeSensitiveDialog(
        context,
        repository,
        SensitiveAction.credentialEdit,
      );
      if (check == null || !mounted) return;
      void guard() {
        if (!mounted || !identical(repository, widget.repository)) {
          throw StateError('closed');
        }
        check();
      }

      final preview = repository.exportKnownHosts(endpoints, authorize: guard);
      final baseline = {
        for (final key in endpoints) key: repository.knownHosts[key],
      };
      final l10n = context.l10n;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('known-export-dialog'),
          title: Text(l10n.knownExport),
          scrollable: true,
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  endpoint ??
                      (query.trim().isEmpty
                          ? l10n.knownExportAll
                          : l10n.knownExportQuery(query.trim())),
                ),
                const SizedBox(height: 16),
                Text(l10n.knownExportSummary(preview.count, preview.skipped)),
                const SizedBox(height: 16),
                Text(l10n.knownExportNote),
                if (preview.skipped > 0) ...[
                  const SizedBox(height: 16),
                  Text(l10n.knownExportMissing),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.auxCommonCancel),
            ),
            FilledButton(
              key: const Key('known-export-save'),
              onPressed: preview.count == 0
                  ? null
                  : () => Navigator.pop(context, true),
              child: Text(l10n.knownExportSave),
            ),
          ],
        ),
      );
      if (accepted != true) return;
      guard();
      final current = repository.exportKnownHosts(endpoints, authorize: guard);
      if (current.text != preview.text ||
          current.skipped != preview.skipped ||
          baseline.entries.any(
            (entry) => repository.knownHosts[entry.key] != entry.value,
          )) {
        throw StateError('trust changed');
      }
      final saved = await PlatformFiles.saveFile(
        fileName: 'known_hosts',
        bytes: Uint8List.fromList(utf8.encode(current.text)),
        mimeType: 'text/plain',
      );
      guard();
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.knownExportDone(current.count))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.knownExportFailed)));
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries = _entries(l10n);

    final selected = _entries(l10n)
        .where((e) => e.endpoint == selectedEndpoint)
        .firstOrNull;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(SalpTokens.space3),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('known-hosts-import'),
                  onPressed: importing || exporting ? null : _import,
                  icon: importing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.file_open_outlined, size: 18),
                  label: Text(l10n.knownImport),
                ),
                OutlinedButton.icon(
                  key: const Key('known-hosts-export'),
                  onPressed:
                      exporting ||
                          importing ||
                          removing != null ||
                          entries.isEmpty
                      ? null
                      : () => _export(
                          entries.map((entry) => entry.endpoint).toList(),
                        ),
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: Text(
                    query.trim().isEmpty
                        ? l10n.knownExport
                        : l10n.knownExportFiltered,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(SalpTokens.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.toolsKnownTitle,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: SalpTokens.space1),
                        Text(
                          l10n.toolsKnownSubtitle,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SalpTokens.space3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SalpTokens.space3,
                      vertical: SalpTokens.space1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(
                        SalpTokens.radiusBadge,
                      ),
                    ),
                    child: Text(
                      l10n.toolsKnownCount(entries.length),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SalpTokens.space4),
              TextField(
                key: const Key('known-hosts-search'),
                onChanged: (value) => setState(() => query = value),
                decoration: InputDecoration(
                  labelText: l10n.toolsKnownSearch,
                  prefixIcon: const Icon(Icons.search, size: 20),
                ),
              ),
              if (failedEndpoint != null) ...[
                const SizedBox(height: SalpTokens.space3),
                Container(
                  key: const Key('known-hosts-error'),
                  padding: const EdgeInsets.all(SalpTokens.space3),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(
                      SalpTokens.radiusControl,
                    ),
                  ),
                  child: Text(
                    l10n.toolsKnownRemoveFailed(failedEndpoint!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? _KnownHostsEmpty(
                  filtered: query.trim().isNotEmpty,
                  query: query.trim(),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = ((constraints.maxWidth - 32 + 12) / 320)
                        .floor()
                        .clamp(1, 12);
                    final width =
                        (constraints.maxWidth - 32 - (columns - 1) * 12) /
                        columns;
                    return ListView(
                      key: const Key('known-hosts-list'),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final entry in entries)
                              SizedBox(
                                width: width,
                                child: _KnownHostTile(
                                  entry: entry,
                                  selected: selectedEndpoint == entry.endpoint,
                                  onTap: () => setState(
                                    () => selectedEndpoint = entry.endpoint,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
    final details = selected == null ? null : _details(selected);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 740) {
          return Stack(
            children: [
              Offstage(offstage: details != null, child: body),
              if (details != null) Positioned.fill(child: details),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: body),
            if (details != null) ...[
              const VerticalDivider(width: 1),
              SizedBox(width: 340, child: details),
            ],
          ],
        );
      },
    );
  }

  Widget _details(_KnownHostEntry entry) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return Material(
      key: const Key('known-host-details'),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(l10n.knownDetails, style: text.titleMedium),
                ),
                IconButton(
                  key: const Key('known-host-details-close'),
                  tooltip: l10n.auxCommonClose,
                  onPressed: () => setState(() => selectedEndpoint = null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final field in [
                  (l10n.knownDetailsEndpoint, entry.endpoint),
                  if (entry.hostLabel != null)
                    (l10n.keyLibraryReferences, entry.hostLabel!),
                  (l10n.knownDetailsAlgorithm, entry.algorithm),
                  (l10n.knownDetailsFingerprint, entry.fingerprint),
                ]) ...[
                  Text(field.$1, style: text.labelMedium),
                  const SizedBox(height: 8),
                  SelectableText(
                    field.$2,
                    style: text.bodyMedium?.copyWith(
                      fontFamily: SalpTokens.monoFontFamily,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
                Text(l10n.toolsKnownNote, style: text.bodySmall),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _copy(entry),
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: Text(l10n.toolsKnownCopyTooltip),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('known-host-export'),
                  onPressed: exporting || importing || removing != null
                      ? null
                      : () =>
                            _export([entry.endpoint], endpoint: entry.endpoint),
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: Text(l10n.knownExport),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: removing == null && !exporting
                      ? () => _remove(entry)
                      : null,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(l10n.toolsKnownRemoveTooltip),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KnownHostsImportDialog extends StatefulWidget {
  const _KnownHostsImportDialog({
    required this.repository,
    required this.preview,
    required this.authorize,
  });
  final Repository repository;
  final KnownHostsImport preview;
  final void Function() authorize;

  @override
  State<_KnownHostsImportDialog> createState() =>
      _KnownHostsImportDialogState();
}

class _KnownHostsImportDialogState extends State<_KnownHostsImportDialog> {
  late final Map<String, String?> baseline;
  late final Map<String, KnownHostPin> selected;
  late final int authority = widget.repository.epoch;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    baseline = {
      for (final entry in widget.preview.entries)
        entry.endpoint: widget.repository.knownHosts[entry.endpoint],
    };
    selected = {};
    final counts = <String, int>{};
    for (final entry in widget.preview.entries) {
      counts.update(entry.endpoint, (count) => count + 1, ifAbsent: () => 1);
    }
    for (final entry in widget.preview.entries) {
      final current = widget.repository.knownHosts[entry.endpoint];
      if (((current == null && counts[entry.endpoint] == 1) ||
              current == entry.pin) &&
          !selected.containsKey(entry.endpoint)) {
        selected[entry.endpoint] = entry;
      }
    }
  }

  Set<String> get _conflicts => {
    for (final entry in selected.values)
      if (baseline[entry.endpoint] != null &&
          baseline[entry.endpoint] != entry.pin)
        entry.endpoint,
  };

  void _check() {
    if (!mounted) throw StateError('closed');
    widget.repository.checkAuthority(authority);
    widget.authorize();
  }

  Future<void> _apply() async {
    if (busy || selected.isEmpty) return;
    final entries = selected.values.toList();
    final replacements = selected.keys.toSet().intersection(_conflicts);
    if (replacements.isNotEmpty) {
      final accepted = await confirmDialog(
        context,
        context.l10n.knownImportReplaceTitle,
        context.l10n.knownImportReplaceBody,
      );
      if (!accepted || !mounted) return;
    }
    setState(() => busy = true);
    try {
      _check();
      await widget.repository.importKnownHosts(
        entries,
        expected: baseline,
        replace: replacements,
        expectedEpoch: authority,
        authorize: _check,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.knownImportDone)));
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.knownImportChanged)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      key: const Key('known-import-dialog'),
      title: Text(l10n.knownImportPreview),
      content: SizedBox(
        width: 620,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.knownImportSummary(
                widget.preview.entries.length,
                widget.preview.skipped,
              ),
              style: text.labelLarge,
            ),
            const SizedBox(height: SalpTokens.space2),
            Text(l10n.knownImportNote, style: text.bodySmall),
            const SizedBox(height: SalpTokens.space3),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final entry in widget.preview.entries)
                    CheckboxListTile(
                      key: ValueKey(
                        'known-import-${entry.endpoint}-${entry.fingerprint}',
                      ),
                      value: selected[entry.endpoint]?.pin == entry.pin,
                      onChanged: busy
                          ? null
                          : (value) => setState(() {
                              if (value == true) {
                                selected[entry.endpoint] = entry;
                              } else if (selected[entry.endpoint]?.pin ==
                                  entry.pin) {
                                selected.remove(entry.endpoint);
                              }
                            }),
                      title: Text(entry.endpoint),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${entry.algorithm} · ${_status(entry)}',
                            style: text.bodySmall?.copyWith(
                              color:
                                  baseline[entry.endpoint] != null &&
                                      baseline[entry.endpoint] != entry.pin
                                  ? colors.error
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            '${l10n.knownImportIncoming}: ${entry.fingerprint}',
                            style: text.bodySmall?.copyWith(
                              fontFamily: SalpTokens.monoFontFamily,
                            ),
                          ),
                          if (baseline[entry.endpoint] != null &&
                              baseline[entry.endpoint] != entry.pin) ...[
                            const SizedBox(height: 4),
                            SelectableText(
                              '${l10n.knownImportCurrent}: ${baseline[entry.endpoint]}',
                              style: text.bodySmall?.copyWith(
                                fontFamily: SalpTokens.monoFontFamily,
                              ),
                            ),
                          ],
                        ],
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  if (widget.preview.issues.isNotEmpty)
                    ExpansionTile(
                      title: Text(l10n.knownImportSkipped),
                      children: [
                        for (final issue in widget.preview.issues)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                l10n.knownImportLine(
                                  issue.line,
                                  switch (issue.reason) {
                                    KnownHostsSkip.comment =>
                                      l10n.knownImportComment,
                                    KnownHostsSkip.pattern =>
                                      l10n.knownImportPattern,
                                    KnownHostsSkip.marker =>
                                      l10n.knownImportMarker,
                                    KnownHostsSkip.invalid =>
                                      l10n.knownImportInvalid,
                                    KnownHostsSkip.duplicate =>
                                      l10n.knownImportDuplicate,
                                  },
                                ),
                                style: text.bodySmall,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(context.l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: busy || selected.isEmpty ? null : _apply,
          child: Text(l10n.knownImportApply),
        ),
      ],
    );
  }

  String _status(KnownHostPin entry) {
    final current = baseline[entry.endpoint];
    if (current == null) return context.l10n.knownImportNew;
    if (current == entry.pin) return context.l10n.knownImportSame;
    return context.l10n.knownImportConflict;
  }
}

class _KnownHostTile extends StatelessWidget {
  const _KnownHostTile({
    required this.entry,
    required this.onTap,
    required this.selected,
  });

  final _KnownHostEntry entry;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        side: BorderSide(color: selected ? colors.primary : Colors.transparent),
      ),
      clipBehavior: Clip.antiAlias,
      color: colors.surfaceContainerLow,
      child: InkWell(
        key: Key('known-host-card-${entry.endpoint}'),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
            border: Border.all(color: colors.outlineVariant),
          ),
          padding: const EdgeInsets.all(SalpTokens.space3),
          child: Row(
            children: [
              Container(
                width: SalpTokens.controlDesktop,
                height: SalpTokens.controlDesktop,
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
                ),
                child: Icon(
                  Icons.dns_outlined,
                  size: 20,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: SalpTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.hostLabel ?? entry.endpoint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    if (entry.hostLabel != null)
                      Text(
                        entry.endpoint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          fontFamily: SalpTokens.monoFontFamily,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: SalpTokens.space1),
                    Text(
                      entry.algorithm,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KnownHostsEmpty extends StatelessWidget {
  const _KnownHostsEmpty({required this.filtered, required this.query});
  final bool filtered;
  final String query;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SalpTokens.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              filtered ? Icons.search_off : Icons.shield_outlined,
              size: 28,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: SalpTokens.space3),
            Text(
              filtered
                  ? l10n.toolsKnownNoMatchTitle
                  : l10n.toolsKnownEmptyTitle,
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(color: colors.onSurface),
            ),
            const SizedBox(height: SalpTokens.space2),
            Text(
              filtered
                  ? l10n.toolsKnownNoMatchBody(query)
                  : l10n.toolsKnownEmptyBody,
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
