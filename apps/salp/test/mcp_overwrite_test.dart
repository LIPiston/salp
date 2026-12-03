import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';

void main() {
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  group(
    'explicit MCP SFTP overwrite',
    () {
      late _Fixture f;
      setUp(() async => f = await _Fixture.open(fixture!));
      tearDown(() async => await f.close());

      test(
        'default write and rename conflicts preserve both remote paths',
        () async {
          final target = await f.file('default-target', 'keep');
          final source = await f.file('default-source', 'source');
          expect(
            (await f.call('sftp_write', {
              'path': target.path,
              'base64': base64.encode([9]),
            }))['error'],
            isNotNull,
          );
          expect(
            (await f.call('sftp_rename', {
              'path': source.path,
              'destination': target.path,
            }))['error'],
            isNotNull,
          );
          expect(await target.readAsString(), 'keep');
          expect(await source.readAsString(), 'source');
          final fresh = await f.call('sftp_write', {
            'path': f.path('default-fresh'),
            'base64': '',
          });
          expect(fresh['replaced'], false);
        },
      );

      test(
        'write overwrite requires exact smart approval and reports permission',
        () async {
          final target = await f.file('write-target', 'keep');
          final args = <String, dynamic>{
            'path': target.path,
            'base64': base64.encode([0, 255]),
            'overwrite': true,
          };
          final written = await f.call('sftp_write', args);
          expect(written['error'], isNull, reason: '$written');
          expect(written['overwriteAllowed'], true);
          expect(await target.readAsBytes(), [0, 255]);
          expect(f.approvals, hasLength(1));
          expect(f.approvalArguments.single, {
            ...args,
            'sessionId': f.sessionId,
          });
          final fresh = await f.call('sftp_write', {
            'path': f.path('write-fresh'),
            'base64': '',
            'overwrite': true,
          });
          expect(fresh['overwriteAllowed'], true);
          expect(
            fresh['replaced'],
            isNot(true),
            reason: 'permission is not proof a target existed',
          );
          expect(await File(f.path('write-fresh')).exists(), true);
        },
      );

      test(
        'rename atomically replaces file or symlink without following links',
        () async {
          final source = await f.file('rename-source', 'new');
          final referent = await f.file('rename-referent', 'keep referent');
          final destination = Link(f.path('rename-destination'));
          await destination.create(referent.path);
          final args = <String, dynamic>{
            'path': source.path,
            'destination': destination.path,
            'overwrite': true,
          };
          final result = await f.call('sftp_rename', args);
          expect(result['error'], isNull, reason: '$result');
          expect(result['overwriteAllowed'], true);
          expect(await source.exists(), false);
          expect(await File(destination.path).readAsString(), 'new');
          expect(
            await FileSystemEntity.type(destination.path, followLinks: false),
            FileSystemEntityType.file,
          );
          expect(await referent.readAsString(), 'keep referent');
          expect(f.approvalArguments.single, {
            ...args,
            'sessionId': f.sessionId,
          });
          final linkSource = Link(f.path('rename-link-source'));
          await linkSource.create(referent.path);
          final old = await f.file('rename-link-target', 'old');
          expect(
            (await f.call('sftp_rename', {
              'path': linkSource.path,
              'destination': old.path,
              'overwrite': true,
            }))['error'],
            isNull,
          );
          expect(await Link(old.path).target(), referent.path);
          expect(await referent.readAsString(), 'keep referent');
        },
      );

      test(
        'overwrite rejects directories and special files without deleting them',
        () async {
          final directory = await Directory(f.path('directory-target'))
              .create();
          final keep = File('${directory.path}/keep')
            ..writeAsStringSync('keep');
          final source = await f.file('directory-source', 'source');
          expect(
            (await f.call('sftp_write', {
              'path': directory.path,
              'base64': '',
              'overwrite': true,
            }))['error'],
            isNotNull,
          );
          expect(
            (await f.call('sftp_rename', {
              'path': source.path,
              'destination': directory.path,
              'overwrite': true,
            }))['error'],
            isNotNull,
          );
          final emptySource = await Directory(f.path('directory-empty-source'))
              .create();
          final emptyTarget = await Directory(f.path('directory-empty-target'))
              .create();
          expect(
            (await f.call('sftp_rename', {
              'path': emptySource.path,
              'destination': emptyTarget.path,
              'overwrite': true,
            }))['error'],
            isNotNull,
          );
          expect(await emptySource.exists(), true);
          expect(await emptyTarget.exists(), true);
          expect(await keep.readAsString(), 'keep');
          expect(await source.readAsString(), 'source');
          final fifo = f.path('special-target');
          expect((await Process.run('mkfifo', [fifo])).exitCode, 0);
          expect(
            (await f.call('sftp_write', {
              'path': fifo,
              'base64': '',
              'overwrite': true,
            }))['error'],
            isNotNull,
          );
          expect(await FileSystemEntity.type(fifo), FileSystemEntityType.pipe);
        },
      );

      test(
        'batch choices are per item, exact, and stop at the first conflict',
        () async {
          final first = await f.file('batch-first', 'first');
          final firstTarget = await f.file('batch-first-target', 'old first');
          final second = await f.file('batch-second', 'second');
          final secondTarget = await f.file(
            'batch-second-target',
            'keep second',
          );
          final third = await f.file('batch-third', 'keep third');
          final operations = [
            {
              'operation': 'rename',
              'path': first.path,
              'destination': firstTarget.path,
              'overwrite': true,
            },
            {
              'operation': 'rename',
              'path': second.path,
              'destination': secondTarget.path,
            },
            {'operation': 'remove', 'path': third.path},
          ];
          final result = await f.call('sftp_batch', {'operations': operations});
          expect(result['completedCount'], 1, reason: '$result');
          expect(result['failedIndex'], 1);
          expect(await firstTarget.readAsString(), 'first');
          expect(await first.exists(), false);
          expect(await second.readAsString(), 'second');
          expect(await secondTarget.readAsString(), 'keep second');
          expect(await third.readAsString(), 'keep third');
          expect(f.approvalArguments.single, {
            'sessionId': f.sessionId,
            'operations': operations,
          });
        },
      );

      test(
        'overwrite types are strict and invalid choices never reach approval',
        () async {
          for (final value in <Object?>[
            null,
            'true',
            1,
            <Object>[],
            <String, Object>{},
          ]) {
            for (final name in [
              'sftp_write',
              'sftp_rename',
              'sftp_upload_begin',
            ]) {
              final response = await f.call(name, {
                'path': f.path('invalid'),
                'overwrite': value,
                if (name == 'sftp_write') 'base64': '',
                if (name == 'sftp_rename')
                  'destination': f.path('invalid-target'),
                if (name == 'sftp_upload_begin') ...{
                  'size': 0,
                  'sha256': _digest([]),
                },
              });
              expect(
                response['error'],
                isNotNull,
                reason: '$name accepted $value',
              );
            }
            expect(
              (await f.call('sftp_batch', {
                'operations': [
                  {
                    'operation': 'rename',
                    'path': f.path('invalid'),
                    'destination': f.path('invalid-target'),
                    'overwrite': value,
                  },
                ],
              }))['error'],
              isNotNull,
            );
          }
          expect(
            (await f.call('sftp_batch', {
              'operations': [
                {
                  'operation': 'remove',
                  'path': f.path('invalid'),
                  'overwrite': true,
                },
              ],
            }))['error'],
            isNotNull,
          );
          expect(f.approvals, isEmpty);
        },
      );

      test('upload fixes overwrite at begin and expands it in every later approval', () async {
        final target = await f.file('upload-target', 'old');
        final args = <String, dynamic>{
          'path': target.path,
          'size': 3,
          'sha256': _digest([1, 2, 3]),
          'overwrite': true,
        };
        final begin = await f.call('sftp_upload_begin', args);
        expect(begin['uploadId'], isA<String>(), reason: '$begin');
        expect(f.approvalArguments.single, {...args, 'sessionId': f.sessionId});
        expect(await target.readAsString(), 'old');
        final uploadId = begin['uploadId'];
        final chunk = await f.call('sftp_upload_chunk', {
          'uploadId': uploadId,
          'offset': 0,
          'base64': base64.encode([1, 2, 3]),
        });
        expect(chunk['nextOffset'], 3, reason: '$chunk');
        final wrongFinish = await f.call('sftp_upload_finish', {
          'uploadId': uploadId,
          'overwrite': false,
        });
        expect(wrongFinish['error'], isNotNull);
        expect(f.approvals, hasLength(2));
        final finish = await f.call('sftp_upload_finish', {
          'uploadId': uploadId,
        });
        expect(finish['written'], 3, reason: '$finish');
        expect(finish['overwriteAllowed'], true);
        expect(await target.readAsBytes(), [1, 2, 3]);
        expect(f.approvals, hasLength(3));
        for (final approval in f.approvalArguments.skip(1)) {
          expect(approval['overwrite'], true);
          expect(
            approval['targetPathBase64'],
            base64.encode(utf8.encode(target.path)),
          );
          expect(approval['expectedSize'], 3);
          expect(approval['expectedSha256'], _digest([1, 2, 3]));
        }
      });

      test('upload default conflict cannot be escalated at finish', () async {
        final target = await f.file('upload-default-target', 'keep');
        final begin = await f.call('sftp_upload_begin', {
          'path': target.path,
          'size': 0,
          'sha256': _digest([]),
        });
        expect(begin['uploadId'], isA<String>());
        final uploadId = begin['uploadId'];
        expect(
          (await f.call('sftp_upload_finish', {
            'uploadId': uploadId,
            'overwrite': true,
          }))['error'],
          isNotNull,
        );
        expect(
          (await f.call('sftp_upload_finish', {'uploadId': uploadId}))['error'],
          isNotNull,
        );
        expect(await target.readAsString(), 'keep');
        expect(f.approvalArguments.last['overwrite'], false);
        expect(
          (await f.call('sftp_upload_abort', {
            'uploadId': uploadId,
          }))['aborted'],
          true,
        );
      });

      test(
        'lock invalidates a pending overwrite approval and upload authority',
        () async {
          final target = await f.file('locked-target', 'keep');
          final begin = await f.call('sftp_upload_begin', {
            'path': target.path,
            'size': 0,
            'sha256': _digest([]),
            'overwrite': true,
          });
          expect(begin['uploadId'], isA<String>(), reason: '$begin');
          final waiting = Completer<void>(), decision = Completer<bool>();
          f.onApprove = (_) {
            waiting.complete();
            return decision.future;
          };
          final finish = f.call('sftp_upload_finish', {
            'uploadId': begin['uploadId'],
          });
          await waiting.future.timeout(const Duration(seconds: 3));
          f.repo.locked = true;
          f.repo.epoch++;
          f.repo.locked = false;
          f.repo.epoch++;
          decision.complete(true);
          expect((await finish)['error'], isNotNull);
          f.onApprove = null;
          expect(
            (await f.call('sftp_upload_finish', {
              'uploadId': begin['uploadId'],
            }))['error'],
            isNotNull,
          );
          expect(await target.readAsString(), 'keep');
        },
      );

      test('revoke invalidates a pending overwrite approval', () async {
        final target = await f.file('revoked-target', 'keep');
        final waiting = Completer<void>(), decision = Completer<bool>();
        f.onApprove = (_) {
          waiting.complete();
          return decision.future;
        };
        final write = f.call('sftp_write', {
          'path': target.path,
          'base64': '',
          'overwrite': true,
        });
        await waiting.future.timeout(const Duration(seconds: 3));
        await f.server.revoke(f.agent.id);
        decision.complete(true);
        expect((await write)['error'], isNotNull);
        expect(await target.readAsString(), 'keep');
      });

      test('atomic replacement refuses missing or mismatched extension without fallback', () async {
        final source = await f.file('extension-source', 'source');
        final target = await f.file('extension-target', 'keep');
        final client = await f.terminal!.ssh!.client.sftp();
        try {
          final handshake = await client.handshake;
          expect(handshake.extensions['posix-rename@openssh.com'], '1');
          handshake.extensions.remove('posix-rename@openssh.com');
          await expectLater(
            client.renameAtomic(source.path, target.path),
            throwsA(isA<SftpExtensionUnsupportedError>()),
          );
          handshake.extensions['posix-rename@openssh.com'] = '2';
          await expectLater(
            client.renameAtomic(source.path, target.path),
            throwsA(isA<SftpExtensionVersionMismatchError>()),
          );
          expect(await source.readAsString(), 'source');
          expect(await target.readAsString(), 'keep');
        } finally {
          await client.close();
        }
      });

      test('tool schemas expose boolean choices only where they can be fixed', () async {
        final tools = await f.tools();
        for (final name in ['sftp_write', 'sftp_rename', 'sftp_upload_begin']) {
          expect(
            tools[name]['inputSchema']['properties']['overwrite']['type'],
            'boolean',
          );
        }
        expect(
          tools['sftp_batch']['inputSchema']['properties']['operations']['items']['properties']['overwrite']['type'],
          'boolean',
        );
        for (final name in [
          'sftp_upload_chunk',
          'sftp_upload_finish',
          'sftp_upload_abort',
        ]) {
          expect(
            (tools[name]['inputSchema']['properties'] as Map).containsKey(
              'overwrite',
            ),
            false,
          );
        }
      });
    },
    skip: fixture == null
        ? 'Run tool/verify_ssh.py test/mcp_overwrite_test.dart'
        : false,
  );
}

String _digest(List<int> bytes) => SHA256Digest()
    .process(Uint8List.fromList(bytes))
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

class _Fixture {
  _Fixture(this.root, this.repo, this.host, this.agent);
  final String root;
  final Repository repo;
  final Host host;
  final McpAgent agent;
  late final McpServer server;
  final http = HttpClient();
  final approvals = <McpApproval>[];
  Future<bool> Function(McpApproval)? onApprove;
  TerminalSession? terminal;
  late String sessionId;
  Iterable<Map<String, dynamic>> get approvalArguments => approvals.map(
    (a) => jsonDecode(utf8.decode(a.bytes!)) as Map<String, dynamic>,
  );
  String path(String name) => '$root/$name';
  Future<File> file(String name, String text) async =>
      File(path(name)).writeAsString(text);

  static Future<_Fixture> open(String fixture) async {
    final config =
        jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
    final root = await Directory('$fixture/overwrite-${Host.newId()}').create();
    final repo = Repository(Directory('${root.path}/vault'), Uint8List(32));
    await repo.directory.create();
    final host = Host(
      id: 'remote',
      name: 'fixture',
      address: '127.0.0.1',
      port: config['port'] as int,
      username: config['username'] as String,
    );
    repo.hosts.add(host);
    repo.credentials[host.id] = Credential(
      privateKey: await File('$fixture/client_key').readAsString(),
    );
    repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
    repo.mcpMode = McpMode.smart;
    final agent = McpAgent.create('overwrite-fixture', [host.id]);
    repo.mcpAgents.add(agent.toJson());
    final f = _Fixture(root.path, repo, host, agent);
    f.server = McpServer(
      repo,
      approve: (approval) async {
        f.approvals.add(approval);
        return f.onApprove == null ? true : await f.onApprove!(approval);
      },
      openSession: (h, title, authorize) async {
        final terminal = TerminalSession(title, host: h);
        await terminal.openSsh(
          repo,
          (_, _, _, _) async => false,
          (_) async => null,
          authorize: authorize,
        );
        f.terminal = terminal;
        return terminal;
      },
    );
    await f.server.start(port: 0);
    final opened = await f.rpc('tools/call', {
      'name': 'terminal_open',
      'arguments': {'hostId': host.id},
    });
    final output = f.decodeResult(opened);
    expect(output['sessionId'], isA<String>(), reason: '$output');
    f.sessionId = output['sessionId'] as String;
    f.approvals.clear();
    return f;
  }

  Future<Map> rpc(String method, Map<String, dynamic> params) async {
    final request = await http.postUrl(Uri.parse(server.url));
    request.headers.set('authorization', 'Bearer ${agent.token}');
    request.write(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': method,
        'params': params,
      }),
    );
    final response = await request.close();
    return jsonDecode(await utf8.decoder.bind(response).join()) as Map;
  }

  Map decodeResult(Map body) => body['error'] != null
      ? body
      : jsonDecode((body['result']['content'] as List).single['text'] as String)
            as Map;
  Future<Map> call(String name, Map<String, dynamic> args) async =>
      decodeResult(
        await rpc('tools/call', {
          'name': name,
          'arguments': {'sessionId': sessionId, ...args},
        }),
      );
  Future<Map> tools() async {
    final response = await rpc('tools/list', {});
    return {
      for (final row in response['result']['tools'] as List) row['name']: row,
    };
  }

  Future<void> close() async {
    http.close(force: true);
    await server.close();
  }
}
