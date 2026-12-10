import 'dart:async';
import 'dart:convert';

import '../l10n/localization.dart';
import 'connection.dart';
import 'forwarding_rule.dart';
import 'host.dart';
import 'repository.dart';
import 'tunnels.dart';

/// Starts only an explicit user request; a vault reload never calls this.
class ForwardingStarter {
  final _pending = <String>{};

  Future<Tunnel> start(
    Repository repo,
    ForwardingRule rule,
    Future<TerminalSession?> Function(Host) connect, {
    void Function()? authorize,
  }) async {
    final authority = repo.epoch;
    final saved = jsonEncode(rule.toJson());
    void check() {
      repo.checkAuthority(authority);
      authorize?.call();
      if (!repo.forwardingRules.any(
        (value) => jsonEncode(value.toJson()) == saved,
      )) {
        throw LocalizedStateError((l10n) => l10n.forwardingRuleChanged);
      }
    }

    check();
    rule.validate();
    final host = repo.hosts
        .where(
          (host) => host.id == rule.hostId && host.protocol == Protocol.ssh,
        )
        .firstOrNull;
    if (host == null) {
      throw LocalizedStateError((l10n) => l10n.forwardingRuleHostMissing);
    }
    if (!_pending.add(rule.id)) {
      throw LocalizedStateError((l10n) => l10n.toolsForwardingCreating);
    }
    try {
      final session = await connect(host);
      check();
      if (session == null ||
          session.closed ||
          !session.connected ||
          session.input.locked ||
          session.ssh == null ||
          jsonEncode(session.host?.toJson()) != jsonEncode(host.toJson())) {
        throw LocalizedStateError((l10n) => l10n.toolsForwardingSessionLost);
      }
      final existing = session.tunnels
          .where((tunnel) => tunnel.active && tunnel.ruleId == rule.id)
          .firstOrNull;
      if (existing != null) return existing;
      final client = session.ssh!.client;
      final opened = await switch (rule.kind) {
        TunnelKind.local => Tunnel.local(
          client,
          rule.listenPort,
          rule.target,
          rule.targetPort,
        ),
        TunnelKind.remote => Tunnel.remote(
          client,
          rule.listenPort,
          rule.target,
          rule.targetPort,
        ),
        TunnelKind.dynamic => Tunnel.dynamic(client, rule.listenPort),
      };
      try {
        check();
        if (session.closed ||
            !session.connected ||
            session.input.locked ||
            session.ssh?.client != client ||
            !repo.hosts.any(
              (value) =>
                  jsonEncode(value.toJson()) == jsonEncode(host.toJson()),
            )) {
          throw LocalizedStateError((l10n) => l10n.toolsForwardingSessionLost);
        }
      } catch (_) {
        await opened.close();
        rethrow;
      }
      final tunnel = Tunnel(
        kind: opened.kind,
        listenPort: opened.listenPort,
        target: opened.target,
        targetPort: opened.targetPort,
        ruleId: rule.id,
        stop: opened.close,
      );
      // Session shutdown already closes its tunnels. Also stop listeners when
      // SSH ends unexpectedly, rather than leaving a stale local port bound.
      var stopping = false;
      void sessionChanged() {
        if ((!session.connected || session.closed) &&
            tunnel.active &&
            !stopping) {
          stopping = true;
          unawaited(tunnel.close().catchError((_) {}));
        }
      }

      void tunnelChanged() {
        if (!tunnel.active) {
          session.removeListener(sessionChanged);
          tunnel.removeListener(tunnelChanged);
        }
      }

      session.addListener(sessionChanged);
      tunnel.addListener(tunnelChanged);
      session.tunnels.add(tunnel);
      return tunnel;
    } finally {
      _pending.remove(rule.id);
    }
  }
}
