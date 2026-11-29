import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/host_search.dart';

/// Saved hosts are independent of open sessions; filtering never reconnects one.
class HostOverview extends StatefulWidget {
  const HostOverview({
    super.key,
    required this.hosts,
    required this.onCreate,
    required this.onConnect,
    required this.menuBuilder,
    this.onImport,
    this.probeBuilder,
  });

  final List<Host> hosts;
  final VoidCallback onCreate;
  final ValueChanged<Host> onConnect;
  final Widget Function(Host) menuBuilder;
  final VoidCallback? onImport;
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
                      spacing: 24,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('全部主机', style: theme.textTheme.headlineSmall),
                        FilledButton.icon(
                          onPressed: widget.onCreate,
                          icon: const Icon(Icons.add, size: 20),
                          label: const Text('新建主机'),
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
                    const SizedBox(height: 8),
                    Text(
                      query.isEmpty && group == null
                          ? '已保存 ${widget.hosts.length} 台主机'
                          : '显示 ${hosts.length} / ${widget.hosts.length} 台主机',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: TextField(
                        key: const Key('host-overview-search'),
                        controller: _search,
                        onChanged: (value) =>
                            setState(() => query = value.trim().toLowerCase()),
                        decoration: InputDecoration(
                          hintText: '搜索主机、地址或分组',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空主机搜索',
                                  onPressed: () => setState(() {
                                    _search.clear();
                                    query = '';
                                  }),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                        ),
                      ),
                    ),
                    if (groups.length > 1 || group != null) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            key: const Key('host-group-all'),
                            label: const Text('全部分组'),
                            selected: group == null,
                            onSelected: (_) => setState(() => group = null),
                          ),
                          for (final value in groups)
                            ChoiceChip(
                              key: ValueKey('host-group-$value'),
                              label: Text(value.isEmpty ? '未分组' : value),
                              selected: group == value,
                              onSelected: (selected) => setState(
                                () => group = selected ? value : null,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (hosts.isEmpty)
              SliverPadding(
                padding: EdgeInsets.all(padding),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    widget.hosts.isEmpty
                        ? '暂无主机。新建主机或导入配置。'
                        : '没有匹配的主机，请尝试其他名称、地址或分组。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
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
                                    label: const Text('连接'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
