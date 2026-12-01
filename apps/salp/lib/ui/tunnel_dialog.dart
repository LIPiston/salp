import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/tunnels.dart';
import '../l10n/localization.dart';

enum _TunnelError { sessionRequired, invalidPorts, sessionLost, createFailed }

/// Single tunnel-creation form shared by the session dialog and the global
/// forwarding resource page. It never creates or retargets an SSH session:
/// [session] is the exact live session captured by the caller.
class TunnelCreator extends StatefulWidget {
  const TunnelCreator({super.key, required this.session, this.onCreated});

  final TerminalSession? session;
  final ValueChanged<Tunnel>? onCreated;

  @override
  State<TunnelCreator> createState() => _TunnelCreatorState();
}

class _TunnelCreatorState extends State<TunnelCreator> {
  String type = 'local';
  final listen = TextEditingController(text: '8080'),
      host = TextEditingController(text: '127.0.0.1'),
      port = TextEditingController(text: '80');
  bool busy = false;
  _TunnelError? error;

  @override
  void dispose() {
    listen.dispose();
    host.dispose();
    port.dispose();
    super.dispose();
  }

  Future<void> create() async {
    final session = widget.session;
    if (session == null ||
        session.closed ||
        !session.connected ||
        session.ssh == null) {
      setState(() => error = _TunnelError.sessionRequired);
      return;
    }
    final lp = int.tryParse(listen.text.trim());
    final target = host.text.trim();
    final rp = int.tryParse(port.text.trim());
    if (lp == null ||
        lp < 0 ||
        lp > 65535 ||
        (type != 'dynamic' &&
            (target.isEmpty || rp == null || rp < 1 || rp > 65535))) {
      setState(() => error = _TunnelError.invalidPorts);
      return;
    }
    final client = session.ssh!.client;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final tunnel = await switch (type) {
        'local' => Tunnel.local(client, lp, target, rp!),
        'remote' => Tunnel.remote(client, lp, target, rp!),
        _ => Tunnel.dynamic(client, lp),
      };
      if (!mounted) {
        await tunnel.close();
        return;
      }
      // The form may have been open while the session disconnected, closed or
      // reconnected. Never attach a tunnel to a session generation that is no
      // longer the one the user chose.
      if (session.closed ||
          !session.connected ||
          session.ssh == null ||
          !identical(session.ssh!.client, client)) {
        await tunnel.close();
        if (mounted) setState(() => error = _TunnelError.sessionLost);
        return;
      }
      session.tunnels.add(tunnel);
      widget.onCreated?.call(tunnel);
      if (mounted) setState(() => error = null);
    } catch (_) {
      if (mounted) setState(() => error = _TunnelError.createFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _errorText(AppLocalizations l10n) => switch (error!) {
    _TunnelError.sessionRequired => l10n.toolsForwardingNoSessionError,
    _TunnelError.invalidPorts => l10n.toolsForwardingPortError,
    _TunnelError.sessionLost => l10n.toolsForwardingSessionLost,
    _TunnelError.createFailed => l10n.toolsForwardingCreateFailed,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: 'local',
              label: Text(l10n.toolsForwardingLocal),
            ),
            ButtonSegment(
              value: 'remote',
              label: Text(l10n.toolsForwardingRemote),
            ),
            ButtonSegment(
              value: 'dynamic',
              label: Text(l10n.toolsForwardingDynamic),
            ),
          ],
          selected: {type},
          onSelectionChanged: busy
              ? null
              : (value) => setState(() {
                  type = value.first;
                  error = null;
                }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: listen,
          enabled: !busy,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.toolsForwardingListenLabel,
          ),
        ),
        if (type != 'dynamic') ...[
          const SizedBox(height: 12),
          TextField(
            controller: host,
            enabled: !busy,
            decoration: InputDecoration(
              labelText: l10n.toolsForwardingTargetHost,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: port,
            enabled: !busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.toolsForwardingTargetPort,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          type == 'dynamic'
              ? l10n.toolsForwardingDynamicNote
              : l10n.toolsForwardingRouteNote,
          style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            _errorText(l10n),
            key: const Key('tunnel-form-error'),
            style: text.bodySmall?.copyWith(color: colors.error),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: busy ? null : create,
          icon: const Icon(Icons.add, size: 18),
          label: Text(
            busy ? l10n.toolsForwardingCreating : l10n.toolsForwardingCreate,
          ),
        ),
      ],
    );
  }
}

class TunnelDialog extends StatefulWidget {
  const TunnelDialog({super.key, required this.session});
  final TerminalSession session;
  @override
  State<TunnelDialog> createState() => _TunnelDialogState();
}

class _TunnelDialogState extends State<TunnelDialog> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tunnels = widget.session.tunnels.where((t) => t.active).toList();
    return AlertDialog(
      title: Text(l10n.toolsForwardingDialogTitle),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TunnelCreator(
                session: widget.session,
                onCreated: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: port,
                decoration: const InputDecoration(labelText: '目标端口'),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.toolsForwardingDialogNote,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              if (tunnels.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(l10n.toolsForwardingDialogEmpty),
                )
              else
                for (final tunnel in tunnels)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tunnel.description),
                    trailing: IconButton(
                      tooltip: l10n.toolsForwardingCloseTooltip,
                      onPressed: () async {
                        await tunnel.close();
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.toolsClose),
        ),
      ],
    );
  }
}
