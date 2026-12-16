import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'key_library.dart';

/// Independent keys with a metadata-only compatibility view for host credentials.
class KeyInventory extends StatelessWidget {
  const KeyInventory({
    super.key,
    required this.repository,
    required this.onEdit,
    this.query = '',
  });

  final Repository repository;
  final Future<void> Function(Host host) onEdit;

  /// Optional toolbar filter supplied by the library shell. Empty shows all.
  final String query;

  String _method(Credential credential, AppLocalizations l10n) {
    if (credential.useAgent) return l10n.toolsAuthSshAgent;
    if (credential.passphrase.isNotEmpty) {
      return l10n.toolsAuthPrivateKeyPassphrase;
    }
    return l10n.toolsAuthPrivateKey;
  }

  @override
  Widget build(BuildContext context) => KeyLibrary(repository: repository,
    onEditHost: onEdit, query: query, legacy: Builder(builder: _legacy));

  Widget _legacy(BuildContext context) {
    final l10n = context.l10n;
    final needle = query.trim().toLowerCase();
    final entries = repository.hosts.where((host) {
      final credential = repository.credentials[host.id];
      if (credential == null ||
          (credential.privateKey.isEmpty && !credential.useAgent)) {
        return false;
      }
      if (needle.isEmpty) return true;
      return '${host.label} ${host.address} ${host.username} ${host.group}'
          .toLowerCase()
          .contains(needle);
    }).toList()..sort((a, b) => a.label.compareTo(b.label));
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 640;
        final grouped = <String, List<Host>>{};
        for (final host in entries) {
          final group = host.group.trim().isEmpty
              ? l10n.toolsUngrouped
              : host.group;
          grouped.putIfAbsent(group, () => []).add(host);
        }
        final groups = grouped.keys.toList()..sort();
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
                              l10n.toolsKeysTitle,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: SalpTokens.space1),
                            Text(
                              l10n.toolsKeysSubtitle,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                            ),
                            const SizedBox(height: SalpTokens.space1),
                            Text(
                              l10n.toolsKeysDescription,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: SalpTokens.space3),
                      _CountBadge(count: entries.length),
                    ],
                  ),
                  const SizedBox(height: SalpTokens.space4),
                  const _MetadataBanner(),
                ],
              ),
            ),
            Expanded(
              child: entries.isEmpty
                  ? (needle.isEmpty
                        ? const _EmptyInventory()
                        : _NoInventoryMatches(query: query.trim()))
                  : ListView(
                      key: const Key('key-inventory-list'),
                      padding: EdgeInsets.fromLTRB(
                        compact ? SalpTokens.space4 : SalpTokens.space6,
                        SalpTokens.space1,
                        compact ? SalpTokens.space4 : SalpTokens.space6,
                        SalpTokens.space6,
                      ),
                      children: [
                        for (final group in groups) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              SalpTokens.space1,
                              SalpTokens.space3,
                              SalpTokens.space1,
                              SalpTokens.space2,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    group,
                                    key: ValueKey('key-inventory-group-$group'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: SalpTokens.space2),
                                Text(
                                  '${grouped[group]!.length}',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          for (final host in grouped[group]!)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: SalpTokens.space2,
                              ),
                              child: _HostMetadataTile(
                                host: host,
                                method: _method(
                                  repository.credentials[host.id] ??
                                      const Credential(),
                                  l10n,
                                ),
                                compact: compact,
                                onEdit: () => onEdit(host),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: SalpTokens.space3,
      vertical: SalpTokens.space1,
    ),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(SalpTokens.radiusBadge),
    ),
    child: Text(
      context.l10n.toolsKeysHostCount(count),
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer),
    ),
  );
}

class _MetadataBanner extends StatelessWidget {
  const _MetadataBanner();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(SalpTokens.space4),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
            ),
            child: Icon(
              Icons.shield_outlined,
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
                  context.l10n.toolsMetadataTitle,
                  style: text.titleMedium?.copyWith(color: colors.onSurface),
                ),
                const SizedBox(height: SalpTokens.space1),
                Text(
                  context.l10n.toolsKeysMetadataBody,
                  style: text.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HostMetadataTile extends StatelessWidget {
  const _HostMetadataTile({
    required this.host,
    required this.method,
    required this.compact,
    required this.onEdit,
  });

  final Host host;
  final String method;
  final bool compact;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final group = host.group.trim().isEmpty ? l10n.toolsUngrouped : host.group;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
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
                    host.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: SalpTokens.space1),
                  Text(
                    '${host.username}@${host.address}:${host.port}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      fontFamily: SalpTokens.monoFontFamily,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: SalpTokens.space1),
                  Wrap(
                    spacing: SalpTokens.space2,
                    runSpacing: SalpTokens.space1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        group,
                        style: text.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      _MethodBadge(method: method),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: SalpTokens.space2),
            Tooltip(
              message: l10n.toolsEditHost(host.label),
              child: compact
                  ? IconButton(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(SalpTokens.controlTouch),
                      ),
                    )
                  : TextButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(l10n.toolsEdit),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MethodBadge extends StatelessWidget {
  const _MethodBadge({required this.method});
  final String method;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: SalpTokens.space2,
      vertical: 2,
    ),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(SalpTokens.radiusBadge),
    ),
    child: Text(
      method,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _NoInventoryMatches extends StatelessWidget {
  const _NoInventoryMatches({required this.query});
  final String query;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SalpTokens.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off, size: 28, color: colors.onSurfaceVariant),
            const SizedBox(height: SalpTokens.space3),
            Text(
              context.l10n.toolsKeysNoMatchTitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: colors.onSurface),
            ),
            const SizedBox(height: SalpTokens.space2),
            Text(
              context.l10n.toolsKeysNoMatchBody(query),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyInventory extends StatelessWidget {
  const _EmptyInventory();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SalpTokens.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(SalpTokens.radiusPanel),
              ),
              child: Icon(
                Icons.vpn_key_outlined,
                size: 26,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: SalpTokens.space4),
            Text(
              context.l10n.toolsKeysEmptyTitle,
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(color: colors.onSurface),
            ),
            const SizedBox(height: SalpTokens.space2),
            Text(
              context.l10n.toolsKeysEmptyBody,
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: SalpTokens.space2),
            Text(
              context.l10n.toolsKeysEmptyFootnote,
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
