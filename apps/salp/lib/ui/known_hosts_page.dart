import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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
    if (removing != null) return;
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries = _entries(l10n);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 640;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? SalpTokens.space4 : SalpTokens.space6,
                SalpTokens.space5,
                compact ? SalpTokens.space4 : SalpTokens.space6,
                SalpTokens.space3,
              ),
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
                              style: theme.textTheme.headlineSmall,
                            ),
                            const SizedBox(height: SalpTokens.space1),
                            Text(
                              l10n.toolsKnownSubtitle,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(height: SalpTokens.space1),
                            Text(
                              l10n.toolsKnownDescription,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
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
                            SalpTokens.radiusFull,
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
                  Container(
                    padding: const EdgeInsets.all(SalpTokens.space4),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(
                        SalpTokens.radiusGroup,
                      ),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 20,
                          color: colors.primary,
                        ),
                        const SizedBox(width: SalpTokens.space3),
                        Expanded(
                          child: Text(
                            l10n.toolsKnownNote,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: SalpTokens.space3),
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
                  : ListView(
                      key: const Key('known-hosts-list'),
                      padding: EdgeInsets.fromLTRB(
                        compact ? SalpTokens.space4 : SalpTokens.space6,
                        0,
                        compact ? SalpTokens.space4 : SalpTokens.space6,
                        SalpTokens.space6,
                      ),
                      children: [
                        for (final entry in entries)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: SalpTokens.space2,
                            ),
                            child: _KnownHostTile(
                              entry: entry,
                              compact: compact,
                              busy: removing != null,
                              removing: removing == entry.endpoint,
                              onCopy: () => _copy(entry),
                              onRemove: () => _remove(entry),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _KnownHostTile extends StatelessWidget {
  const _KnownHostTile({
    required this.entry,
    required this.compact,
    required this.busy,
    required this.removing,
    required this.onCopy,
    required this.onRemove,
  });

  final _KnownHostEntry entry;
  final bool compact;
  final bool busy;
  final bool removing;
  final VoidCallback onCopy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l10n = context.l10n;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        border: Border.all(color: colors.outlineVariant),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? SalpTokens.space3 : SalpTokens.space4,
        vertical: SalpTokens.space2,
      ),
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
                const SizedBox(height: 2),
                Text(
                  entry.algorithm,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  entry.fingerprint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    fontFamily: SalpTokens.monoFontFamily,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: SalpTokens.space2),
          Tooltip(
            message: l10n.toolsKnownCopyTooltip,
            child: IconButton(
              onPressed: busy ? null : onCopy,
              icon: const Icon(Icons.copy_outlined, size: 18),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(SalpTokens.controlTouch),
              ),
            ),
          ),
          Tooltip(
            message: removing
                ? l10n.toolsKnownRemovingTooltip
                : l10n.toolsKnownRemoveTooltip,
            child: IconButton(
              onPressed: busy ? null : onRemove,
              icon: removing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline, size: 18),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(SalpTokens.controlTouch),
                foregroundColor: colors.error,
              ),
            ),
          ),
        ],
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
