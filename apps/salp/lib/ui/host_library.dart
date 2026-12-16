import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/host.dart';
import '../core/host_target.dart';
import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'forwarding_page.dart';
import 'host_overview.dart';
import 'host_group_dialog.dart';
import 'host_bulk_dialog.dart';
import 'key_inventory.dart';
import 'known_hosts_page.dart';
import 'logs_dialog.dart';
import 'scripts_panel.dart';
import 'sensitive_authentication.dart';

enum LibrarySection { hosts, keys, tunnels, scripts, knownHosts, logs }

extension LibrarySectionX on LibrarySection {
  String label(BuildContext context) => switch (this) {
    LibrarySection.hosts => context.l10n.workspaceResourceHosts,
    LibrarySection.keys => context.l10n.workspaceResourceKeys,
    LibrarySection.tunnels => context.l10n.workspaceResourceTunnels,
    LibrarySection.scripts => context.l10n.workspaceResourceScripts,
    LibrarySection.knownHosts => context.l10n.workspaceResourceKnownHosts,
    LibrarySection.logs => context.l10n.workspaceResourceLogs,
  };

  IconData get icon => switch (this) {
    LibrarySection.hosts => Icons.dns_outlined,
    LibrarySection.keys => Icons.vpn_key_outlined,
    LibrarySection.tunnels => Icons.route_outlined,
    LibrarySection.scripts => Icons.code,
    LibrarySection.knownHosts => Icons.verified_user_outlined,
    LibrarySection.logs => Icons.receipt_long_outlined,
  };

  String get key => switch (this) {
    LibrarySection.hosts => 'hosts',
    LibrarySection.keys => 'keys',
    LibrarySection.tunnels => 'tunnels',
    LibrarySection.scripts => 'scripts',
    LibrarySection.knownHosts => 'known-hosts',
    LibrarySection.logs => 'logs',
  };
}

/// Resource navigation shared by the host-library sidebar and the narrow
/// drawer. Settings and lock live in the top-right toolbar so they stay
/// reachable without a duplicate labeled rail entry.
class LibraryNavigation extends StatelessWidget {
  const LibraryNavigation({
    super.key,
    required this.section,
    this.onSettings,
    this.onLock,
    required this.onSection,
    this.extended = true,
    this.collapsible = false,
    this.onToggle,
  });

  final LibrarySection section;
  final ValueChanged<LibrarySection> onSection;
  final VoidCallback? onSettings, onLock;
  final bool extended;
  final bool collapsible;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    return Material(
      key: const Key('library-nav'),
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (collapsible)
            SizedBox(
              height: 48,
              child: Align(
                alignment: extended
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: IconButton(
                  key: const Key('library-nav-toggle'),
                  tooltip: extended
                      ? l10n.workspaceHideNavigation
                      : l10n.workspaceShowNavigation,
                  onPressed: onToggle,
                  icon: Icon(
                    extended ? Icons.chevron_left : Icons.chevron_right,
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: SalpTokens.space2),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: SalpTokens.space1,
              ),
              children: [
                for (final value in LibrarySection.values)
                  _NavItem(
                    key: Key('library-nav-${value.key}'),
                    icon: value.icon,
                    label: value.label(context),
                    selected: value == section,
                    extended: extended,
                    onTap: () => onSection(value),
                  ),
              ],
            ),
          ),
          if (onSettings != null) ...[
            Divider(height: 1, color: colors.outlineVariant),
            _NavItem(
              key: const Key('settings-open-button'),
              icon: Icons.settings_outlined,
              label: l10n.workspaceSettings,
              selected: false,
              extended: extended,
              onTap: onSettings,
            ),
            _NavItem(
              key: const Key('lock-open-button'),
              icon: Icons.lock_outline,
              label: l10n.workspaceLock,
              tooltip: onLock == null
                  ? l10n.workspaceLockUnavailable
                  : l10n.workspaceLock,
              selected: false,
              extended: extended,
              onTap: onLock,
            ),
          ],
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    this.tooltip,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? tooltip;
  final bool selected;
  final bool extended;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Row(
      mainAxisAlignment: extended
          ? MainAxisAlignment.start
          : MainAxisAlignment.center,
      children: [
        if (extended) const SizedBox(width: SalpTokens.space3),
        Icon(
          icon,
          size: 20,
          color: selected ? colors.primary : colors.onSurfaceVariant,
        ),
        if (extended) ...[
          const SizedBox(width: SalpTokens.space3),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: selected ? colors.primary : colors.onSurface,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ],
    );
    return Tooltip(
      message: tooltip ?? label,
      child: Semantics(
        selected: selected,
        button: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Material(
            color: selected
                ? colors.primary.withValues(alpha: 0.11)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      width: 2,
                      color: selected ? colors.primary : Colors.transparent,
                    ),
                  ),
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HostLibrary extends StatefulWidget {
  const HostLibrary({
    super.key,
    required this.repository,
    required this.section,
    required this.onSectionChanged,
    required this.onConnect,
    required this.menuBuilder,
    required this.onSaved,
    required this.onImport,
    this.onSettings,
    this.onLock,
    required this.onOpenNavigation,
    this.sessions = const [],
    this.scriptTargets = const [],
    this.probeBuilder,
    this.onTarget,
    this.onLocal,
    this.onSerial,
    this.onForwardingConnect,
  });

  final Repository repository;
  final LibrarySection section;
  final ValueChanged<LibrarySection> onSectionChanged;
  final ValueChanged<Host> onConnect;
  final Widget Function(Host) menuBuilder;
  final ValueChanged<Host> onSaved;
  final VoidCallback onImport;
  final VoidCallback? onSettings, onLock;
  final VoidCallback onOpenNavigation;
  final List<TerminalSession> sessions;
  final List<ScriptTarget> scriptTargets;
  final Widget Function(Host)? probeBuilder;
  final ValueChanged<HostTarget>? onTarget;
  final VoidCallback? onLocal;
  final VoidCallback? onSerial;
  final Future<TerminalSession?> Function(Host)? onForwardingConnect;

  @override
  State<HostLibrary> createState() => HostLibraryState();
}

class _HostEdit {
  _HostEdit({required this.key, this.host, this.duplicate = false, this.draft});
  final GlobalKey<HostEditorState> key;
  final Host? host;
  final bool duplicate;
  final HostDraft? draft;
}

class HostLibraryState extends State<HostLibrary> {
  final _visited = <LibrarySection>{};
  final _overviewKey = GlobalKey(debugLabel: 'host-overview-view');
  final _scriptsKey = GlobalKey<ScriptsPanelState>();
  String? _selectedHostId;
  bool _inspecting = false;
  _HostEdit? _edit;
  bool? _navExpanded;

  Repository get repo => widget.repository;

  bool get hasDetail => _edit != null || (_inspecting && selectedHost != null);

  @override
  void initState() {
    super.initState();
    _visited.add(widget.section);
    repo.revision.addListener(_revisionChanged);
  }

  @override
  void didUpdateWidget(HostLibrary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section) _visited.add(widget.section);
  }

  @override
  void dispose() {
    repo.revision.removeListener(_revisionChanged);
    super.dispose();
  }

  void _revisionChanged() {
    if (!mounted) return;
    setState(() {
      if (_selectedHostId != null &&
          !repo.hosts.any((host) => host.id == _selectedHostId)) {
        _selectedHostId = null;
        _inspecting = false;
      }
      final edit = _edit;
      if (edit != null &&
          edit.host != null &&
          !edit.duplicate &&
          !repo.hosts.any((host) => host.id == edit.host!.id)) {
        // An externally deleted host cannot be re-created by a stale draft.
        _edit = null;
      }
    });
  }

  Host? get selectedHost =>
      repo.hosts.where((host) => host.id == _selectedHostId).firstOrNull;

  /// Opens a single host draft. An existing dirty draft must be saved,
  /// discarded or continued before the edit target changes.
  Future<void> edit([
    Host? host,
    bool duplicate = false,
    HostDraft? draft,
  ]) async {
    if (repo.locked) return;
    if (host != null) {
      final authority = repo.epoch;
      final check = await authorizeSensitiveDialog(
        context,
        repo,
        SensitiveAction.credentialEdit,
      );
      if (check == null || !mounted) return;
      check();
      if (repo.locked || repo.epoch != authority) return;
    }
    final current = _edit;
    if (current != null) {
      final sameTarget =
          host != null &&
          !current.duplicate &&
          !duplicate &&
          current.host?.id == host.id;
      if (sameTarget) return;
      final state = current.key.currentState;
      final outcome =
          await state?.closeEmbedded() ?? HostEditorOutcome.discarded;
      if (!mounted || outcome == HostEditorOutcome.cancelled) return;
    }
    if (!mounted || repo.locked) return;
    setState(() {
      _selectedHostId = host?.id;
      _inspecting = false;
      _edit = _HostEdit(
        key: GlobalKey<HostEditorState>(),
        host: host,
        duplicate: duplicate,
        draft: draft,
      );
    });
  }

  /// Closes the draft for [host] before a destructive host action. Returns
  /// false when the user chose to keep editing.
  Future<bool> closeEditorFor(Host host) async {
    final edit = _edit;
    if (edit == null || edit.host?.id != host.id) return true;
    final state = edit.key.currentState;
    final outcome = await state?.closeEmbedded() ?? HostEditorOutcome.discarded;
    if (!mounted) return true;
    if (outcome == HostEditorOutcome.cancelled) return false;
    if (_edit == edit) setState(() => _edit = null);
    return true;
  }

  /// Handles global back for the host library. Returns true when the detail,
  /// editor or selection consumed the action.
  Future<bool> back() async {
    if (widget.section == LibrarySection.scripts) {
      return await _scriptsKey.currentState?.back() ?? false;
    }
    final edit = _edit;
    if (edit != null) {
      final state = edit.key.currentState;
      final outcome =
          await state?.closeEmbedded() ?? HostEditorOutcome.discarded;
      if (!mounted) return true;
      if (outcome == HostEditorOutcome.cancelled) return true;
      if (_edit == edit) setState(() => _edit = null);
      return true;
    }
    if (_selectedHostId != null) {
      setState(() {
        _selectedHostId = null;
        _inspecting = false;
      });
      return true;
    }
    return false;
  }

  Future<void> _cancelEdit() async {
    final edit = _edit;
    if (edit == null) return;
    final state = edit.key.currentState;
    final outcome = await state?.closeEmbedded() ?? HostEditorOutcome.discarded;
    if (!mounted || outcome == HostEditorOutcome.cancelled) return;
    if (_edit == edit) setState(() => _edit = null);
  }

  void _hostSaved(Host host, bool connect) {
    setState(() {
      _selectedHostId = host.id;
      _inspecting = true;
      _edit = null;
    });
    widget.onSaved(host);
    if (connect) widget.onConnect(host);
  }

  void _inspect(Host host) => setState(() {
    _inspecting = !_inspecting || _selectedHostId != host.id;
    _selectedHostId = host.id;
  });

  void _backFromDetail() => setState(() => _inspecting = false);

  Future<String?> _manageGroup({String? path, String? parent}) async {
    final edit = _edit;
    if (edit != null) {
      final outcome =
          await edit.key.currentState?.closeEmbedded() ??
          HostEditorOutcome.discarded;
      if (!mounted || outcome == HostEditorOutcome.cancelled) return null;
      if (_edit == edit) setState(() => _edit = null);
    }
    if (!mounted || repo.locked) return null;
    return showHostGroupDialog(context, repo, path: path, parent: parent);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final showNavigation = totalWidth >= 640;
        final extended = _navExpanded ?? totalWidth >= 1100;
        final navWidth = showNavigation ? (extended ? 168.0 : 48.0) : 0.0;
        final contentWidth = totalWidth - navWidth;
        final detailSideBySide = contentWidth - 304 >= 400;
        // On narrow layouts the host detail/editor fills the content area and
        // provides its own back/title bar, so the library header would only
        // duplicate it. The overview and side-by-side layouts keep the header.
        final detailOwnsHeader =
            !showNavigation &&
            !detailSideBySide &&
            widget.section == LibrarySection.hosts &&
            _edit != null;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showNavigation) ...[
              SizedBox(
                width: navWidth,
                child: LibraryNavigation(
                  section: widget.section,
                  onSection: widget.onSectionChanged,
                  extended: extended,
                  onSettings: widget.onSettings,
                  onLock: widget.onLock,
                  collapsible: true,
                  onToggle: () => setState(() => _navExpanded = !extended),
                ),
              ),
              VerticalDivider(
                width: 1,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!showNavigation && !detailOwnsHeader)
                    _LibraryHeader(
                      section: widget.section,
                      onOpenNavigation: widget.onOpenNavigation,
                    ),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final value in LibrarySection.values)
                          if (_visited.contains(value))
                            Offstage(
                              key: ValueKey(value),
                              offstage: value != widget.section,
                              child: ExcludeFocus(
                                excluding: value != widget.section,
                                child: TickerMode(
                                  enabled: value == widget.section,
                                  child: _content(
                                    value,
                                    contentWidth,
                                    detailSideBySide,
                                  ),
                                ),
                              ),
                            ),
                      ],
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

  Widget _content(
    LibrarySection value,
    double contentWidth,
    bool detailSideBySide,
  ) => switch (value) {
    LibrarySection.hosts => _hostsContent(detailSideBySide),
    LibrarySection.keys => KeyInventory(
      repository: repo,
      onEdit: (host) {
        widget.onSectionChanged(LibrarySection.hosts);
        return edit(host);
      },
    ),
    LibrarySection.tunnels => ForwardingPage(
      repository: repo,
      sessions: widget.sessions,
      onConnectHosts: () => widget.onSectionChanged(LibrarySection.hosts),
      onConnectHost: widget.onForwardingConnect,
    ),
    LibrarySection.scripts => ScriptsPanel(
      key: _scriptsKey,
      repository: repo,
      targets: widget.scriptTargets,
    ),
    LibrarySection.knownHosts => KnownHostsPage(repository: repo),
    LibrarySection.logs => LogsPanel(repository: repo),
  };

  Widget _hostsContent(bool detailSideBySide) {
    final host = _inspecting ? selectedHost : null;
    final editing = _edit;
    final detail = editing != null
        ? HostEditor(
            key: editing.key,
            repository: repo,
            host: editing.host,
            duplicate: editing.duplicate,
            draft: editing.draft,
            embedded: true,
            onBack: () => unawaited(_cancelEdit()),
            onSaved: _hostSaved,
          )
        : null;
    final inlineDetail = editing != null || host == null
        ? null
        : HostDetail(
            host: host,
            credential: repo.credentials[host.id],
            jumps: [
              for (final id in host.jumpIds)
                repo.hosts.where((jump) => jump.id == id).firstOrNull,
            ].whereType<Host>().toList(),
            onConnect: () => widget.onConnect(host),
            onEdit: () => unawaited(edit(host)),
            menuBuilder: widget.menuBuilder,
            status: widget.probeBuilder?.call(host),
            onBack: _backFromDetail,
          );

    final overview = HostOverview(
      key: _overviewKey,
      hosts: repo.hosts,
      groupPaths: repo.hostGroups,
      onBulkEdit: (ids) => showHostBulkDialog(context, repo, ids),
      onDefaults: (group) async {
        await showHostDefaultsDialog(context, repo, group);
      },
      onCreateGroup: (parent) => _manageGroup(parent: parent),
      onEditGroup: (path) => _manageGroup(path: path),
      selectedId: _selectedHostId,
      onSelect: _inspect,
      inlineDetail: inlineDetail,
      onInspect: _inspect,
      onOpen: widget.onConnect,
      authSummaryBuilder: (host) =>
          hostAuthenticationSummary(context, host, repo.credentials[host.id]),
      onCreate: () => unawaited(edit()),
      onImport: widget.onImport,
      menuBuilder: widget.menuBuilder,
      probeBuilder: widget.probeBuilder,
      onTarget: widget.onTarget,
      onLocal: widget.onLocal,
      onSerial: widget.onSerial,
    );

    if (detailSideBySide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: overview),
          if (detail != null) ...[
            VerticalDivider(
              width: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            SizedBox(width: 304, child: detail),
          ],
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: editing != null,
          child: Offstage(offstage: editing != null, child: overview),
        ),
        if (detail != null) Positioned.fill(child: detail),
      ],
    );
  }
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({required this.section, required this.onOpenNavigation});
  final LibrarySection section;
  final VoidCallback onOpenNavigation;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: SalpTokens.space1),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('library-nav-button'),
            tooltip: context.l10n.workspaceNavigationMenu,
            onPressed: onOpenNavigation,
            icon: const Icon(Icons.menu),
          ),
          const SizedBox(width: SalpTokens.space1),
          Icon(section.icon, size: 20, color: colors.primary),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Text(
              section.label(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
  }
}
