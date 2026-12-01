import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/host.dart';
import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'forwarding_page.dart';
import 'host_overview.dart';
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
/// drawer. Settings and lock stay at the bottom and never open a workspace tab
/// for a resource.
class LibraryNavigation extends StatelessWidget {
  const LibraryNavigation({
    super.key,
    required this.section,
    required this.onSection,
    required this.onSettings,
    this.onLock,
    this.extended = true,
    this.collapsible = false,
    this.onToggle,
  });

  final LibrarySection section;
  final ValueChanged<LibrarySection> onSection;
  final VoidCallback onSettings;
  final VoidCallback? onLock;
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
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: SalpTokens.space1,
              vertical: SalpTokens.space1,
            ),
            child: Column(
              children: [
                _NavItem(
                  key: const Key('library-nav-settings'),
                  icon: Icons.settings_outlined,
                  label: l10n.workspaceSettings,
                  selected: false,
                  extended: extended,
                  onTap: onSettings,
                ),
                _NavItem(
                  key: const Key('library-nav-lock'),
                  icon: Icons.lock_outline,
                  label: onLock == null
                      ? l10n.workspaceLockUnavailable
                      : l10n.workspaceLock,
                  selected: false,
                  extended: extended,
                  onTap: onLock,
                ),
              ],
            ),
          ),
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
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool extended;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Row(
      children: [
        SizedBox(width: extended ? SalpTokens.space4 : SalpTokens.space3),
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
              ),
            ),
          ),
        ],
      ],
    );
    return Tooltip(
      message: label,
      child: Semantics(
        selected: selected,
        button: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Material(
            color: selected ? colors.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(height: 40, child: content),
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
    required this.onSettings,
    this.onLock,
    required this.onConnect,
    required this.menuBuilder,
    required this.onSaved,
    required this.onImport,
    required this.onOpenNavigation,
    this.sessions = const [],
    this.scriptTargets = const [],
    this.probeBuilder,
  });

  final Repository repository;
  final LibrarySection section;
  final ValueChanged<LibrarySection> onSectionChanged;
  final VoidCallback onSettings;
  final VoidCallback? onLock;
  final ValueChanged<Host> onConnect;
  final Widget Function(Host) menuBuilder;
  final ValueChanged<Host> onSaved;
  final VoidCallback onImport;
  final VoidCallback onOpenNavigation;
  final List<TerminalSession> sessions;
  final List<ScriptTarget> scriptTargets;
  final Widget Function(Host)? probeBuilder;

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
  String? _selectedHostId;
  _HostEdit? _edit;
  bool _navExpanded = false;

  Repository get repo => widget.repository;

  bool get hasDetail => _edit != null || _selectedHostId != null;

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
      setState(() => _selectedHostId = null);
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
      _edit = null;
    });
    widget.onSaved(host);
    if (connect) widget.onConnect(host);
  }

  void _select(Host host) => setState(() => _selectedHostId = host.id);

  void _backFromDetail() => setState(() => _selectedHostId = null);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final showNavigation = totalWidth >= 760;
        final extended = totalWidth >= 1100 || _navExpanded;
        final navWidth = showNavigation ? (extended ? 184.0 : 80.0) : 0.0;
        final contentWidth = totalWidth - navWidth;
        final detailSideBySide = contentWidth - 304 >= 400;
        // On narrow layouts the host detail/editor fills the content area and
        // provides its own back/title bar, so the library header would only
        // duplicate it. The overview and side-by-side layouts keep the header.
        final detailOwnsHeader =
            !showNavigation &&
            !detailSideBySide &&
            widget.section == LibrarySection.hosts &&
            (_edit != null || selectedHost != null);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showNavigation) ...[
              SizedBox(
                width: navWidth,
                child: LibraryNavigation(
                  section: widget.section,
                  onSection: widget.onSectionChanged,
                  onSettings: widget.onSettings,
                  onLock: widget.onLock,
                  extended: extended,
                  collapsible: totalWidth >= 760 && totalWidth < 1100,
                  onToggle: () => setState(() => _navExpanded = !_navExpanded),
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
      onEdit: (host) => edit(host),
    ),
    LibrarySection.tunnels => ForwardingPage(
      repository: repo,
      sessions: widget.sessions,
      onConnectHosts: () => widget.onSectionChanged(LibrarySection.hosts),
    ),
    LibrarySection.scripts => ScriptsPanel(
      repository: repo,
      targets: widget.scriptTargets,
    ),
    LibrarySection.knownHosts => KnownHostsPage(repository: repo),
    LibrarySection.logs => LogsPanel(repository: repo),
  };

  Widget _hostsContent(bool detailSideBySide) {
    final host = selectedHost;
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
        : host == null
        ? _EmptyDetail(detailSideBySide: detailSideBySide)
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
            onBack: detailSideBySide ? null : _backFromDetail,
          );

    final overview = HostOverview(
      key: const Key('host-overview-view'),
      hosts: repo.hosts,
      selectedId: _selectedHostId,
      onSelect: _select,
      onOpen: widget.onConnect,
      onCreate: () => unawaited(edit()),
      onImport: widget.onImport,
      menuBuilder: widget.menuBuilder,
      probeBuilder: widget.probeBuilder,
    );

    if (detailSideBySide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: overview),
          VerticalDivider(
            width: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          SizedBox(width: 304, child: detail),
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: editing != null || host != null,
          child: TickerMode(
            enabled: editing == null && host == null,
            child: Offstage(
              offstage: editing != null || host != null,
              child: overview,
            ),
          ),
        ),
        if (editing != null || host != null) Positioned.fill(child: detail),
      ],
    );
  }
}

class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail({required this.detailSideBySide});
  final bool detailSideBySide;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SalpTokens.space5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.dns_outlined, size: 28, color: colors.onSurfaceVariant),
            const SizedBox(height: SalpTokens.space2),
            Text(
              context.l10n.workspaceDetailEmpty,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (!detailSideBySide) ...[
              const SizedBox(height: SalpTokens.space1),
              Text(
                context.l10n.workspaceDetailEmptyHint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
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
