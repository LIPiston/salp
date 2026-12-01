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
        final padding = constraints.maxWidth < 600
            ? SalpTokens.space4
            : SalpTokens.space5;
        final contentWidth = constraints.maxWidth - padding * 2;
        final gridGap = SalpTokens.space3;
        final columns = constraints.maxWidth < 760
            ? 1
            : math.max(1, ((contentWidth + gridGap) / (280 + gridGap)).floor());
        final cardWidth = (contentWidth - gridGap * (columns - 1)) / columns;
        final count = query.isEmpty && group == null
            ? l10n.workspaceSavedHostCount(widget.hosts.length)
            : l10n.workspaceFilteredHostCount(
                hosts.length,
                widget.hosts.length,
              );
        final sections = <String, List<Host>>{};
        for (final host in hosts) {
          sections.putIfAbsent(host.group, () => []).add(host);
        }
        final sectionGroups = sections.keys.toList()..sort();
        final content = <Widget>[];
        if (hosts.isEmpty) {
          content.add(
            Text(
              widget.hosts.isEmpty
                  ? l10n.workspaceNoHosts
                  : l10n.workspaceNoHostMatch,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          );
        } else {
          for (var index = 0; index < sectionGroups.length; index++) {
            final sectionGroup = sectionGroups[index];
            final sectionHosts = sections[sectionGroup]!;
            final sectionCount = l10n.workspaceStatusLibrary(
              sectionHosts.length,
            );
            content.add(
              Padding(
                padding: EdgeInsets.only(
                  top: index == 0 ? 0 : SalpTokens.space4,
                  bottom: SalpTokens.space2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        sectionGroup.isEmpty
                            ? l10n.workspaceUngrouped
                            : sectionGroup,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      sectionCount,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );
            content.add(
              Wrap(
                spacing: gridGap,
                runSpacing: gridGap,
                children: [
                  for (final host in sectionHosts)
                    SizedBox(
                      width: cardWidth,
                      child: _HostCard(
                        host: host,
                        selected: host.id == widget.selectedId,
                        onSelect: () => widget.onSelect(host),
                        onOpen: () => widget.onOpen(host),
                        menu: widget.menuBuilder(host),
                        probe: widget.probeBuilder?.call(host),
                      ),
                    ),
                ],
              ),
            );
          }
        }
        return Column(
          key: const Key('host-overview'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                padding,
                SalpTokens.space4,
                padding,
                SalpTokens.space3,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: SalpTokens.space4,
                    runSpacing: SalpTokens.space2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        l10n.workspaceAllHosts,
                        style: theme.textTheme.headlineSmall,
                      ),
                      OutlinedButton.icon(
                        key: const Key('host-overview-import'),
                        onPressed: widget.onImport,
                        icon: const Icon(Icons.file_open_outlined, size: 18),
                        label: Text(l10n.workspaceImportConfig),
                      ),
                      FilledButton.icon(
                        key: const Key('host-overview-create'),
                        onPressed: widget.onCreate,
                        icon: const Icon(Icons.add, size: 20),
                        label: Text(l10n.workspaceNewHost),
                      ),
                    ],
                  ),
                  const SizedBox(height: SalpTokens.space1),
                  Text(
                    count,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: SalpTokens.space4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: TextField(
                      key: const Key('host-overview-search'),
                      controller: _search,
                      onChanged: (value) =>
                          setState(() => query = value.trim().toLowerCase()),
                      decoration: InputDecoration(
                        hintText: l10n.workspaceSearchHostsHint,
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: l10n.workspaceClearHostSearch,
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
                    const SizedBox(height: SalpTokens.space3),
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
                        for (final value in groups)
                          ChoiceChip(
                            key: ValueKey('host-group-$value'),
                            label: Text(
                              value.isEmpty ? l10n.workspaceUngrouped : value,
                            ),
                            selected: group == value,
                            onSelected: (selected) =>
                                setState(() => group = selected ? value : null),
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
                children: content,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HostCard extends StatefulWidget {
  const _HostCard({
    required this.host,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
    required this.menu,
    this.probe,
  });

  final Host host;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onOpen;
  final Widget menu;
  final Widget? probe;

  @override
  State<_HostCard> createState() => _HostCardState();
}

class _HostCardState extends State<_HostCard> {
  final _focus = FocusNode(debugLabel: 'host-card');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      widget.onOpen();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      widget.onSelect();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final selected = widget.selected;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      child: Semantics(
        selected: selected,
        button: true,
        label:
            '${host.label} ${l10n.workspaceHostCardSemantic(host.protocol.name.toUpperCase(), host.username, host.address, host.port)}',
        child: Card(
          key: Key('host-card-${host.id}'),
          margin: EdgeInsets.zero,
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
            side: BorderSide(
              color: selected ? colors.primary : Colors.transparent,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                SalpTokens.space3,
                SalpTokens.space2,
                SalpTokens.space1,
                SalpTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Listener(
                      onPointerDown: (_) {
                        _focus.requestFocus();
                        widget.onSelect();
                      },
                      child: InkWell(
                        canRequestFocus: false,
                        onDoubleTap: () {
                          _focus.requestFocus();
                          widget.onOpen();
                        },
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(
                                  SalpTokens.radiusControl,
                                ),
                              ),
                              child: Icon(
                                host.protocol == Protocol.rdp ||
                                        host.protocol == Protocol.vnc
                                    ? Icons.desktop_windows_outlined
                                    : Icons.dns_outlined,
                                size: 20,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(width: SalpTokens.space2),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    host.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  Text(
                                    '${host.username.isEmpty ? '' : '${host.username}@'}${host.address}:${host.port}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                      fontFamily: SalpTokens.monoFontFamily,
                                    ),
                                  ),
                                  const SizedBox(height: SalpTokens.space1),
                                  Wrap(
                                    spacing: SalpTokens.space2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        host.protocol.name.toUpperCase(),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                      if (selected)
                                        Text(
                                          l10n.workspaceSelected,
                                          key: Key('host-selected-${host.id}'),
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(color: colors.primary),
                                        ),
                                    ],
                                  ),
                                  if (widget.probe != null)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: SalpTokens.space1,
                                      ),
                                      child: widget.probe,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  widget.menu,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Read-only host inspector. It never renders password or key material and
/// never connects on selection.
class HostDetail extends StatelessWidget {
  const HostDetail({
    super.key,
    required this.host,
    required this.credential,
    required this.onConnect,
    required this.onEdit,
    required this.menuBuilder,
    this.jumps = const [],
    this.status,
    this.onBack,
  });

  final Host host;
  final Credential? credential;
  final VoidCallback onConnect;
  final VoidCallback onEdit;
  final Widget Function(Host) menuBuilder;
  final List<Host> jumps;
  final Widget? status;
  final VoidCallback? onBack;

  String _credentialSummary(BuildContext context) {
    final value = credential;
    if (value == null ||
        (value.password.isEmpty &&
            value.privateKey.isEmpty &&
            !value.useAgent)) {
      return context.l10n.workspaceCredentialNone;
    }
    return context.l10n.workspaceCredentialSaved;
  }

  String _authSummary(BuildContext context) {
    final value = credential;
    final l10n = context.l10n;
    if (host.protocol == Protocol.telnet) return l10n.workspaceAuthTelnet;
    final methods = <String>[
      if (value?.useAgent == true) l10n.workspaceAuthAgent,
      if (value?.privateKey.isNotEmpty == true) l10n.workspaceAuthKey,
      if (value?.password.isNotEmpty == true) l10n.workspaceAuthPassword,
    ];
    return methods.isEmpty ? l10n.workspaceAuthNone : methods.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final probe = host.probe;
    return Material(
      key: const Key('host-detail'),
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 56,
            child: Row(
              children: [
                if (onBack != null)
                  IconButton(
                    key: const Key('host-detail-back'),
                    tooltip: l10n.workspaceBackToHosts,
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back),
                  ),
                const SizedBox(width: SalpTokens.space1),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(
                      SalpTokens.radiusControl,
                    ),
                  ),
                  child: Icon(
                    host.protocol == Protocol.rdp ||
                            host.protocol == Protocol.vnc
                        ? Icons.desktop_windows_outlined
                        : Icons.dns_outlined,
                    size: 20,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: SalpTokens.space2),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        host.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        '${host.protocol.name.toUpperCase()} · ${host.group.isEmpty ? l10n.workspaceUngrouped : host.group}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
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
              children: [
                _DetailSection(
                  title: l10n.workspaceSectionConnection,
                  children: [
                    _DetailRow(
                      label: l10n.workspaceFieldName,
                      value: host.label,
                    ),
                    _DetailRow(
                      label: l10n.workspaceFieldProtocol,
                      value: host.protocol.name.toUpperCase(),
                    ),
                    _DetailRow(
                      label: l10n.workspaceFieldAddress,
                      value: host.address,
                      mono: true,
                    ),
                    _DetailRow(
                      label: l10n.workspaceFieldPort,
                      value: '${host.port}',
                      mono: true,
                    ),
                    _DetailRow(
                      label: l10n.workspaceFieldUsername,
                      value: host.username.isEmpty
                          ? l10n.workspaceAuthNone
                          : host.username,
                      mono: true,
                    ),
                    _DetailRow(
                      label: l10n.workspaceFieldGroup,
                      value: host.group.isEmpty
                          ? l10n.workspaceUngrouped
                          : host.group,
                    ),
                  ],
                ),
                _DetailSection(
                  title: l10n.workspaceSectionAuth,
                  children: [
                    _DetailRow(
                      label: l10n.workspaceCredential,
                      value: _credentialSummary(context),
                    ),
                    _DetailRow(
                      label: l10n.workspaceAuthMethod,
                      value: _authSummary(context),
                    ),
                  ],
                ),
                _DetailSection(
                  title: l10n.workspaceSectionStatus,
                  children: [
                    _DetailRow(
                      label: l10n.workspaceProbeSetting,
                      value: probe.enabled
                          ? l10n.workspaceProbeOn
                          : l10n.workspaceProbeOff,
                    ),
                    ?status,
                  ],
                ),
                if (jumps.isNotEmpty || host.jumpIds.isNotEmpty)
                  _DetailSection(
                    title: l10n.workspaceSectionJumps,
                    children: [
                      if (jumps.isEmpty)
                        Text(
                          l10n.workspaceJumpMissing,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                          ),
                        )
                      else
                        for (var i = 0; i < jumps.length; i++)
                          _DetailRow(label: '${i + 1}', value: jumps[i].label),
                    ],
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.all(SalpTokens.space3),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: SalpTokens.space2,
              overflowSpacing: SalpTokens.space2,
              children: [
                OutlinedButton.icon(
                  key: const Key('host-detail-edit'),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(l10n.workspaceEdit),
                ),
                FilledButton(
                  key: const Key('host-detail-connect'),
                  onPressed: onConnect,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l10n.workspaceConnect),
                      const SizedBox(width: SalpTokens.space1),
                      const Icon(Icons.arrow_forward, size: 18),
                    ],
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
