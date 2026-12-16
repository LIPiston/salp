import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/host_groups.dart';
import '../core/host_probe.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

enum FleetLayout {
  classic,
  host,
  focus,
  minimal;

  String label(BuildContext context) {
    final l = context.l10n;
    return switch (this) {
      classic => l.fleetClassic,
      host => l.fleetHost,
      focus => l.fleetFocus,
      minimal => l.fleetMinimal,
    };
  }
}

enum FleetStatus {
  online,
  paused,
  unknown;

  String label(BuildContext context) => switch (this) {
    online => context.l10n.fleetOnline,
    paused => context.l10n.fleetPaused,
    unknown => context.l10n.fleetIdle,
  };
  Color color(ColorScheme colors) => switch (this) {
    online =>
      colors.brightness == Brightness.dark
          ? SalpTokens.positive
          : const Color(0xff08654e),
    paused => colors.primary,
    unknown => colors.onSurfaceVariant,
  };
}

FleetStatus fleetStatus(
  HostProbeController? probe,
  bool connected,
  DateTime now,
) {
  if (connected) return FleetStatus.online;
  if (probe == null) return FleetStatus.unknown;
  if (probe.phase == HostProbePhase.paused) return FleetStatus.paused;
  final at = probe.metrics?.at;
  if (probe.running &&
      at != null &&
      now.difference(at).inSeconds <= probe.settings.intervalSeconds + 30) {
    return FleetStatus.online;
  }
  return FleetStatus.unknown;
}

typedef FleetSession = ({
  String hostId,
  String title,
  bool connected,
  VoidCallback select,
});

class FleetModel {
  FleetModel(this.repo, this.probes, this.sessions, this.select);
  final Repository repo;
  final Map<String, HostProbeController> probes;
  final List<FleetSession> sessions;
  final ValueChanged<Host> select;
  late final connected = {
    for (final s in sessions)
      if (s.connected) s.hostId,
  };
  FleetStatus status(Host h) =>
      fleetStatus(probes[h.id], connected.contains(h.id), DateTime.now());
}

class FleetTree extends StatefulWidget {
  const FleetTree({
    super.key,
    required this.model,
    required this.active,
    required this.home,
  });
  final FleetModel model;
  final String? active;
  final VoidCallback home;
  @override
  State<FleetTree> createState() => _FleetTreeState();
}

class _FleetTreeState extends State<FleetTree> {
  final collapsed = <String>{};
  String query = '';
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final model = widget.model;
    final hosts =
        model.repo.hosts
            .where(
              (h) => '${h.label} ${h.group} ${h.address} ${h.tags.join(' ')}'
                  .toLowerCase()
                  .contains(query),
            )
            .toList()
          ..sort((a, b) => a.label.compareTo(b.label));
    final groups = HostGroups(
      hosts,
      paths: query.isEmpty ? model.repo.hostGroups : const [],
    );
    final direct = <String, List<Host>>{};
    for (final h in hosts) {
      direct.putIfAbsent(h.group, () => []).add(h);
    }
    final rows = <Widget>[];
    void visit(String? path, int depth) {
      for (final group in groups.children(path)) {
        final open = query.isNotEmpty || !collapsed.contains(group);
        final label = group.isEmpty
            ? l.workspaceUngrouped
            : HostGroups.label(group);
        final inset = 8.0 + depth.clamp(0, 5) * 12;
        rows.add(
          InkWell(
            key: ValueKey('fleet-group-$group'),
            onTap: () => setState(() {
              if (query.isNotEmpty) return;
              if (open) {
                collapsed.add(group);
              } else {
                collapsed.remove(group);
              }
            }),
            child: Padding(
              padding: EdgeInsets.fromLTRB(inset, 10, 12, 10),
              child: Row(
                children: [
                  Icon(
                    open ? Icons.expand_more : Icons.chevron_right,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Tooltip(
                      message: group,
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ),
                  Text(
                    '${groups.count(group)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        );
        if (!open) continue;
        visit(group, depth + 1);
        for (final h in direct[group] ?? const <Host>[]) {
          final status = model.status(h);
          final selected = widget.active == h.id;
          rows.add(
            Material(
              color: selected
                  ? theme.colorScheme.primary.withValues(alpha: 0.1)
                  : Colors.transparent,
              child: InkWell(
                key: ValueKey('fleet-tree-${h.id}'),
                onTap: () => model.select(h),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(inset + 12, 5, 8, 5),
                  child: Row(
                    children: [
                      Tooltip(
                        message: status.label(context),
                        child: Icon(
                          Icons.circle,
                          size: 7,
                          color: status.color(theme.colorScheme),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              h.label,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: selected
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              h.address,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontFamily: SalpTokens.monoFontFamily,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
      }
    }

    visit(null, 0);
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.dashboard_outlined, size: 18),
            title: Text(l.fleetDashboard),
            onTap: widget.home,
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              key: const Key('fleet-tree-filter'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: l.workspaceSearchHostsHint,
              ),
              onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: ListView(
              children: rows.isEmpty
                  ? [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          hosts.isEmpty && query.isEmpty
                              ? l.workspaceNoHosts
                              : l.workspaceNoHostMatch,
                        ),
                      ),
                    ]
                  : rows,
            ),
          ),
        ],
      ),
    );
  }
}

class FleetDashboard extends StatefulWidget {
  const FleetDashboard({
    super.key,
    required this.model,
    required this.selected,
    required this.home,
    required this.connect,
    required this.files,
    required this.menu,
    required this.retry,
    required this.wall,
    required this.toggleWall,
    required this.tree,
  });
  final FleetModel model;
  final Host? selected;
  final VoidCallback home, toggleWall;
  final ValueChanged<Host> connect, files, retry;
  final Widget Function(Host) menu;
  final Widget? tree;
  final bool wall;
  @override
  State<FleetDashboard> createState() => _FleetDashboardState();
}

class _FleetDashboardState extends State<FleetDashboard> {
  FleetStatus? filter;
  int page = 0;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        setState(() {
          if (widget.wall) page++;
        });
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(FleetDashboard old) {
    super.didUpdateWidget(old);
    if (old.wall != widget.wall || old.selected?.id != widget.selected?.id) {
      page = 0;
      filter = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final model = widget.model;
    final repo = model.repo;
    final host = widget.selected;
    final byId = {for (final h in repo.hosts) h.id: h};
    final recent = repo.recentConnections
        .where((r) => byId.containsKey(r.hostId))
        .take(6);
    final sessions = model.sessions.where(
      (s) => host == null || host.id == s.hostId,
    );
    final groups = repo.hosts.map((h) => h.group).toSet().toList()..sort();
    final group = widget.wall && groups.isNotEmpty
        ? groups[page % groups.length]
        : null;
    final hosts = repo.hosts
        .where((h) => group == null || h.group == group)
        .toList();
    final shown = hosts.where(
      (h) => filter == null || model.status(h) == filter,
    );
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
      child: Text(title, style: theme.textTheme.titleSmall),
    );
    Widget row(Host h) {
      final probe = model.probes[h.id];
      final st = model.status(h);
      final m = probe?.metrics;
      return Column(
        children: [
          InkWell(
            key: ValueKey('fleet-row-${h.id}'),
            onTap: widget.wall ? null : () => model.select(h),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              child: LayoutBuilder(
                builder: (context, c) {
                  final title = Row(
                    children: [
                      Icon(Icons.circle, size: 8, color: st.color(colors)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              h.label,
                              style: theme.textTheme.titleSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${h.address}:${h.port}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontFamily: SalpTokens.monoFontFamily,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        st.label(context),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: st.color(colors),
                        ),
                      ),
                    ],
                  );
                  final stats = Text(
                    m != null && probe!.running
                        ? '${m.summary}\n${m.network}'
                        : probe?.status ?? l.workspaceProbeDisabled,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  );
                  final action = widget.wall
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: l.workspaceConnect,
                          onPressed: () => widget.connect(h),
                          icon: const Icon(Icons.play_arrow_outlined),
                        );
                  return Row(
                    children: [
                      Expanded(
                        child: c.maxWidth >= 600
                            ? Row(
                                children: [
                                  Expanded(child: title),
                                  const SizedBox(width: 24),
                                  Expanded(child: stats),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [title, stats],
                              ),
                      ),
                      action,
                    ],
                  );
                },
              ),
            ),
          ),
          const Divider(),
        ],
      );
    }

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(l.fleetSessions),
        const Divider(),
        if (sessions.isEmpty)
          const Padding(padding: EdgeInsets.all(12), child: Text('—')),
        for (final s in sessions)
          ListTile(
            onTap: s.select,
            leading: Icon(
              Icons.terminal,
              size: 18,
              color: s.connected ? colors.primary : null,
            ),
            title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        heading(l.workspaceRecent),
        const Divider(),
        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(l.workspaceNoRecent),
          ),
        for (final r in recent)
          ListTile(
            onTap: () => model.select(byId[r.hostId]!),
            title: Text(
              byId[r.hostId]!.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${r.kind} · ${r.lastConnectedAt.toLocal().toString().substring(0, 16)}',
            ),
          ),
      ],
    );
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        children: [
          Row(
            children: [
              if (widget.tree != null && !widget.wall)
                IconButton(
                  key: const Key('fleet-open-tree'),
                  tooltip: l.fleetTree,
                  icon: const Icon(Icons.account_tree_outlined),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    builder: (context) => SafeArea(child: widget.tree!),
                  ),
                ),
              if (host != null)
                IconButton(
                  tooltip: l.fleetDashboard,
                  onPressed: widget.home,
                  icon: const Icon(Icons.arrow_back),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  host?.label ??
                      (group == ''
                          ? l.workspaceUngrouped
                          : group ?? l.fleetDashboard),
                  style: theme.textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (host != null) widget.menu(host),
              if (widget.wall && groups.length > 1) ...[
                IconButton(
                  tooltip: l.fleetPrevious,
                  onPressed: () => setState(() => page--),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: l.fleetNext,
                  onPressed: () => setState(() => page++),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
              if (host == null)
                IconButton(
                  key: const Key('fleet-wall'),
                  tooltip: l.fleetDisplay,
                  onPressed: widget.toggleWall,
                  icon: Icon(
                    widget.wall ? Icons.fullscreen_exit : Icons.fullscreen,
                  ),
                ),
            ],
          ),
          const Divider(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth > 920 && !widget.wall;
                final body = ListView(
                  key: ValueKey((host?.id, group, widget.wall)),
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (host == null) ...[
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final status in <FleetStatus?>[
                            null,
                            ...FleetStatus.values,
                          ])
                            TextButton(
                              key: ValueKey(
                                'fleet-filter-${status?.name ?? 'all'}',
                              ),
                              style: TextButton.styleFrom(
                                backgroundColor: filter == status
                                    ? colors.primaryContainer
                                    : colors.surface,
                                foregroundColor: filter == status
                                    ? colors.onPrimaryContainer
                                    : colors.onSurface,
                              ),
                              onPressed: () => setState(() => filter = status),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${status == null ? hosts.length : hosts.where((h) => model.status(h) == status).length}',
                                      style: theme.textTheme.headlineSmall,
                                    ),
                                    Text(
                                      status?.label(context) ??
                                          l.workspaceAllHosts,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      heading(l.workspaceSectionStatus),
                      const Divider(),
                      if (shown.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            hosts.isEmpty
                                ? l.workspaceNoHosts
                                : l.workspaceNoHostMatch,
                          ),
                        ),
                      for (final h in shown) row(h),
                    ] else ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          FilledButton.icon(
                            key: const Key('fleet-connect'),
                            onPressed: () => widget.connect(host),
                            icon: const Icon(Icons.play_arrow, size: 18),
                            label: Text(l.workspaceConnect),
                          ),
                          if (host.protocol == Protocol.ssh ||
                              host.protocol == Protocol.mosh)
                            TextButton.icon(
                              key: const Key('fleet-files'),
                              onPressed: () => widget.files(host),
                              icon: const Icon(Icons.folder_outlined, size: 18),
                              label: const Text('SFTP'),
                            ),
                          if (model.probes.containsKey(host.id))
                            TextButton.icon(
                              onPressed: () => widget.retry(host),
                              icon: const Icon(Icons.refresh, size: 18),
                              label: Text(l.workspaceRetryProbe),
                            ),
                        ],
                      ),
                      heading(l.fleetOverview),
                      const Divider(),
                      ListTile(
                        title: Text(
                          '${host.protocol.name.toUpperCase()} · ${host.address}:${host.port}',
                        ),
                        subtitle: Text(
                          [
                            host.group,
                            ...host.tags,
                          ].where((v) => v.isNotEmpty).join(' · '),
                        ),
                        trailing: Text(model.status(host).label(context)),
                      ),
                      heading(l.fleetMetrics),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          [
                            model.probes[host.id]?.status ??
                                l.workspaceProbeDisabled,
                            if (model.probes[host.id]?.metrics
                                case final m?) ...[
                              m.summary,
                              m.network,
                              l.workspaceProbeUptime(m.uptime),
                            ],
                          ].join('\n'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.8,
                          ),
                        ),
                      ),
                    ],
                    if (!wide && !widget.wall) side,
                  ],
                );
                return wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: body),
                          const VerticalDivider(width: 1),
                          SizedBox(
                            width: 284,
                            child: SingleChildScrollView(child: side),
                          ),
                        ],
                      )
                    : body;
              },
            ),
          ),
        ],
      ),
    );
  }
}
