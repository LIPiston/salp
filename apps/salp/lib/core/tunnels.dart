import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import '../l10n/localization.dart';

enum TunnelKind { local, remote, dynamic }

class Tunnel extends ChangeNotifier {
  Tunnel({
    required this.kind,
    this.listenPort = 0,
    this.target = '',
    this.targetPort = 0,
    this.ruleId,
    required this._stop,
  });

  final TunnelKind kind;
  final int listenPort;
  final String target;
  final int targetPort;
  final String? ruleId;
  final Future<void> Function() _stop;
  bool active = true;

  String get description => switch (kind) {
    TunnelKind.local => appStrings.transportTunnelLocal(
      '127.0.0.1:$listenPort',
      '$target:$targetPort',
    ),
    TunnelKind.remote => appStrings.transportTunnelRemote(
      '127.0.0.1:$listenPort',
      '$target:$targetPort',
    ),
    TunnelKind.dynamic => appStrings.transportTunnelDynamic('127.0.0.1:$listenPort'),
  };

  Future<void>? _closing;
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    try {
      await Future<void>.sync(_stop);
      active = false;
      notifyListeners();
    } catch (_) {
      _closing = null;
      rethrow;
    }
  }

  static Future<Tunnel> local(
    SSHClient ssh,
    int listenPort,
    String target,
    int port,
  ) async {
    final server = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      listenPort,
    );
    final sockets = <Socket>[];
    final channels = <SSHForwardChannel>[];
    final sub = server.listen((socket) async {
      sockets.add(socket);
      try {
        final channel = await ssh.forwardLocal(target, port);
        channels.add(channel);
        unawaited(
          channel.stream.cast<List<int>>().pipe(socket).catchError((_) {
            socket.destroy();
            return socket;
          }),
        );
        unawaited(
          socket.cast<List<int>>().pipe(channel.sink).catchError((_) {}),
        );
      } catch (_) {
        socket.destroy();
      }
    });
    return Tunnel(
      kind: TunnelKind.local,
      listenPort: server.port,
      target: target,
      targetPort: port,
      stop: () async {
        await sub.cancel();
        await server.close();
        for (final s in sockets) {
          s.destroy();
        }
        for (final c in channels) {
          // The local listener and sockets are already destroyed. A channel
          // close handshake may wait for a dead peer; destroy is the bounded
          // shutdown.
          c.destroy();
        }
      },
    );
  }

  static Future<Tunnel> remote(
    SSHClient ssh,
    int listenPort,
    String target,
    int port,
  ) async {
    final forward = await ssh.forwardRemote(
      host: '127.0.0.1',
      port: listenPort,
    );
    if (forward == null) {
      throw LocalizedStateError((l10n) => l10n.transportErrorRemoteForwardRejected);
    }
    final sockets = <Socket>[];
    final sub = forward.connections.listen((channel) async {
      try {
        final socket = await Socket.connect(
          target,
          port,
          timeout: const Duration(seconds: 10),
        );
        sockets.add(socket);
        unawaited(
          channel.stream.cast<List<int>>().pipe(socket).catchError((_) {
            socket.destroy();
            return socket;
          }),
        );
        unawaited(
          socket.cast<List<int>>().pipe(channel.sink).catchError((_) {}),
        );
      } catch (_) {
        await channel.close();
      }
    });
    return Tunnel(
      kind: TunnelKind.remote,
      listenPort: forward.port,
      target: target,
      targetPort: port,
      stop: () async {
        await ssh.cancelForwardRemote(forward);
        await sub.cancel();
        for (final s in sockets) {
          s.destroy();
        }
      },
    );
  }

  static Future<Tunnel> dynamic(SSHClient ssh, int port) async {
    final forward = await ssh.forwardDynamic(
      bindHost: '127.0.0.1',
      bindPort: port,
    );
    return Tunnel(
      kind: TunnelKind.dynamic,
      listenPort: forward.port,
      stop: forward.close,
    );
  }
}
