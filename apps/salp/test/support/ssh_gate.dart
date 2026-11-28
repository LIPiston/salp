import 'dart:async';
import 'dart:io';

/// A disposable loopback proxy. Closing its current sockets simulates an
/// outage while preserving the endpoint for a fresh connection.
class SshGate {
  late ServerSocket listener;
  late StreamSubscription<Socket> subscription;
  final _sockets = <Socket>[];
  int accepted = 0;
  bool rejectConnections = false;
  Future<void>? beforeForward;
  bool _closed = false;

  Future<void> start(int targetPort) async {
    listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    subscription = listener.listen((local) async {
      if (rejectConnections) {
        local.destroy();
        return;
      }
      _sockets.add(local);
      try {
        await beforeForward;
        final remote = await Socket.connect('127.0.0.1', targetPort);
        if (_closed || !_sockets.contains(local)) {
          local.destroy();
          remote.destroy();
          return;
        }
        _sockets.add(remote);
        accepted++;
        local.listen(
          remote.add,
          onDone: remote.destroy,
          onError: (Object _) => remote.destroy(),
        );
        remote.listen(
          local.add,
          onDone: local.destroy,
          onError: (Object _) => local.destroy(),
        );
      } catch (_) {
        local.destroy();
      }
    });
  }

  void disconnect() {
    for (final socket in _sockets) {
      socket.destroy();
    }
    _sockets.clear();
  }

  Future<void> close() async {
    _closed = true;
    disconnect();
    await subscription.cancel();
    await listener.close();
  }
}
