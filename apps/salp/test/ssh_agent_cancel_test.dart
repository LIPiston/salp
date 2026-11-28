import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/ssh_agent.dart';

void main() {
  test(
    'closing a connecting tab aborts an unresponsive local agent read',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'salp-agent-cancel-',
      );
      final path = '${directory.path}/agent.sock';
      final server = await ServerSocket.bind(
        InternetAddress(path, type: InternetAddressType.unix),
        0,
      );
      final requested = Completer<void>();
      final peers = <Socket>[];
      final listener = server.listen((socket) {
        peers.add(socket);
        socket.listen((_) {
          if (!requested.isCompleted) requested.complete();
        });
      });
      final session = TerminalSession('connecting');
      final generation = session.input.generation;
      final pending = DesktopSshAgent(path, () {
        if (session.closed || session.input.generation != generation) {
          throw StateError('cancelled');
        }
      }).identities();
      final checked = expectLater(
        pending.timeout(const Duration(seconds: 1)),
        throwsStateError,
      );
      try {
        await requested.future.timeout(const Duration(seconds: 1));
        await session.close();
        await checked;
      } finally {
        for (final socket in peers) {
          socket.destroy();
        }
        await listener.cancel();
        await server.close();
        await directory.delete(recursive: true);
      }
    },
    skip: Platform.isWindows || Platform.isAndroid,
  );
}
