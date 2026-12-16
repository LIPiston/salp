import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/host_groups.dart';
import '../core/host_search.dart';
import '../core/host_target.dart';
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
    this.onTarget,
    this.onLocal,
    this.onSerial,
    this.groupPaths = const [],
    this.onCreateGroup,
    this.onEditGroup,
    this.onInspect,
    this.inlineDetail,
    this.authSummaryBuilder,
    this.onBulkEdit,
    this.onDefaults,
  });

  final Future<bool?> Function(Set<String>)? onBulkEdit;
  final Future<void> Function(String)? onDefaults;
  final List<Host> hosts;
  final String? selectedId;
  final ValueChanged<Host> onSelect;
  final ValueChanged<Host> onOpen;
  final VoidCallback onCreate;
  final VoidCallback onImport;
  final Widget Function(Host) menuBuilder;
  final Widget Function(Host)? probeBuilder;
  final ValueChanged<HostTarget>? onTarget;
  final VoidCallback? onLocal;
  final VoidCallback? onSerial;
  final Iterable<String> groupPaths;
  final Future<String?> Function(String? parent)? onCreateGroup;
  final Future<String?> Function(String path)? onEditGroup;
  final ValueChanged<Host>? onInspect;
  final Widget? inlineDetail;
  final String Function(Host)? authSummaryBuilder;

  @override
  State<HostOverview> createState() => _HostOverviewState();
}

class _HostOverviewState extends State<HostOverview> {
  final _search = TextEditingController();
  final _breadcrumbScroll = ScrollController();
  Object? _breadcrumbLayout;
  final _selected = <String>{};
  bool _selecting = false;
  String query = '';
  String? group;
  final _tags = <String>{};
  bool _listView = true;
  bool _sortByAddress = false;

  void _clearFilters() => setState(() {
    _search.clear();
    query = '';
    _tags.clear();
  });

  void _submitTarget() {
    final target = HostTarget.parse(_search.text);
    if (target != null) widget.onTarget?.call(target);
  }

  @override
  void didUpdateWidget(covariant HostOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selected.removeWhere((id) => !widget.hosts.any((host) => host.id == id));
  }

  @override
  void dispose() {
    _search.dispose();
    _breadcrumbScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hosts =
        widget.hosts
            .where(
              (host) =>
                  matchesWords(hostSearchText(host), query) &&
                  (group == null || HostGroups.includes(group!, host.group)) &&
                  _tags.every(
                    (tag) =>
                        host.tags.any((value) => value.toLowerCase() == tag),
                  ),
            )
            .toList()
          ..sort((a, b) {
            final first = _sortByAddress ? a.address : a.label;
            final second = _sortByAddress ? b.address : b.label;
            final order = first.toLowerCase().compareTo(second.toLowerCase());
            return order != 0 ? order : a.id.compareTo(b.id);
          });
    final groups = HostGroups(widget.hosts, paths: widget.groupPaths);
    final childGroups = groups.children(group);
    final tagLabels = <String, String>{};
    for (final host in widget.hosts) {
      for (final tag in host.tags) {
        tagLabels.putIfAbsent(tag.toLowerCase(), () => tag);
      }
    }
    // Keep a selected, removed tag reachable until it is explicitly cleared.
    for (final tag in _tags) {
      tagLabels.putIfAbsent(tag, () => tag);
    }
    final tagKeys = tagLabels.keys.toList()..sort();
    final hasFilters = query.isNotEmpty || _tags.isNotEmpty;
    final filtered = hasFilters || group != null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = constraints.maxWidth < 600
            ? SalpTokens.space4
            : SalpTokens.space5;
        final contentWidth = constraints.maxWidth - padding * 2;
        final breadcrumbLayout = (group, contentWidth, l10n);
        if (_breadcrumbLayout != breadcrumbLayout) {
          _breadcrumbLayout = breadcrumbLayout;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _breadcrumbScroll.hasClients) {
              _breadcrumbScroll.jumpTo(
                _breadcrumbScroll.position.maxScrollExtent,
              );
            }
          });
        }
        final gridGap = SalpTokens.space3;
        final columns = math.max(
          1,
          ((contentWidth + gridGap) / (280 + gridGap)).floor(),
        );
        final cardWidth = _listView
            ? contentWidth
            : (contentWidth + gridGap) / columns - gridGap;
        final count = !filtered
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
        if (hosts.isNotEmpty) {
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
            final indexOfSelection = sectionHosts.indexWhere(
              (host) => host.id == widget.selectedId,
            );
            final perRow = _listView ? 1 : columns;
            final rowEnd = math.min(
              sectionHosts.length,
              (indexOfSelection ~/ perRow + 1) * perRow,
            );
            final offset = math.min(
              indexOfSelection % perRow,
              math.max(0, perRow - 2),
            );
            content.add(
              Wrap(
                spacing: gridGap,
                runSpacing: _listView ? 0 : gridGap,
                children: [
                  for (final (i, host) in sectionHosts.indexed) ...[
                    SizedBox(
                      key: ValueKey(host.id),
                      width: cardWidth,
                      child: _HostCard(
                        list: _listView,
                        host: host,
                        selected: _selecting
                            ? _selected.contains(host.id)
                            : host.id == widget.selectedId,
                        bulkSelected: _selecting
                            ? _selected.contains(host.id)
                            : null,
                        onSelect: () {
                          if (_selecting) {
                            setState(() {
                              if (!_selected.add(host.id)) {
                                _selected.remove(host.id);
                              }
                            });
                          } else {
                            widget.onSelect(host);
                          }
                        },
                        onOpen: () {
                          if (!_selecting) widget.onOpen(host);
                        },
                        onInspect: widget.onInspect == null
                            ? null
                            : () => widget.onInspect!(host),
                        authentication: widget.authSummaryBuilder?.call(host),
                        jumps: [
                          for (final id in host.jumpIds)
                            widget.hosts
                                    .where((jump) => jump.id == id)
                                    .firstOrNull
                                    ?.label ??
                                l10n.workspaceJumpMissing,
                        ],
                        menu: widget.menuBuilder(host),
                        probe: widget.probeBuilder?.call(host),
                      ),
                    ),
                    if (!_selecting &&
                        widget.inlineDetail != null &&
                        indexOfSelection >= 0 &&
                        i + 1 == rowEnd)
                      SizedBox(
                        width: contentWidth,
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: offset * (cardWidth + gridGap),
                            right:
                                math.max(0, perRow - offset - 2) *
                                (cardWidth + gridGap),
                          ),
                          child: widget.inlineDetail,
                        ),
                      ),
                  ],
                ],
              ),
            );
          }
        }
        return Column(
          key: const Key('host-overview'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: colors.surfaceContainerLowest,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  SalpTokens.space4,
                  padding,
                  SalpTokens.space3,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('host-overview-search'),
                            controller: _search,
                            autocorrect: false,
                            textInputAction: TextInputAction.go,
                            onChanged: (value) => setState(
                              () => query = value.trim().toLowerCase(),
                            ),
                            onSubmitted: (_) => _submitTarget(),
                            decoration: InputDecoration(
                              hintText: l10n.workspaceHostSearchConnect,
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
                        if (widget.onTarget != null) ...[
                          const SizedBox(width: SalpTokens.space2),
                          Tooltip(
                            message: l10n.workspaceNewConnectionDraftNote,
                            child: TextButton(
                              key: const Key('host-target-submit'),
                              onPressed: HostTarget.parse(_search.text) == null
                                  ? null
                                  : _submitTarget,
                              child: Text(l10n.workspaceNewConnection),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: SalpTokens.space2),
                    Wrap(
                      spacing: SalpTokens.space2,
                      runSpacing: SalpTokens.space2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (_selecting) ...[
                          TextButton(
                            key: const Key('host-bulk-select-visible'),
                            onPressed: () => setState(
                              () => _selected.addAll(
                                hosts.map((host) => host.id),
                              ),
                            ),
                            child: Text(l10n.hostBulkSelectVisible),
                          ),
                          FilledButton(
                            key: const Key('host-bulk-edit'),
                            onPressed: _selected.isEmpty
                                ? null
                                : () async {
                                    final saved = await widget.onBulkEdit!(
                                      Set.of(_selected),
                                    );
                                    if (mounted && saved == true) {
                                      setState(() {
                                        _selecting = false;
                                        _selected.clear();
                                      });
                                    }
                                  },
                            child: Text(l10n.hostBulkTitle(_selected.length)),
                          ),
                        ],
                        FilledButton.icon(
                          key: const Key('host-overview-create'),
                          onPressed: widget.onCreate,
                          icon: const Icon(Icons.add, size: 20),
                          label: Text(l10n.workspaceNewHost),
                        ),
                        if (widget.onCreateGroup != null)
                          TextButton.icon(
                            key: const Key('host-group-create'),
                            icon: const Icon(Icons.folder_outlined, size: 18),
                            label: Text(l10n.hostGroupsNew),
                            onPressed: () async {
                              final path = await widget.onCreateGroup!(group);
                              if (mounted && path != null) {
                                setState(() => group = path);
                              }
                            },
                          ),
                        if (widget.onLocal != null)
                          TextButton.icon(
                            key: const Key('host-local-terminal'),
                            onPressed: widget.onLocal,
                            icon: const Icon(Icons.terminal, size: 18),
                            label: Text(l10n.workspaceLocalTerminal),
                          ),
                        if (widget.onSerial != null)
                          TextButton.icon(
                            key: const Key('host-serial'),
                            onPressed: widget.onSerial,
                            icon: const Icon(Icons.usb, size: 18),
                            label: Text(l10n.workspaceSerial),
                          ),
                        TextButton.icon(
                          key: const Key('host-overview-import'),
                          onPressed: widget.onImport,
                          icon: const Icon(Icons.file_open_outlined, size: 18),
                          label: Text(l10n.workspaceImportConfig),
                        ),
                      ],
                    ),
                    if (groups.paths.isNotEmpty || group != null) ...[
                      const SizedBox(height: SalpTokens.space2),
                      SingleChildScrollView(
                        key: ValueKey(('host-group-path', group)),
                        controller: _breadcrumbScroll,
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ChoiceChip(
                              key: const Key('host-group-all'),
                              label: Text(l10n.workspaceAllGroups),
                              selected: group == null,
                              onSelected: (_) => setState(() => group = null),
                            ),
                            if (group != null)
                              for (final value in HostGroups.ancestors(
                                group!,
                              )) ...[
                                const Icon(Icons.chevron_right, size: 18),
                                ChoiceChip(
                                  key: ValueKey('host-breadcrumb-$value'),
                                  tooltip: value.isEmpty
                                      ? l10n.workspaceUngrouped
                                      : value,
                                  label: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: math.min(
                                        200,
                                        contentWidth - 100,
                                      ),
                                    ),
                                    child: Text(
                                      value.isEmpty
                                          ? l10n.workspaceUngrouped
                                          : HostGroups.label(value),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  selected: group == value,
                                  onSelected: (_) =>
                                      setState(() => group = value),
                                ),
                              ],
                          ],
                        ),
                      ),
                      if (group != null &&
                          group!.isNotEmpty &&
                          HostGroups.isValidPath(group!) &&
                          widget.onEditGroup != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const Key('host-group-edit'),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: Text(l10n.hostGroupsEdit),
                            onPressed: () async {
                              final path = await widget.onEditGroup!(group!);
                              if (mounted && path != null) {
                                setState(() => group = path);
                              }
                            },
                          ),
                        ),
                      if (childGroups.isNotEmpty) ...[
                        const SizedBox(height: SalpTokens.space2),
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: SalpTokens.space1,
                          ),
                          child: Text(
                            l10n.hostGroupsBrowse,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        SingleChildScrollView(
                          key: ValueKey(('host-group-children', group)),
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final value in childGroups)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    right: SalpTokens.space2,
                                  ),
                                  child: Tooltip(
                                    message:
                                        '${value.isEmpty ? l10n.workspaceUngrouped : value}\n${l10n.hostGroupsBrowse}',
                                    child: OutlinedButton.icon(
                                      key: ValueKey('host-group-$value'),
                                      onPressed: () =>
                                          setState(() => group = value),
                                      icon: const Icon(
                                        Icons.folder_outlined,
                                        size: 18,
                                      ),
                                      label: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 180,
                                            ),
                                            child: Text(
                                              value.isEmpty
                                                  ? l10n.workspaceUngrouped
                                                  : HostGroups.label(value),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(
                                            width: SalpTokens.space2,
                                          ),
                                          Text(
                                            '${groups.count(value)}',
                                            style: theme.textTheme.labelSmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                    if (tagKeys.isNotEmpty) ...[
                      const SizedBox(height: SalpTokens.space2),
                      Tooltip(
                        message: l10n.hostTagsFilterHint,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  right: SalpTokens.space2,
                                ),
                                child: Text(
                                  l10n.workspaceHostTags,
                                  style: theme.textTheme.labelMedium,
                                ),
                              ),
                              for (final tag in tagKeys)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    right: SalpTokens.space2,
                                  ),
                                  child: FilterChip(
                                    key: ValueKey('host-tag-$tag'),
                                    label: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 180,
                                      ),
                                      child: Text(
                                        tagLabels[tag]!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    tooltip: tagLabels[tag],
                                    selected: _tags.contains(tag),
                                    onSelected: (selected) => setState(() {
                                      if (selected) {
                                        _tags.add(tag);
                                      } else {
                                        _tags.remove(tag);
                                      }
                                    }),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: padding,
                vertical: SalpTokens.space2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      count,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (widget.onBulkEdit != null)
                    IconButton(
                      key: const Key('host-bulk-select'),
                      tooltip: _selecting
                          ? l10n.auxCommonCancel
                          : l10n.hostBulkSelect,
                      icon: Icon(
                        _selecting ? Icons.close : Icons.checklist,
                        size: 20,
                      ),
                      onPressed: () => setState(() {
                        _selecting = !_selecting;
                        _selected.clear();
                      }),
                    ),
                  if (widget.onDefaults != null)
                    PopupMenuButton<String>(
                      key: const Key('host-defaults-menu'),
                      tooltip: l10n.hostDefaultsTitle,
                      icon: const Icon(Icons.tune, size: 20),
                      onSelected: (value) => widget.onDefaults!(value),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: '',
                          key: const Key('host-global-defaults'),
                          child: Text(l10n.hostDefaultsGlobal),
                        ),
                        if (group != null && group!.isNotEmpty)
                          PopupMenuItem(
                            value: group!,
                            key: const Key('host-group-defaults'),
                            child: Text(l10n.hostDefaultsTitle),
                          ),
                      ],
                    ),
                  if (hasFilters)
                    IconButton(
                      key: const Key('host-clear-filters'),
                      tooltip: l10n.hostClearFilters,
                      onPressed: _clearFilters,
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 20),
                    ),
                  PopupMenuButton<bool>(
                    key: const Key('host-sort'),
                    tooltip: l10n.workspaceHostSort,
                    icon: const Icon(Icons.sort_by_alpha, size: 20),
                    onSelected: (value) =>
                        setState(() => _sortByAddress = value),
                    itemBuilder: (_) => [
                      CheckedPopupMenuItem(
                        key: const Key('host-sort-name'),
                        value: false,
                        checked: !_sortByAddress,
                        child: Text(l10n.workspaceFieldName),
                      ),
                      CheckedPopupMenuItem(
                        key: const Key('host-sort-address'),
                        value: true,
                        checked: _sortByAddress,
                        child: Text(l10n.workspaceFieldAddress),
                      ),
                    ],
                  ),
                  IconButton(
                    key: const Key('host-view-grid'),
                    tooltip: l10n.workspaceHostGrid,
                    isSelected: !_listView,
                    onPressed: () => setState(() => _listView = false),
                    icon: const Icon(Icons.grid_view_outlined, size: 20),
                  ),
                  IconButton(
                    key: const Key('host-view-list'),
                    tooltip: l10n.workspaceHostList,
                    isSelected: _listView,
                    onPressed: () => setState(() => _listView = true),
                    icon: const Icon(Icons.view_list_outlined, size: 20),
                  ),
                ],
              ),
            ),
            Expanded(
              child: hosts.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(padding),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              group != null && !hasFilters
                                  ? Icons.folder_outlined
                                  : widget.hosts.isEmpty
                                  ? Icons.dns_outlined
                                  : Icons.search_off,
                              size: 36,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(height: SalpTokens.space4),
                            Text(
                              group != null && !hasFilters
                                  ? l10n.hostGroupsEmpty
                                  : widget.hosts.isEmpty
                                  ? l10n.workspaceNoHosts
                                  : l10n.workspaceNoHostMatch,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: SalpTokens.space3),
                            TextButton(
                              onPressed: !hasFilters
                                  ? widget.onCreate
                                  : _clearFilters,
                              child: Text(
                                !hasFilters
                                    ? l10n.workspaceNewHost
                                    : l10n.hostClearFilters,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.fromLTRB(
                        padding,
                        0,
                        padding,
                        padding,
                      ),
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
    required this.list,
    required this.host,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
    required this.menu,
    this.probe,
    this.onInspect,
    this.authentication,
    this.bulkSelected,
    this.jumps = const [],
  });

  final bool? bulkSelected;
  final bool list;
  final Host host;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onOpen;
  final Widget menu;
  final Widget? probe;
  final VoidCallback? onInspect;
  final String? authentication;
  final List<String> jumps;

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
      onFocusChange: (_) {
        if (mounted) setState(() {});
      },
      child: Semantics(
        selected: selected,
        button: true,
        onTap: widget.onSelect,
        label:
            '${host.label} ${l10n.workspaceHostCardSemantic(host.protocol.name.toUpperCase(), host.username, host.address, host.port)}',
        child: Listener(
          onPointerDown: (_) {
            _focus.requestFocus();
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = widget.list && constraints.maxWidth >= 680;
              final active = selected || _focus.hasFocus;
              final edge = BorderSide(
                color: active ? colors.primary : colors.outlineVariant,
              );
              final address =
                  '${host.username.isEmpty ? '' : '${host.username}@'}${host.address}:${host.port}';
              final identity = Row(
                children: [
                  if (widget.bulkSelected != null)
                    Checkbox(
                      key: Key('host-bulk-check-${host.id}'),
                      value: widget.bulkSelected,
                      onChanged: (_) => widget.onSelect(),
                    ),
                  Icon(
                    host.protocol == Protocol.rdp ||
                            host.protocol == Protocol.vnc
                        ? Icons.desktop_windows_outlined
                        : Icons.dns_outlined,
                    size: 18,
                    color: active ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: SalpTokens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                host.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            const SizedBox(width: SalpTokens.space2),
                            Text(
                              host.protocol.name.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (selected) ...[
                              const SizedBox(width: SalpTokens.space1),
                              Tooltip(
                                message: l10n.workspaceSelected,
                                child: Icon(
                                  Icons.check,
                                  key: Key('host-selected-${host.id}'),
                                  size: 16,
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        Tooltip(
                          message: address,
                          child: Text(
                            address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFamily: SalpTokens.monoFontFamily,
                            ),
                          ),
                        ),
                        if (host.tags.isNotEmpty)
                          Tooltip(
                            message: host.tags.join(', '),
                            child: Text(
                              [
                                ...host.tags.take(3).map((tag) => '#$tag'),
                                if (host.tags.length > 3)
                                  '+${host.tags.length - 3}',
                              ].join('  '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
              final summary = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.authentication != null)
                    _CardSummary(
                      icon: Icons.vpn_key_outlined,
                      label: l10n.workspaceAuthMethod,
                      value: widget.authentication!,
                    ),
                  if (widget.jumps.isNotEmpty)
                    _CardSummary(
                      icon: Icons.route_outlined,
                      label: l10n.workspaceSectionJumps,
                      value: widget.jumps.join(' → '),
                    ),
                ],
              );
              final probe = widget.probe;
              final actions = [
                if (widget.onInspect != null)
                  IconButton(
                    key: Key('host-inspect-${host.id}'),
                    tooltip: l10n.workspaceHostDetails,
                    onPressed: widget.onInspect,
                    icon: const Icon(Icons.info_outline, size: 18),
                  ),
                widget.menu,
              ];
              return Material(
                key: Key('host-card-${host.id}'),
                color: active
                    ? colors.primary.withValues(alpha: 0.09)
                    : widget.list
                    ? Colors.transparent
                    : colors.surface,
                shape: widget.list
                    ? Border(
                        left: BorderSide(
                          width: 2,
                          color: active ? colors.primary : Colors.transparent,
                        ),
                        bottom: BorderSide(color: colors.outlineVariant),
                      )
                    : RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          SalpTokens.radiusControl,
                        ),
                        side: edge,
                      ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Tooltip(
                          message: l10n.workspaceHostOpenHint,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.onSelect,
                            onDoubleTap: () {
                              _focus.requestFocus();
                              widget.onOpen();
                            },
                            child: wide
                                ? Row(
                                    children: [
                                      Expanded(flex: 5, child: identity),
                                      const SizedBox(width: SalpTokens.space3),
                                      Expanded(flex: 4, child: summary),
                                    ],
                                  )
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      identity,
                                      summary,
                                      if (probe != null)
                                        GestureDetector(
                                          onDoubleTap: () {},
                                          child: probe,
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                      if (wide && probe != null)
                        SizedBox(width: 200, child: probe),
                      if (wide)
                        ...actions
                      else
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: actions,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CardSummary extends StatelessWidget {
  const _CardSummary({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '$label: $value',
    child: Padding(
      padding: const EdgeInsets.only(top: SalpTokens.space1),
      child: Row(
        children: [
          Icon(
            icon,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Text(
              '$label: $value',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A display-only authentication summary; credential values never enter cards.
String hostAuthenticationSummary(
  BuildContext context,
  Host host,
  Credential? credential,
) {
  final l10n = context.l10n;
  if (host.protocol == Protocol.telnet) return l10n.workspaceAuthTelnet;
  final methods = <String>[
    if (credential?.useAgent == true) l10n.workspaceAuthAgent,
    if (credential?.privateKey.isNotEmpty == true ||
        credential?.keyId.isNotEmpty == true)
      l10n.workspaceAuthKey,
    if (credential?.password.isNotEmpty == true) l10n.workspaceAuthPassword,
  ];
  return methods.isEmpty ? l10n.workspaceCredentialNone : methods.join(' · ');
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
            value.keyId.isEmpty &&
            !value.useAgent)) {
      return context.l10n.workspaceCredentialNone;
    }
    return context.l10n.workspaceCredentialSaved;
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SalpTokens.space2),
            child: Row(
              children: [
                IconButton(
                  key: const Key('host-detail-back'),
                  tooltip: l10n.workspaceBackToHosts,
                  onPressed: onBack,
                  icon: const Icon(Icons.expand_less),
                ),
                Expanded(
                  child: Text(
                    host.label,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                menuBuilder(host),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.all(SalpTokens.space3),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final sections = <Widget>[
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
                      if (host.tags.isNotEmpty)
                        _DetailRow(
                          label: l10n.workspaceHostTags,
                          value: host.tags.join(', '),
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
                        value: hostAuthenticationSummary(
                          context,
                          host,
                          credential,
                        ),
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
                            _DetailRow(
                              label: '${i + 1}',
                              value: jumps[i].label,
                            ),
                      ],
                    ),
                ];
                if (bounds.maxWidth < 540) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: sections,
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: sections.first),
                    const SizedBox(width: SalpTokens.space4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: sections.skip(1).toList(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(SalpTokens.space2),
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
