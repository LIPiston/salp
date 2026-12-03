import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/core/vnc.dart';

// Run alone with tool/verify_ssh.py: the spy temporarily fronts that fixture's
// disposable agent socket, forwarding every request to the actual ssh-agent.
class _AgentSpy {
  _AgentSpy(this.path);
  final String path;
  late ServerSocket server;
  late StreamSubscription<Socket> subscription;
  final sockets = <Socket>[];
  int signs = 0;

  Future<void> start() async {
    await File(path).rename('$path.upstream');
    server = await ServerSocket.bind(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    );
    subscription = server.listen((local) async {
      sockets.add(local);
      final remote = await Socket.connect(
        InternetAddress('$path.upstream', type: InternetAddressType.unix),
        0,
      );
      sockets.add(remote);
      final prefix = <int>[];
      var counted = false;
      local.listen(
        (bytes) {
          if (!counted) {
            prefix.addAll(bytes);
            if (prefix.length >= 5) {
              counted = true;
              if (prefix[4] == 13) signs++;
            }
          }
          remote.add(bytes);
        },
        onDone: remote.destroy,
        onError: (_) => remote.destroy(),
      );
      remote.listen(
        local.add,
        onDone: local.destroy,
        onError: (_) => local.destroy(),
      );
    });
  }

  Future<void> close() async {
    for (final socket in sockets) {
      socket.destroy();
    }
    await subscription.cancel();
    await server.close();
    if (await File(path).exists()) await File(path).delete();
    await File('$path.upstream').rename(path);
  }
}

class _HandshakeGate {
  final accepted = Completer<void>();
  final release = Completer<void>();
  final sockets = <Socket>[];
  late ServerSocket server;
  late StreamSubscription<Socket> subscription;

  Future<void> start(Host target) async {
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    subscription = server.listen((local) async {
      sockets.add(local);
      accepted.complete();
      await release.future;
      final remote = await Socket.connect(target.address, target.port);
      sockets.add(remote);
      local.listen(
        remote.add,
        onDone: remote.destroy,
        onError: (_) => remote.destroy(),
      );
      remote.listen(
        local.add,
        onDone: local.destroy,
        onError: (_) => local.destroy(),
      );
    });
  }

  Future<void> close() async {
    if (!release.isCompleted) release.complete();
    for (final socket in sockets) {
      socket.destroy();
    }
    await subscription.cancel();
    await server.close();
  }
}

void main() {
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  group(
    'SSH opening authorization',
    skip: fixture == null || Platform.isWindows
        ? 'Run tool/verify_ssh.py test/ssh_connection_cancel_test.dart alone'
        : false,
    () {
      late Repository repo;
      late Host target;
      late String fingerprint;
      setUp(() async {
        final config = jsonDecode(
          await File('$fixture/public.json').readAsString(),
        ) as Map<String, dynamic>;
        repo = Repository(
          Directory('$fixture/cancel-repository'),
          Uint8List(32),
        );
        await repo.directory.create(recursive: true);
        target = Host(
          id: 'target',
          name: 'target',
          address: '127.0.0.1',
          port: config['port'] as int,
          username: config['username'] as String,
        );
        fingerprint = 'ssh-ed25519 ${config['fingerprint']}';
      });

      for (final protocol in ['ssh', 'mosh', 'sftp', 'vnc']) {
        for (final cancel in ['close', 'lock-unlock']) {
          test(
            '$protocol $cancel during connect prevents agent signing',
            () async {
              final spy = _AgentSpy(Platform.environment['SSH_AUTH_SOCK']!);
              final gate = _HandshakeGate();
              await spy.start();
              await gate.start(target);
              final jump = Host(
                id: 'jump',
                name: 'jump',
                address: '127.0.0.1',
                port: gate.server.port,
                username: target.username,
              );
              repo.hosts.add(jump);
              repo.credentials[jump.id] = const Credential(useAgent: true);
              repo.knownHosts[jump.endpoint] = fingerprint;
              final terminal = TerminalSession(protocol, host: jump);
              final files = SftpSession(jump);
              final desktop = VncSession(
                Host(
                  id: 'desktop',
                  name: 'desktop',
                  address: '127.0.0.1',
                  port: 5900,
                  protocol: Protocol.vnc,
                  jumpIds: [jump.id],
                ),
              );
              final open = switch (protocol) {
                'ssh' => terminal.openSsh(
                  repo,
                  (_, _, _, _) async => false,
                  (_) async => null,
                ),
                'mosh' => terminal.openMosh(
                  repo,
                  (_, _, _, _) async => false,
                  (_) async => null,
                ),
                'sftp' => files.open(
                  repo,
                  (_, _, _, _) async => false,
                  (_) async => null,
                ),
                _ => desktop.open(
                  repo,
                  (_, _, _, _) async => false,
                  (_) async => null,
                ),
              };
              try {
                await gate.accepted.future.timeout(const Duration(seconds: 5));
                if (cancel == 'close') {
                  switch (protocol) {
                    case 'ssh' || 'mosh':
                      await terminal.close();
                    case 'sftp':
                      await files.close();
                    default:
                      await desktop.close();
                  }
                } else {
                  final lock = switch (protocol) {
                    'ssh' || 'mosh' => terminal.setLocked,
                    'sftp' => files.setLocked,
                    _ => desktop.setLocked,
                  };
                  lock(true);
                  lock(false);
                }
                gate.release.complete();
                await open.timeout(const Duration(seconds: 5));
                expect(
                  spy.signs,
                  0,
                  reason:
                      'a cancelled tab must revoke its captured agent signer',
                );
                expect(terminal.connected, false);
                expect(files.status, isNot('已连接'));
                expect(desktop.connected, false);
              } finally {
                await terminal.close();
                await files.close();
                await desktop.close();
                await gate.close();
                await spy.close();
              }
            },
          );
        }
      }

      for (final cancel in ['close', 'lock-unlock']) {
        test('host-key prompt from before $cancel cannot save trust', () async {
          repo.hosts.add(target);
          repo.credentials[target.id] = Credential(
            privateKey: await File('$fixture/client_key').readAsString(),
          );
          final terminal = TerminalSession('prompt', host: target);
          final prompted = Completer<void>();
          final answer = Completer<bool>();
          final opening = terminal.openSsh(repo, (_, _, _, _) {
            prompted.complete();
            return answer.future;
          }, (_) async => null);
          try {
            await prompted.future.timeout(const Duration(seconds: 5));
            if (cancel == 'close') {
              await terminal.close();
            } else {
              terminal.setLocked(true);
              terminal.setLocked(false);
            }
            answer.complete(true);
            await opening.timeout(const Duration(seconds: 5));
            expect(
              repo.knownHosts,
              isEmpty,
              reason: 'stale prompt approval must not mutate stored trust',
            );
            expect(terminal.connected, false);
          } finally {
            await terminal.close();
          }
        });
      }

      for (final operation in ['shell', 'run']) {
        test('$operation rechecks authorization after waiting for channel open', () async {
          repo.hosts.add(target);
          repo.credentials[target.id] = Credential(
            privateKey: await File('$fixture/client_key').readAsString(),
          );
          repo.knownHosts[target.endpoint] = fingerprint;
          final connection = await SshConnection.connect(
            repo,
            target,
            (_, _, _, _) async => false,
            (_) async => null,
          );
          final marker = File('$fixture/cancelled-bootstrap');
          var checks = 0;
          void authorize() {
            if (++checks >= 2) throw StateError('revoked during channel open');
          }

          try {
            final pending = operation == 'shell'
                ? connection.client.shell(authorize: authorize)
                : connection.client.run(
                    "touch '${marker.path}'",
                    authorize: authorize,
                  );
            await expectLater(pending, throwsStateError);
            expect(checks, greaterThanOrEqualTo(2));
            expect(await marker.exists(), false);
          } finally {
            await connection.close();
          }
        });
      }

      for (final cancel in ['revoke', 'stop-restart']) {
        test('MCP $cancel while connecting prevents agent signing', () async {
          final spy = _AgentSpy(Platform.environment['SSH_AUTH_SOCK']!);
          final gate = _HandshakeGate();
          await spy.start();
          await gate.start(target);
          final host = Host(
            id: 'mcp-target',
            name: 'mcp-target',
            address: '127.0.0.1',
            port: gate.server.port,
            username: target.username,
          );
          repo.hosts.add(host);
          repo.credentials[host.id] = const Credential(useAgent: true);
          repo.knownHosts[host.endpoint] = fingerprint;
          repo.mcpMode = McpMode.yolo;
          final agent = McpAgent.create('fixture', [host.id]);
          repo.mcpAgents.add(agent.toJson());
          TerminalSession? terminal;
          final server = McpServer(
            repo,
            approve: (_) async => false,
            openSession: (host, title, [void Function()? authorize]) async {
              terminal = TerminalSession(title, host: host);
              await terminal!.openSsh(
                repo,
                (_, _, _, _) async => false,
                (_) async => null,
                authorize: authorize,
              );
              return terminal!;
            },
          );
          final http = HttpClient();
          try {
            await server.start(port: 0);
            final request = await http.postUrl(Uri.parse(server.url));
            request.headers.set('authorization', 'Bearer ${agent.token}');
            request.write(
              jsonEncode({
                'jsonrpc': '2.0',
                'id': 1,
                'method': 'tools/call',
                'params': {
                  'name': 'terminal_open',
                  'arguments': {'hostId': host.id},
                },
              }),
            );
            final response = request
                .close()
                .then<Object?>(
                  (response) async =>
                      jsonDecode(await utf8.decoder.bind(response).join()),
                )
                .catchError((Object error) => error);
            await gate.accepted.future.timeout(const Duration(seconds: 5));
            if (cancel == 'revoke') {
              await server.revoke(agent.id);
            } else {
              await server.close();
              await server.start(port: 0);
            }
            gate.release.complete();
            await response.timeout(const Duration(seconds: 5));
            // Stopping HTTP can finish the response before its opening callback.
            final deadline = DateTime.now().add(const Duration(seconds: 5));
            while (terminal!.phase == TerminalConnectionPhase.connecting &&
                DateTime.now().isBefore(deadline)) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
            }
            expect(
              terminal!.phase,
              isNot(TerminalConnectionPhase.connecting),
            );
            expect(
              spy.signs,
              0,
              reason: 'MCP authority must reach the pending SSH authentication',
            );
            expect(terminal!.connected, false);
          } finally {
            await terminal?.close();
            http.close(force: true);
            await server.close();
            await gate.close();
            await spy.close();
          }
        });
      }
    },
  );
}
