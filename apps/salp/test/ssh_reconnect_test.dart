import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';

/// The listener survives each outage; both sockets carrying the current SSH
/// connection are destroyed. Reconnecting therefore uses the same endpoint.
class _TcpGate {
  late ServerSocket listener;
  late StreamSubscription<Socket> subscription;
  final sockets = <Socket>[];
  int accepted = 0;

  Future<void> start(int targetPort) async {
    listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    subscription = listener.listen((local) async {
      sockets.add(local);
      final remote = await Socket.connect('127.0.0.1', targetPort);
      sockets.add(remote);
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
    });
  }

  void disconnect() {
    for (final socket in sockets) {
      socket.destroy();
    }
    sockets.clear();
  }

  Future<void> close() async {
    disconnect();
    await subscription.cancel();
    await listener.close();
  }
}

Future<void> _waitUntil(bool Function() ready, String description) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!ready() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ready(), true, reason: description);
}

String _quote(String text) => "'${text.replaceAll("'", "'\"'\"'")}'";

String _command(String suffix, File marker) =>
    "printf '%s%s\\n' 'SALP_RECONNECT_' '$suffix' > ${_quote(marker.path)}; "
    'cat ${_quote(marker.path)}\n';

void main() {
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  test(
    '20 real SSH outages reconnect with fresh sessions and reject old input and approvals',
    () async {
      final config = jsonDecode(
        await File('$fixture/public.json').readAsString(),
      ) as Map<String, dynamic>;
      final gate = _TcpGate();
      await gate.start(config['port'] as int);
      final directory = await Directory('$fixture/reconnect-repository')
          .create();
      final repo = Repository(directory, Uint8List(32));
      final host = Host(
        id: 'reconnect-target',
        name: 'loopback reconnect fixture',
        address: '127.0.0.1',
        port: gate.listener.port,
        username: config['username'] as String,
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      final agent = McpAgent.create('reconnect fixture', [host.id]);
      repo.mcpAgents.add(agent.toJson());
      final sessions = <TerminalSession>[];
      final ids = <String>{};
      Completer<bool>? heldDecision;
      Completer<McpApproval>? approvalRequested;
      var hostPrompts = 0;
      var authPrompts = 0;
      final server = McpServer(
        repo,
        approve: (approval) async {
          if (approval.operation == 'terminal_write' && heldDecision != null) {
            approvalRequested!.complete(approval);
            return heldDecision.future;
          }
          return true;
        },
        openSession: (target, title, authorize) async {
          final session = TerminalSession(title, host: target);
          sessions.add(session);
          await session.openSsh(
            repo,
            (_, _, _, _) async {
              hostPrompts++;
              return false;
            },
            (_) async {
              authPrompts++;
              return null;
            },
            authorize: authorize,
          );
          return session;
        },
      );
      final http = HttpClient();
      var requestId = 0;
      Future<Map<String, dynamic>> call(
        String tool,
        Map<String, dynamic> args,
      ) async {
        final request = await http.postUrl(Uri.parse(server.url));
        request.headers.set('authorization', 'Bearer ${agent.token}');
        request.write(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': ++requestId,
            'method': 'tools/call',
            'params': {'name': tool, 'arguments': args},
          }),
        );
        final response = await request.close().timeout(
          const Duration(seconds: 15),
        );
        final body = jsonDecode(
          await utf8.decoder.bind(response).join(),
        ) as Map<String, dynamic>;
        if (body['error'] != null) return body;
        return jsonDecode(
          ((body['result'] as Map)['content'] as List).single['text'] as String,
        ) as Map<String, dynamic>;
      }

      Future<String> open() async {
        final opened = await call('terminal_open', {'hostId': host.id});
        expect(opened['error'], isNull, reason: '$opened');
        expect(opened['status'], isNotEmpty, reason: '$opened');
        final id = opened['sessionId'] as String;
        expect(
          ids.add(id),
          true,
          reason: 'each reconnect needs a fresh context',
        );
        expect(sessions.last.connected, true, reason: sessions.last.error);
        return id;
      }

      Future<void> executeMarker(TerminalSession session, int round) async {
        final suffix = 'ROUND_${round.toString().padLeft(2, '0')}';
        final marker = File('$fixture/executed-round-$round');
        final command = _command(suffix, marker);
        final expected = 'SALP_RECONNECT_$suffix';
        expect(
          command,
          isNot(contains(expected)),
          reason: 'terminal echo must not satisfy the execution check',
        );
        await session.send(command);
        await _waitUntil(
          () => session.terminal.buffer.getText().contains(expected),
          'real shell marker for round $round',
        );
        expect(await marker.readAsString(), '$expected\n');
      }

      try {
        await server.start(port: 0);
        var currentId = await open();
        await executeMarker(sessions.last, 0);
        for (var round = 1; round <= 20; round++) {
          final old = sessions.last;
          final oldInput = old.input;
          final oldGeneration = oldInput.generation;
          final oldId = currentId;
          final approvalMarker = File('$fixture/forbidden-approval-$round');
          final inputMarker = File('$fixture/forbidden-input-$round');
          final stalePayload = Uint8List.fromList(
            utf8.encode(_command('FORBIDDEN_APPROVAL_$round', approvalMarker)),
          );
          final decision = heldDecision = Completer<bool>();
          approvalRequested = Completer<McpApproval>();
          final staleWrite = call('terminal_write', {
            'sessionId': oldId,
            'base64': base64.encode(stalePayload),
          });
          try {
            final approval = await approvalRequested.future.timeout(
              const Duration(seconds: 5),
            );
            expect(approval.sessionId, oldId);
            expect(approval.bytes, stalePayload);
            heldDecision = null;
            expect(gate.sockets, hasLength(2));
            gate.disconnect();
            await _waitUntil(
              () =>
                  !old.connected &&
                  old.phase == TerminalConnectionPhase.disconnected,
              'round $round must observe the actual broken SSH transport',
            );
            expect(
              (await call('terminal_close', {'sessionId': oldId}))['closed'],
              true,
            );
            expect(old.closed, true);
            expect(oldInput.generation, greaterThan(oldGeneration));

            currentId = await open();
            final fresh = sessions.last;
            expect(identical(fresh, old), false);
            expect(identical(fresh.input, oldInput), false);
            expect(currentId, isNot(oldId));
            final staleInput = Uint8List.fromList(
              utf8.encode(_command('FORBIDDEN_INPUT_$round', inputMarker)),
            );
            await expectLater(
              oldInput.send(staleInput, oldGeneration),
              throwsStateError,
            );
            oldInput.unlock();
            await expectLater(
              oldInput.send(staleInput, oldInput.generation),
              throwsStateError,
            );
            decision.complete(true);
            final rejected = await staleWrite;
            expect(
              (rejected['error'] as Map?)?['message'],
              contains(appStrings.mcpErrorSessionChanged),
            );
            final oldIdWrite = await call('terminal_write', {
              'sessionId': oldId,
              'base64': base64.encode(stalePayload),
            });
            expect(oldIdWrite['error'], isNotNull);

            await executeMarker(fresh, round);
            expect(await approvalMarker.exists(), false);
            expect(await inputMarker.exists(), false);
            expect(
              fresh.terminal.buffer.getText(),
              isNot(contains('FORBIDDEN')),
            );
            expect(old.connected, false);
            expect(old.phase, TerminalConnectionPhase.closed);
            // Keep per-round proof in the verify_ssh output, not only the final
            // Flutter test count for this single continuous stress scenario.
            // ignore: avoid_print
            print(
              'SSH reconnect $round/20: disconnected, fresh shell marker, '
              'old InputGate and pending approval rejected',
            );
          } finally {
            heldDecision = null;
            if (!decision.isCompleted) decision.complete(false);
            await staleWrite;
          }
        }
        expect(gate.accepted, 21);
        expect(sessions, hasLength(21));
        expect(ids, hasLength(21));
        expect(hostPrompts, 0, reason: 'all 21 connections use the pinned key');
        expect(
          authPrompts,
          0,
          reason: 'all 21 connections use the fixture key',
        );
      } finally {
        http.close(force: true);
        await server.close();
        await gate.close();
        for (final session in sessions.where((session) => !session.closed)) {
          await session.close();
        }
      }
      expect(gate.sockets, isEmpty);
      expect(sessions.every((session) => session.closed), true);
    },
    skip: fixture == null || Platform.isWindows || Platform.isAndroid
        ? 'Run tool/verify_ssh.py test/ssh_reconnect_test.dart on desktop POSIX'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
