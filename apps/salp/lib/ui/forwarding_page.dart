import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/host.dart';
import '../core/repository.dart';
import '../core/tunnels.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'tunnel_dialog.dart';
import 'forwarding_rules_page.dart';

/// Saved forwarding rules, with the existing live-session tools kept separate.
class ForwardingPage extends StatefulWidget {
  const ForwardingPage({
    super.key,
    required this.repository,
    required this.sessions,
    this.onConnectHosts,
    this.onConnectHost,
  });

  final Repository repository;
  final List<TerminalSession> sessions;

  /// Navigate to hosts when no SSH session is available to originate from.
  final VoidCallback? onConnectHosts;
  final Future<TerminalSession?> Function(Host)? onConnectHost;

  @override
  State<ForwardingPage> createState() => _ForwardingPageState();
}

class _ForwardingPageState extends State<ForwardingPage> {
  TerminalSession? selected;
  final _sessionListeners = <TerminalSession>{};
  final _tunnelListeners = <Tunnel>{};

  List<TerminalSession> get _eligible {
    final seen = <TerminalSession>{};
    return [
      for (final session in widget.sessions)
        if (_canOriginate(session) && seen.add(session)) session,
    ];
  }

  bool _canOriginate(TerminalSession session) =>
      !session.closed &&
      session.connected &&
      session.ssh != null &&
      session.host?.protocol == Protocol.ssh;

  @override
  void initState() {
    super.initState();
    _bindListeners();
  }

  @override
  void didUpdateWidget(ForwardingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bindListeners();
    final current = selected;
    if (current != null && !_eligible.contains(current)) {
      selected = null;
    }
  }

  @override
  void dispose() {
    for (final session in _sessionListeners) {
      session.removeListener(_sessionChanged);
    }
    for (final tunnel in _tunnelListeners) {
      tunnel.removeListener(_tunnelChanged);
    }
    _sessionListeners.clear();
    _tunnelListeners.clear();
    super.dispose();
  }

  void _bindListeners() {
    for (final session in widget.sessions) {
      if (_sessionListeners.add(session)) {
        session.addListener(_sessionChanged);
      }
    }
    final keep = widget.sessions.toSet();
    for (final session in _sessionListeners.toList()) {
      if (!keep.contains(session)) {
        session.removeListener(_sessionChanged);
        _sessionListeners.remove(session);
      }
    }
    _bindTunnels();
  }

  void _bindTunnels() {
    final active = <Tunnel>{
      for (final session in widget.sessions)
        for (final tunnel in session.tunnels)
          if (tunnel.active) tunnel,
    };
    for (final tunnel in active) {
      if (_tunnelListeners.add(tunnel)) tunnel.addListener(_tunnelChanged);
    }
    for (final tunnel in _tunnelListeners.toList()) {
      if (!active.contains(tunnel)) {
        tunnel.removeListener(_tunnelChanged);
        _tunnelListeners.remove(tunnel);
      }
    }
  }

  void _sessionChanged() {
    if (!mounted) return;
    _bindTunnels();
    final current = selected;
    if (current != null && !_eligible.contains(current)) selected = null;
    setState(() {});
  }

  void _tunnelChanged() {
    if (!mounted) return;
    _bindTunnels();
    setState(() {});
  }

  void _created(Tunnel _) {
    _bindTunnels();
    setState(() {});
  }

  void _select(TerminalSession? session) {
    setState(() => selected = session);
  }

  List<({TerminalSession session, Tunnel tunnel})> get _running {
    final seen = <Tunnel>{};
    return [
      for (final session in widget.sessions)
        for (final tunnel in session.tunnels)
          if (tunnel.active && seen.add(tunnel))
            (session: session, tunnel: tunnel),
    ];
  }

  @override
  Widget build(BuildContext context) => ForwardingRulesPage(
    repository: widget.repository,
    sessions: widget.sessions,
    onConnectHost: widget.onConnectHost,
    live: Builder(builder: _buildLive),
  );

  Widget _buildLive(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final eligible = _eligible;
    final running = _running;

    Widget card({required Key key, required Widget child}) => Card(
      key: key,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusPanel),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(SalpTokens.space4),
        child: child,
      ),
    );

    final empty = card(
      key: const Key('forwarding-empty'),
      child: Column(
        children: [
          Icon(Icons.route_outlined, size: 32, color: colors.onSurfaceVariant),
          const SizedBox(height: SalpTokens.space3),
          Text(
            l10n.toolsForwardingEmptyTitle,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: SalpTokens.space2),
          Text(
            l10n.toolsForwardingEmptyBody,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (widget.onConnectHosts != null) ...[
            const SizedBox(height: SalpTokens.space4),
            FilledButton.tonalIcon(
              onPressed: widget.onConnectHosts,
              icon: const Icon(Icons.dns_outlined, size: 18),
              label: Text(l10n.toolsForwardingGoHosts),
            ),
          ],
        ],
      ),
    );

    final creator = card(
      key: const Key('forwarding-creator'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.dns_outlined, color: colors.primary, size: 20),
              const SizedBox(width: SalpTokens.space2),
              Expanded(
                child: Text(
                  l10n.toolsForwardingCreatorTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: SalpTokens.space1),
          Text(
            l10n.toolsForwardingCreatorNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SalpTokens.space3),
          DropdownButtonFormField<TerminalSession>(
            // Re-key on the selected object so a session leaving the eligible
            // list cannot leave a value that is absent from the items.
            key: ValueKey(('forwarding-session', selected)),
            initialValue: selected,
            decoration: InputDecoration(
              labelText: l10n.toolsForwardingCreatorTitle,
            ),
            hint: Text(l10n.toolsForwardingSessionHint),
            items: [
              for (final session in eligible)
                DropdownMenuItem(
                  value: session,
                  child: Text(
                    l10n.toolsForwardingSessionItem(session.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => _select(value),
          ),
          const SizedBox(height: SalpTokens.space4),
          TunnelCreator(
            key: ValueKey(('forwarding-creator', selected)),
            session: selected,
            onCreated: _created,
          ),
        ],
      ),
    );

    final live = card(
      key: const Key('forwarding-running'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.toolsForwardingRunning,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                l10n.toolsForwardingRunningCount(running.length),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: SalpTokens.space1),
          Text(
            l10n.toolsForwardingRunningNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (running.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: SalpTokens.space3),
              child: Text(
                l10n.toolsForwardingRunningEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final row in running)
              _RunningTunnelTile(
                session: row.session,
                tunnel: row.tunnel,
                connected: _canOriginate(row.session),
                onClose: () async {
                  await row.tunnel.close();
                  if (mounted) setState(() {});
                },
              ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 640;
        return ListView(
          key: const Key('forwarding-page'),
          padding: EdgeInsets.fromLTRB(
            compact ? SalpTokens.space4 : SalpTokens.space6,
            SalpTokens.space5,
            compact ? SalpTokens.space4 : SalpTokens.space6,
            SalpTokens.space6,
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.toolsForwardingTitle,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: SalpTokens.space1),
                      Text(
                        l10n.toolsForwardingDescription,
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
                    borderRadius: BorderRadius.circular(SalpTokens.radiusBadge),
                  ),
                  child: Text(
                    l10n.toolsForwardingSummary(
                      eligible.length,
                      running.length,
                    ),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: SalpTokens.space4),
            if (eligible.isEmpty)
              empty
            else ...[
              creator,
              const SizedBox(height: SalpTokens.space4),
              live,
            ],
            if (eligible.isEmpty && running.isNotEmpty) ...[
              const SizedBox(height: SalpTokens.space4),
              live,
            ],
          ],
        );
      },
    );
  }
}

class _RunningTunnelTile extends StatelessWidget {
  const _RunningTunnelTile({
    required this.session,
    required this.tunnel,
    required this.connected,
    required this.onClose,
  });

  final TerminalSession session;
  final Tunnel tunnel;
  final bool connected;
  final Future<void> Function() onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l10n = context.l10n;
    return Container(
      margin: const EdgeInsets.only(top: SalpTokens.space2),
      padding: const EdgeInsets.symmetric(
        horizontal: SalpTokens.space3,
        vertical: SalpTokens.space2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.route_outlined, size: 20, color: colors.primary),
          const SizedBox(width: SalpTokens.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tunnel.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(
                    fontFamily: SalpTokens.monoFontFamily,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.toolsForwardingSource(
                    session.title,
                    connected
                        ? l10n.toolsForwardingConnected
                        : l10n.toolsForwardingSessionEnded,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: l10n.toolsForwardingCloseTooltip,
            child: IconButton(
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 18),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(SalpTokens.controlTouch),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
