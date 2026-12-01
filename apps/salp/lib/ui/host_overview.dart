import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/host_search.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

/// Saved hosts are independent of open sessions; filtering never reconnects one.
class HostOverview extends StatefulWidget {
  const HostOverview({
    super.key,
    required this.hosts,
    required this.selectedId,
    required this.onSelect,
    required this.onOpen,
    required this.onCreate,
    required this.onImport,
    required this.menuBuilder,
    this.probeBuilder,
  });

  final List<Host> hosts;
  final String? selectedId;
  final ValueChanged<Host> onSelect;
  final ValueChanged<Host> onOpen;
  final VoidCallback onCreate;
  final VoidCallback onImport;
  final Widget Function(Host) menuBuilder;
  final Widget Function(Host)? probeBuilder;

  @override
  State<HostOverview> createState() => _HostOverviewState();
}

class _HostOverviewState extends State<HostOverview> {
  final _search = TextEditingController();
  String query = '';
  String? group;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hosts = widget.hosts
        .where(
          (host) =>
              matchesWords(hostSearchText(host), query) &&
              (group == null || host.group == group),
        )
        .toList();
    final groups = widget.hosts.map((host) => host.group).toSet().toList()
      ..sort();
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = constraints.maxWidth < 600 ? 16.0 : 24.0;
        final columns = math.max(
          1,
          ((constraints.maxWidth - padding * 2 + 16) / 296).floor(),
        );
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        return CustomScrollView(
          key: const Key('host-overview-scroll'),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, 24, padding, 20),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: SalpTokens.space2,
                      runSpacing: SalpTokens.space2,
                      children: [
                        ChoiceChip(
                          key: const Key('host-group-all'),
                          label: Text(l10n.workspaceAllGroups),
                          selected: group == null,
                          onSelected: (_) => setState(() => group = null),
                        ),
                        if (widget.onImport != null)
                          OutlinedButton.icon(
                            onPressed: widget.onImport,
                            icon: const Icon(
                              Icons.file_open_outlined,
                              size: 20,
                            ),
                            label: const Text('导入配置'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(padding, 0, padding, padding),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    mainAxisExtent: 204 + math.max(0, scale - 1) * 96,
                  ),
                  itemCount: hosts.length,
                  itemBuilder: (context, index) {
                    final host = hosts[index];
                    return Card(
                      key: Key('host-card-${host.id}'),
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => widget.onConnect(host),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    host.protocol == Protocol.rdp ||
                                            host.protocol == Protocol.vnc
                                        ? Icons.desktop_windows_outlined
                                        : Icons.dns_outlined,
                                    size: 20,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      host.protocol.name.toUpperCase(),
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  widget.menuBuilder(host),
                                ],
                              ),
                              Text(
                                host.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${host.username.isEmpty ? '' : '${host.username}@'}${host.address}:${host.port}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              if (widget.probeBuilder != null)
                                widget.probeBuilder!(host),
                              const Spacer(),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      host.group.isEmpty ? '未分组' : host.group,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => widget.onConnect(host),
                                    icon: const Icon(
                                      Icons.arrow_forward,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                menuBuilder(host),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                SalpTokens.space3,
                SalpTokens.space3,
                SalpTokens.space3,
                SalpTokens.space4,
              ),
          ],
        );
      },
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: SalpTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SalpTokens.space1),
          ...children,
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.mono = false,
  });
  final String label, value;
  final bool mono;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: mono
                  ? theme.textTheme.bodySmall?.copyWith(
                      fontFamily: SalpTokens.monoFontFamily,
                    )
                  : theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
