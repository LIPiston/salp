import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/log_policy.dart';
import 'package:salp/core/session_log.dart';
import 'package:salp/core/tunnels.dart';
import 'package:salp/l10n/localization.dart';

// Only the OS failure boundary is substituted. Encryption, record writing,
// TerminalSession, sockets, and transport subscriptions stay real.
class _Faults {
  bool write = false, flush = false, close = false;
}

final class _FaultIO extends IOOverrides {
  _FaultIO(this.faults);
  final _Faults faults;
  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return path.endsWith('.salp-log') ? _FaultFile(file, faults) : file;
  }
}

class _FaultFile implements File {
  _FaultFile(this.real, this.faults);
  final File real;
  final _Faults faults;
  @override
  String get path => real.path;
  @override
  File get absolute => real.absolute;
  @override
  Directory get parent => real.parent;
  @override
  void createSync({bool recursive = false, bool exclusive = false}) =>
      real.createSync(recursive: recursive, exclusive: exclusive);
  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) =>
      _FaultHandle(real.openSync(mode: mode), faults);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FaultHandle implements RandomAccessFile {
  _FaultHandle(this.real, this.faults);
  final RandomAccessFile real;
  final _Faults faults;
  @override
  void writeFromSync(List<int> bytes, [int start = 0, int? end]) {
    if (faults.write) {
      throw const FileSystemException('injected disk write failure');
    }
    real.writeFromSync(bytes, start, end);
  }

  @override
  Future<RandomAccessFile> flush() async {
    if (faults.flush) {
      throw const FileSystemException('injected disk flush failure');
    }
    await real.flush();
    return this;
  }

  @override
  Future<void> close() async {
    await real.close();
    if (faults.close) {
      throw const FileSystemException('injected disk close failure');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<
  ({
    TerminalSession session,
    Socket peer,
    Future<void> disconnected,
    ServerSocket server,
    StreamSubscription<Socket> listener,
  })
>
_transport() async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final accepted = Completer<Socket>();
  final listener = server.listen(accepted.complete);
  final session = TerminalSession(
    'disk-failure',
    host: Host(
      id: 'failure',
      name: 'failure',
      address: '127.0.0.1',
      port: server.port,
      protocol: Protocol.telnet,
    ),
  );
  await session.openTelnet();
  final peer = await accepted.future;
  final disconnected = peer.drain<void>();
  return (
    session: session,
    peer: peer,
    disconnected: disconnected,
    server: server,
    listener: listener,
  );
}

void main() {
  for (final phase in ['write', 'flush', 'close']) {
    test(
      'log $phase failure cannot prevent closing the real terminal transport',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'salp-close-failure-',
        );
        final connection = await _transport();
        final faults = _Faults();
        final log = await IOOverrides.runWithIOOverrides(
          () => SessionLog.start(
            dir,
            Uint8List(32),
            policy: LogPolicy(redact: true, redactRules: ['secret']),
          ),
          _FaultIO(faults),
        );
        connection.session.log = log;
        expect(log.append('sec'), true); // buffered prefix writes during close
        faults.write = phase == 'write';
        faults.flush = phase == 'flush';
        faults.close = phase == 'close';
        Object? closeError;
        try {
          try {
            await connection.session.close();
          } catch (e) {
            closeError = e;
          }
          final ended = await connection.disconnected
              .then((_) => true)
              .timeout(
                const Duration(milliseconds: 150),
                onTimeout: () => false,
              );
          expect(
            ended,
            true,
            reason: 'one close must tear down the socket despite a log failure',
          );
          expect(connection.session.connected, false);
          expect(connection.session.phase, TerminalConnectionPhase.closed);
          expect(
            connection.session.error,
            contains(appStrings.transportErrorLogCloseFailed),
          );
          expect(
            closeError,
            isNull,
            reason: 'failure is reported in session state, not an unhandled UI future',
          );
          expect(SessionLog.isActive(log.file), false);
        } finally {
          await connection.session.close();
          connection.peer.destroy();
          await connection.listener.cancel();
          await connection.server.close();
          await dir.delete(recursive: true);
        }
      },
    );
  }

  test('a failing tunnel does not skip later tunnels or terminal transport cleanup', () async {
    final connection = await _transport();
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final address = listener.address;
    final port = listener.port;
    connection.session.tunnels.add(
      Tunnel(
        kind: TunnelKind.local,
        listenPort: 1,
        target: 'failed',
        targetPort: 1,
        stop: () async => throw const SocketException('failed tunnel'),
      ),
    );
    connection.session.tunnels.add(
      Tunnel(
        kind: TunnelKind.local,
        listenPort: 2,
        target: 'listener',
        targetPort: 2,
        stop: listener.close,
      ),
    );
    try {
      try {
        await connection.session.close();
      } catch (_) {}
      expect(
        await connection.disconnected
            .then((_) => true)
            .timeout(const Duration(milliseconds: 150), onTimeout: () => false),
        true,
      );
      await expectLater(
        Socket.connect(
          address,
          port,
          timeout: const Duration(milliseconds: 100),
        ),
        throwsA(isA<SocketException>()),
      );
      expect(connection.session.connected, false);
    } finally {
      connection.session.tunnels.clear();
      await connection.session.close();
      await listener.close();
      connection.peer.destroy();
      await connection.listener.cancel();
      await connection.server.close();
    }
  });

  test('automatic log stop contains close failures while original terminal output continues', () async {
    final dir = await Directory.systemTemp.createTemp(
      'salp-auto-stop-failure-',
    );
    final uncaught = <Object>[];
    final finished = Completer<void>();
    runZonedGuarded(() async {
      final connection = await _transport();
      final faults = _Faults();
      final log = await IOOverrides.runWithIOOverrides(
        () => SessionLog.start(dir, Uint8List(32)),
        _FaultIO(faults),
      );
      connection.session.log = log;
      faults.write = true;
      faults.flush = true;
      try {
        connection.peer.add(utf8.encode('first output'));
        await connection.peer.flush();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        connection.peer.add(utf8.encode(' still connected'));
        await connection.peer.flush();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(
          connection.session.terminal.buffer.getText(),
          contains('first output still connected'),
        );
        expect(connection.session.log, isNull);
        expect(connection.session.connected, true);
        expect(
          connection.session.error,
          contains(appStrings.transportErrorLogWriteFailed),
        );
        expect(
          connection.session.error,
          isNot(contains(appStrings.transportErrorLogCloseFailed)),
          reason: 'the write failure that stopped logging must remain the reported cause',
        );
      } finally {
        await connection.session.close();
        connection.peer.destroy();
        await connection.listener.cancel();
        await connection.server.close();
        await dir.delete(recursive: true);
        finished.complete();
      }
    }, (error, stack) => uncaught.add(error));
    await finished.future;
    expect(uncaught, isEmpty);
  });
}
