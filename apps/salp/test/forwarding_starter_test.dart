import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/forwarding_rule.dart';
import 'package:salp/core/forwarding_starter.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/tunnels.dart';

void main() {
  test('a failed synchronous stop can be retried', () async {
    var attempts = 0;
    final tunnel = Tunnel(
      kind: TunnelKind.remote,
      stop: () {
        if (++attempts == 1) throw const SocketException('lost transport');
        return Future.value();
      },
    );
    await expectLater(tunnel.close(), throwsA(isA<SocketException>()));
    expect(tunnel.active, true);
    await tunnel.close();
    expect(tunnel.active, false);
    expect(attempts, 2);
  });
  const rule = ForwardingRule(
    id: 'rule',
    name: 'HTTP',
    hostId: 'ssh',
    kind: TunnelKind.local,
    listenPort: 0,
    target: '127.0.0.1',
    targetPort: 80,
  );
  late Directory dir;
  late Repository repo;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('salp-forwarding-start-');
    repo = Repository(dir, Uint8List(32));
    await repo.upsert(
      Host(id: 'ssh', name: 'SSH', address: 'example.test'),
      const Credential(),
    );
    await repo.saveForwardingRule(rule, repo.epoch);
  });
  tearDown(() async => dir.delete(recursive: true));

  test('deleted rule never asks for a connection', () async {
    await repo.removeForwardingRule(rule.id, repo.epoch);
    var connections = 0;
    await expectLater(
      ForwardingStarter().start(repo, rule, (_) async {
        connections++;
        return null;
      }),
      throwsStateError,
    );
    expect(connections, 0);
  });
  test('rule edits during connection invalidate the pending start', () async {
    final gate = Completer<TerminalSession?>();
    final pending = ForwardingStarter().start(repo, rule, (_) => gate.future);
    await repo.saveForwardingRule(
      const ForwardingRule(
        id: 'rule',
        name: 'Changed',
        hostId: 'ssh',
        kind: TunnelKind.dynamic,
        listenPort: 1080,
      ),
      repo.epoch,
    );
    final assertion = expectLater(
      pending,
      throwsA(
        isA<StateError>().having(
          (e) => e.toString(),
          'stale rule',
          contains('规则发生'),
        ),
      ),
    );
    gate.complete(null);
    await assertion;
  });
  test(
    'duplicate clicks do not make two connections; lock cancels pending start',
    () async {
      final gate = Completer<TerminalSession?>();
      final starter = ForwardingStarter();
      var connections = 0;
      Future<TerminalSession?> connect(Host _) {
        connections++;
        return gate.future;
      }

      final pending = starter.start(repo, rule, connect);
      await expectLater(starter.start(repo, rule, connect), throwsStateError);
      expect(connections, 1);
      repo.locked = true;
      repo.epoch++;
      final assertion = expectLater(pending, throwsStateError);
      gate.complete(null);
      await assertion;
    },
  );
  test(
    'simultaneous stop and session cleanup closes a tunnel only once',
    () async {
      var stops = 0;
      final gate = Completer<void>();
      final tunnel = Tunnel(
        kind: TunnelKind.local,
        stop: () {
          stops++;
          return gate.future;
        },
      );
      final first = tunnel.close();
      final second = tunnel.close();
      gate.complete();
      await Future.wait([first, second]);
      await tunnel.close();
      expect(stops, 1);
      expect(tunnel.active, false);
    },
  );
}
