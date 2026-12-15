import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';

class RemoteFixture {
  late Directory directory;
  late Repository repo;
  late McpAgent agent;
  late McpServer server;
  final http = HttpClient();
  final opened = <TerminalSession>[];
  final approvals = <McpApproval>[];
  Completer<bool>? decision;
  Completer<bool>? hostKeyDecision;
  Completer<void>? authentication;
  int keyPrompts = 0;
  bool real = false;
  String? clientId;

  Future<void> keepOnLock(bool enabled) =>
      repo.setMcpKeepOnSystemLock(enabled, repo.epoch, authorize: () {});

  void screenLock(bool value) {
    repo.setLockState(value, system: true);
    for (final session in opened) {
      session.setLocked(value, preserveSession: !repo.mcpLocked);
    }
  }

  Future<void> start({bool ssh = false}) async {
    real = ssh;
    directory = await Directory.systemTemp.createTemp('salp-remote-');
    repo = Repository(directory, Uint8List(32))..mcpMode = McpMode.yolo;
    final fixture = Platform.environment['SALP_SSH_FIXTURE'];
    final config = ssh
        ? jsonDecode(await File('$fixture/public.json').readAsString()) as Map
        : <String, dynamic>{};
    final host = Host(
      id: 'h1',
      name: 'one',
      address: '127.0.0.1',
      port: config['port'] as int? ?? 22,
      username: config['username'] as String? ?? 'root',
    );
    repo.hosts.addAll([host, Host(id: 'h2', name: 'two', address: 'two.test')]);
    if (ssh) {
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
    }
    agent = McpAgent.create('remote-test', ['h1', 'h2']);
    repo.mcpAgents.add(agent.toJson());
    server = McpServer(
      repo,
      approve: (a) async {
        approvals.add(a);
        return decision == null ? true : decision!.future;
      },
      openSession: (h, title, authorize) async {
        final terminal = TerminalSession(title, host: h);
        opened.add(terminal);
        terminal.waitingAuthentication = authentication != null;
        if (repo.locked) terminal.setLocked(true, preserveSession: true);
        if (ssh) {
          await terminal.openSsh(
            repo,
            (_, _, _, _) async {
              keyPrompts++;
              return hostKeyDecision == null ? false : hostKeyDecision!.future;
            },
            (_) async => null,
            authorize: authorize,
            mcp: true,
          );
        } else {
          if (authentication != null) {
            await authentication!.future;
            authorize();
            terminal.waitingAuthentication = false;
          }
          terminal.setWriterForTesting((_, check) async => check());
        }
        return terminal;
      },
    );
    await server.start(port: 0);
  }

  Future<Map> rpc(String method, [Map<String, dynamic>? params]) async {
    final request = await http.postUrl(Uri.parse(server.url));
    request.headers.set('authorization', 'Bearer ${agent.token}');
    if (clientId != null) request.headers.set('Mcp-Session-Id', clientId!);
    request.headers.contentType = ContentType.json;
    request.write(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': method,
        'params': ?params,
      }),
    );
    final response = await request.close();
    if (method == 'initialize') {
      clientId = response.headers.value('Mcp-Session-Id');
    }
    return jsonDecode(await utf8.decoder.bind(response).join()) as Map;
  }

  Future<Map> call(String tool, Map<String, dynamic> args) async {
    final body = await rpc('tools/call', {'name': tool, 'arguments': args});
    expect(body['error'], isNull, reason: '$body');
    final result = body['result'] as Map;
    expect(result['structuredContent'], isA<Map>());
    final value = result['structuredContent'] as Map;
    expect(jsonDecode(result['content'][0]['text'] as String), value);
    return value;
  }

  Future<Map> settle(Map result) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (result['requestId'] != null && result['pending'] == true) {
      expect(DateTime.now().isBefore(deadline), isTrue, reason: '$result');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      result = await call('request_status', {'requestId': result['requestId']});
    }
    return result;
  }

  Future<void> close() async {
    if (hostKeyDecision?.isCompleted == false) hostKeyDecision!.complete(false);
    decision?.complete(false);
    decision = null;
    http.close(force: true);
    await server.close();
    await directory.delete(recursive: true);
  }
}

void main() {
  late RemoteFixture f;
  setUp(() => f = RemoteFixture());
  tearDown(() => f.close());

  test(
    'OS lock keeps the MCP client and SSH session but locks input',
    () async {
      await f.start();
      await f.keepOnLock(true);
      await f.rpc('initialize');
      expect(f.clientId, isNotNull);
      final first = await f.settle(
        await f.call('session_ensure', {'hostId': 'h1'}),
      );
      final id = first['sessionId'];
      final session = f.opened.single;
      final local = f.repo.epoch;
      f.screenLock(true);
      expect(f.server.running, isTrue);
      expect(() => f.repo.checkAuthority(local), throwsStateError);
      expect(session.input.locked, isTrue);
      expect(session.writeExecution('private'), isFalse);
      final status = await f.call('session_status', {
        'hostId': 'h1',
        'sessionId': id,
      });
      expect(status['state'], 'CONNECTED');
      expect(
        (await f.call('session_ensure', {'hostId': 'h1'}))['sessionId'],
        id,
      );
      for (final tool in ['terminal_write', 'sftp_list']) {
        final response = await f.rpc('tools/call', {
          'name': tool,
          'arguments': {'sessionId': id},
        });
        expect(response['error']['data']['code'], 'SALP_LOCKED');
      }
      f.screenLock(false);
      expect(session.input.locked, isFalse);
      expect(() => f.repo.checkAuthority(local), throwsStateError);
      expect(
        (await f.call('session_ensure', {'hostId': 'h1'}))['sessionId'],
        id,
      );
      expect(f.opened, hasLength(1));
      await f.keepOnLock(false);
      expect(
        (await f.rpc('ping'))['error']['data']['code'],
        'SESSION_CONTEXT_CHANGED',
      );
      f.clientId = null;
      final stale = await f.call('request_status', {
        'requestId': first['requestId'],
      });
      expect(stale['error']['code'], 'SESSION_CONTEXT_CHANGED');
      f.screenLock(true);
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['state'],
        'LOCKED',
      );
    },
  );

  test(
    'locked approval is queryable and cancellation survives unlock',
    () async {
      await f.start();
      await f.keepOnLock(true);
      f.repo.mcpMode = McpMode.approve;
      f.screenLock(true);
      final pending = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'echo once',
      });
      expect(pending['state'], 'WAITING_APPROVAL');
      final query = {'requestId': pending['requestId']};
      expect(await f.call('request_status', query), pending);
      expect(await f.call('session_ensure', {'hostId': 'h1'}), pending);
      expect(f.approvals, isEmpty);
      await f.call('request_cancel', query);
      f.screenLock(false);
      expect(
        (await f.call('request_status', query))['error']['code'],
        'REQUEST_CANCELLED',
      );
      expect(f.approvals, isEmpty);
      expect(f.opened, isEmpty);
    },
  );

  test('an approval dismissed by screen lock needs a fresh decision', () async {
    await f.start();
    await f.keepOnLock(true);
    f.repo.mcpMode = McpMode.smart;
    f.decision = Completer<bool>();
    final pending = await f.call('session_ensure', {'hostId': 'h1'});
    f.screenLock(true);
    f.decision!.complete(true);
    f.decision = Completer<bool>();
    expect(
      (await f.call('session_status', {'hostId': 'h1'}))['state'],
      'WAITING_APPROVAL',
    );
    expect(f.approvals, hasLength(1));
    f.screenLock(false);
    expect(
      await f.call('request_status', {'requestId': pending['requestId']}),
      pending,
    );
    expect(f.approvals, hasLength(2));
    expect(f.opened, isEmpty);
    f.decision!.complete(false);
    f.decision = null;
    expect((await f.settle(pending))['error']['code'], 'APPROVAL_DENIED');
    expect(f.opened, isEmpty);
  });

  test(
    'interactive authentication stays pending under the original request ID',
    () async {
      await f.start();
      await f.keepOnLock(true);
      f.authentication = Completer<void>();
      f.screenLock(true);
      final pending = await f.call('session_ensure', {'hostId': 'h1'});
      final query = {'requestId': pending['requestId']};
      final waiting = await f.call('request_status', query);
      expect(waiting['state'], 'WAITING_AUTHENTICATION');
      expect(waiting['error']['code'], 'SSH_AUTH_REQUIRED');
      expect(await f.call('session_ensure', {'hostId': 'h1'}), waiting);
      f.screenLock(false);
      f.authentication!.complete();
      expect((await f.settle(waiting))['state'], 'CONNECTED');
      expect(f.opened, hasLength(1));
    },
  );

  test(
    'locked SSH connects once and runs commands without mirroring output',
    () async {
      await f.start(ssh: true);
      await f.keepOnLock(true);
      f.screenLock(true);
      final session = await f.settle(
        await f.call('session_ensure', {'hostId': 'h1'}),
      );
      expect(session['state'], 'CONNECTED');
      final result = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': 'printf locked-output',
        }),
      );
      expect(result['sessionId'], session['sessionId']);
      expect(result['stdout'], 'locked-output');
      expect(
        f.opened.single.terminal.buffer.getText(),
        isNot(contains('locked-output')),
      );
      f.screenLock(false);
      expect(
        (await f.call('session_ensure', {'hostId': 'h1'}))['sessionId'],
        session['sessionId'],
      );
      expect(f.opened.single.input.locked, isFalse);
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test(
    'screen lock defers a host key prompt without another handshake',
    () async {
      await f.start(ssh: true);
      await f.keepOnLock(true);
      f.repo.knownHosts.clear();
      f.screenLock(true);
      final pending = await f.call('session_ensure', {'hostId': 'h1'});
      expect(pending['state'], 'WAITING_HOST_KEY_CONFIRMATION');
      expect(f.keyPrompts, 0);
      expect(await f.call('session_ensure', {'hostId': 'h1'}), pending);
      f.screenLock(false);
      expect(
        (await f.settle(pending))['error']['code'],
        'HOST_KEY_CONFIRMATION_REQUIRED',
      );
      expect(f.keyPrompts, 1);
      expect(f.opened, hasLength(1));
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test('schema exposes additive session, request and command tools', () async {
    await f.start();
    final body = await f.rpc('tools/list');
    final tools = body['result']['tools'] as List;
    expect(
      tools.map((t) => t['name']),
      containsAll([
        'terminal_open',
        'exec_start',
        'exec_read',
        'exec_close',
        'session_status',
        'session_ensure',
        'exec_run',
        'request_status',
        'request_cancel',
      ]),
    );
    final run = tools.singleWhere((t) => t['name'] == 'exec_run');
    expect(run['inputSchema']['required'], ['hostId', 'command']);
  });

  test(
    'host-key waiting is observable and does not reconnect in a loop',
    () async {
      await f.start(ssh: true);
      f.repo.knownHosts.clear();
      f.hostKeyDecision = Completer<bool>();
      var pending = await f.call('session_ensure', {'hostId': 'h1'});
      while (pending['state'] == 'CONNECTING') {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        pending = await f.call('request_status', {
          'requestId': pending['requestId'],
        });
      }
      expect(pending['state'], 'WAITING_HOST_KEY_CONFIRMATION');
      expect(pending['error']['code'], 'HOST_KEY_CONFIRMATION_REQUIRED');
      final status = await f.call('session_status', {'hostId': 'h1'});
      expect(status['state'], 'WAITING_HOST_KEY_CONFIRMATION');
      final repeated = await f.call('session_ensure', {'hostId': 'h1'});
      expect(repeated['requestId'], pending['requestId']);
      f.hostKeyDecision!.complete(false);
      await f.settle(pending);
      final denied = await f.call('session_status', {'hostId': 'h1'});
      expect(denied['state'], 'WAITING_HOST_KEY_CONFIRMATION');
      await f.settle(await f.call('session_ensure', {'hostId': 'h1'}));
      expect(f.keyPrompts, 1);
      expect(f.opened, hasLength(1));
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test(
    'authentication failure persists as a safe diagnostic',
    () async {
      await f.start(ssh: true);
      f.repo.credentials['h1'] = const Credential(
        password: 'deliberately-invalid',
      );
      final failed = await f.settle(
        await f.call('session_ensure', {'hostId': 'h1'}),
      );
      expect(failed['error']['code'], 'SSH_AUTH_FAILED');
      expect(failed['state'], 'AUTH_FAILED');
      expect(failed['error']['requiresUserAction'], true);
      final status = await f.call('session_status', {'hostId': 'h1'});
      expect(status['state'], 'AUTH_FAILED');
      await f.settle(await f.call('session_ensure', {'hostId': 'h1'}));
      expect(f.opened, hasLength(1));
      expect(jsonEncode(status), isNot(contains('deliberately-invalid')));
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test('sessions reuse per host and rebuild only stale context', () async {
    await f.start();
    final first = await f.settle(
      await f.call('session_ensure', {'hostId': 'h1'}),
    );
    expect(first['created'], true);
    final second = await f.call('session_ensure', {'hostId': 'h1'});
    expect(second['sessionId'], first['sessionId']);
    expect(second['reused'], true);
    final other = await f.settle(
      await f.call('session_ensure', {'hostId': 'h2'}),
    );
    expect(other['sessionId'], isNot(first['sessionId']));
    await f.opened.first.close();
    final rebuilt = await f.settle(
      await f.call('session_ensure', {'hostId': 'h1'}),
    );
    expect(rebuilt['sessionId'], isNot(first['sessionId']));
    expect(f.opened[1].closed, false);
    f.repo.epoch++;
    final stale = await f.call('session_status', {
      'hostId': 'h1',
      'sessionId': rebuilt['sessionId'],
    });
    expect(stale['state'], 'STALE');
    expect(stale['lastError']['code'], 'SESSION_CONTEXT_CHANGED');
    final wrong = await f.call('session_status', {
      'hostId': 'h1',
      'sessionId': 'h1',
    });
    expect(wrong['lastError']['code'], 'SESSION_NOT_FOUND');
    final mismatch = await f.call('session_status', {
      'hostId': 'h1',
      'sessionId': other['sessionId'],
    });
    expect(mismatch['lastError']['code'], 'SESSION_NOT_FOUND');
  });

  test('explicit replacement releases the previous host session', () async {
    await f.start();
    final first = await f.settle(
      await f.call('session_ensure', {'hostId': 'h1'}),
    );
    final second = await f.settle(
      await f.call('session_ensure', {'hostId': 'h1', 'reuseSession': false}),
    );
    expect(second['ok'], true);
    expect(second['sessionId'], isNot(first['sessionId']));
    expect(f.opened.first.closed, true);
    final old = await f.call('session_status', {
      'hostId': 'h1',
      'sessionId': first['sessionId'],
    });
    expect(old['lastError']['code'], 'SESSION_NOT_FOUND');
  });

  test(
    'session ID hints explain authorized host misuse without leaking scope',
    () async {
      await f.start();
      final owner = f.agent;
      final foreign = await f.settle(
        await f.call('session_ensure', {'hostId': 'h1'}),
      );
      f.agent = McpAgent.create('other', ['h1']);
      f.repo.mcpAgents.add(f.agent.toJson());
      Future<Map> error(String id) async {
        final response = await f.rpc('tools/call', {
          'name': 'exec_read',
          'arguments': {'sessionId': id, 'commandId': 'unused'},
        });
        return response['error']['data'] as Map;
      }

      final wrong = await error('h1');
      expect(wrong['code'], 'SESSION_NOT_FOUND');
      expect(wrong['message'], contains('hostId'));
      expect(wrong['message'], contains('session_ensure'));
      final missing = await error('random-missing');
      expect(missing['message'], contains('sessionId'));
      expect(await error('h2'), missing);
      expect(await error(foreign['sessionId'] as String), missing);
      expect(f.opened, hasLength(1));
      f.agent = owner;
      final own = await f.call('session_status', {'hostId': 'h1'});
      expect(own['sessionId'], foreign['sessionId']);
    },
  );

  test(
    'pending approval returns promptly and can cancel without opening',
    () async {
      await f.start();
      f.repo.mcpMode = McpMode.approve;
      f.decision = Completer<bool>();
      final pending = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'echo write',
      });
      expect(pending['status'], 'APPROVAL_REQUIRED');
      expect(pending['state'], 'WAITING_APPROVAL');
      expect(pending['approval']['agentId'], f.agent.id);
      expect(pending['approval']['command'], 'echo write');
      expect(f.opened, isEmpty);
      await f.call('request_cancel', {'requestId': pending['requestId']});
      f.decision!.complete(true);
      f.decision = null;
      final result = await f.settle(pending);
      expect(result['error']['code'], 'REQUEST_CANCELLED');
      expect(f.opened, isEmpty);
    },
  );

  test('locked and missing hosts return stable actionable errors', () async {
    await f.start();
    f.repo.locked = true;
    final locked = await f.call('session_status', {'hostId': 'h1'});
    expect(locked['state'], 'LOCKED');
    expect(locked['lastError']['code'], 'SALP_LOCKED');
    expect(locked['requiresUserAction'], true);
    f.repo.locked = false;
    final missing = await f.call('session_status', {'hostId': 'missing'});
    expect(missing['error']['code'], 'HOST_NOT_FOUND');
    expect(f.opened, isEmpty);
  });

  test(
    'approval binds existing session and host before awaiting a decision',
    () async {
      await f.start();
      await f.settle(await f.call('session_ensure', {'hostId': 'h1'}));
      f.repo.mcpMode = McpMode.approve;
      f.decision = Completer<bool>();
      final pending = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'echo once',
      });
      f.opened.single.interactionEpoch++;
      f.decision!.complete(true);
      f.decision = null;
      final result = await f.settle(pending);
      expect(result['error']['code'], 'SESSION_CONTEXT_CHANGED');
      expect(f.opened, hasLength(1));
    },
  );

  test(
    'denied requests do not open channels and request IDs never replay',
    () async {
      await f.start();
      f.repo.mcpMode = McpMode.approve;
      f.decision = Completer<bool>();
      final pending = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'echo once',
      });
      f.decision!.complete(false);
      f.decision = null;
      final result = await f.settle(pending);
      expect(result['error']['code'], 'APPROVAL_DENIED');
      expect(result['phase'], 'approval');
      expect(result['submissionState'], 'not_submitted');
      for (var i = 0; i < 3; i++) {
        final again = await f.call('request_status', {
          'requestId': result['requestId'],
        });
        expect(again['error']['code'], 'APPROVAL_DENIED');
      }
      expect(f.opened, isEmpty);
      expect(f.approvals, hasLength(1));
    },
  );

  test(
    'approval cannot survive host edits or a lock/unlock context reset',
    () async {
      await f.start();
      f.repo.mcpMode = McpMode.approve;
      f.decision = Completer<bool>();
      final pending = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'echo once',
      });
      f.repo.hosts[0] = Host.fromJson({
        ...f.repo.hosts[0].toJson(),
        'address': 'changed.test',
      });
      f.decision!.complete(true);
      f.decision = null;
      expect(
        (await f.settle(pending))['error']['code'],
        'SESSION_CONTEXT_CHANGED',
      );
      expect(f.opened, isEmpty);
      f.decision = Completer<bool>();
      final locked = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'echo twice',
      });
      f.repo.epoch++;
      f.decision!.complete(true);
      f.decision = null;
      await Future<void>.delayed(Duration.zero);
      final expired = await f.call('request_status', {
        'requestId': locked['requestId'],
      });
      expect(expired['error']['code'], 'SESSION_CONTEXT_CHANGED');
      expect(f.opened, isEmpty);
    },
  );

  test(
    'network refusal has stable diagnostics and never submits a command',
    () async {
      await f.start(ssh: true);
      final port = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final number = port.port;
      await port.close();
      f.repo.hosts[0] = Host.fromJson({
        ...f.repo.hosts[0].toJson(),
        'port': number,
      });
      final failed = await f.settle(
        await f.call('exec_run', {'hostId': 'h1', 'command': 'echo once'}),
      );
      expect(failed['error']['code'], 'SSH_NETWORK_ERROR');
      expect(failed['state'], 'NETWORK_ERROR');
      expect(failed['phase'], 'connection');
      expect(failed['submissionState'], 'not_submitted');
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['state'],
        'NETWORK_ERROR',
      );
      expect(f.opened, hasLength(1));
      expect(f.opened.single.closed, true);
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test('pending requests recheck the current host scope', () async {
    await f.start();
    f.repo.mcpMode = McpMode.approve;
    f.decision = Completer<bool>();
    final pending = await f.call('exec_run', {
      'hostId': 'h1',
      'command': 'echo once',
    });
    f.repo.mcpAgents[0] = {
      ...f.agent.toJson(),
      'hosts': ['h2'],
    };
    final hidden = await f.call('request_status', {
      'requestId': pending['requestId'],
    });
    expect(hidden['error']['code'], 'HOST_NOT_FOUND');
    f.decision!.complete(true);
    f.decision = null;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(f.opened, isEmpty);
  });

  test(
    'exec_read validates its version and preserves UTF-8 page boundaries',
    () async {
      await f.start(ssh: true);
      final session = await f.settle(
        await f.call('session_ensure', {'hostId': 'h1'}),
      );
      final started = await f.call('exec_start', {
        'sessionId': session['sessionId'],
        'command': "head -c 32767 /dev/zero | tr '\\0' x; printf '你好'",
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final args = {
        'sessionId': session['sessionId'],
        'commandId': started['commandId'],
      };
      final invalid = await f.rpc('tools/call', {
        'name': 'exec_read',
        'arguments': {...args, 'version': 3},
      });
      expect(invalid['error']['data']['code'], 'INVALID_ARGUMENT');
      final first = await f.call('exec_read', {...args, 'version': 2});
      expect(first['stdoutEncoding'], 'utf-8');
      expect(first['hasMore'], true);
      final second = await f.call('exec_read', {
        ...args,
        'version': 2,
        'stdoutOffset': first['nextStdoutOffset'],
        'stderrOffset': first['nextStderrOffset'],
      });
      expect('${first['stdout']}${second['stdout']}', '${'x' * 32767}你好');
      expect(second['hasMore'], false);
      await f.call('exec_close', args);
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test(
    'real SSH short, failed, binary, paged, limited and long commands',
    () async {
      await f.start(ssh: true);
      final direct = await f.call('exec_run', {
        'hostId': 'h1',
        'command': "printf '你好'; printf 'err' >&2; exit 7",
      });
      expect(direct['pending'], false, reason: '短命令应在一次调用内完成');
      final success = await f.settle(direct);
      expect(success['status'], 'COMPLETED');
      expect(success['stdout'], '你好');
      expect(success['stderr'], 'err');
      expect(success['exitCode'], 7);
      expect(success['remoteStatusKnown'], true);
      final signalled = await f.settle(
        await f.call('exec_run', {'hostId': 'h1', 'command': r'kill -TERM $$'}),
      );
      expect(signalled['status'], 'COMPLETED');
      expect(signalled['exitCode'], isNull);
      expect(signalled['exitSignal'], 'TERM');
      expect(signalled['remoteStatusKnown'], true);
      final binary = await f.settle(
        await f.call('exec_run', {'hostId': 'h1', 'command': "printf '\\377'"}),
      );
      expect(binary['stdoutEncoding'], 'base64');
      expect(base64.decode(binary['stdout'] as String), [255]);
      final large = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': 'head -c 70000 /dev/zero | tr "\\0" x',
          'maxOutputBytes': 100000,
        }),
      );
      expect((large['stdout'] as String).length, 70000);
      final limited = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': 'head -c 100000 /dev/zero',
          'maxOutputBytes': 100,
        }),
      );
      expect(limited['truncated'], true);
      expect(limited['outputLimitBytes'], 100);
      expect(limited['nextAction'], isA<String>());
      final released = await f.rpc('tools/call', {
        'name': 'exec_read',
        'arguments': {
          'sessionId': limited['sessionId'],
          'commandId': limited['commandId'],
        },
      });
      expect(released['error']['data']['code'], 'COMMAND_NOT_FOUND');
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['commandCount'],
        0,
      );
      final long = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': "sleep 0.3; printf 'done'",
          'waitMs': 10,
        }),
      );
      expect(long['status'], 'RUNNING');
      expect(
        long['hasMore'],
        false,
        reason: 'hasMore 只表示当前保留的未读输出，running 单独表示进程状态',
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final read = await f.call('exec_read', {
        'sessionId': long['sessionId'],
        'commandId': long['commandId'],
        'version': 2,
      });
      expect(read['stdout'], 'done');
      expect(read['running'], false);
      expect(read['hasMore'], false);
      expect(read['remoteStatusKnown'], true);
      await f.call('exec_close', {
        'sessionId': long['sessionId'],
        'commandId': long['commandId'],
      });
      final timeout = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': 'sleep 1',
          'timeoutMs': 30,
          'waitMs': 30,
        }),
      );
      expect(timeout['status'], 'UNKNOWN');
      expect(timeout['error']['code'], 'REMOTE_PROCESS_STATUS_UNKNOWN');
      expect(f.opened, hasLength(1));
      final status = await f.call('session_status', {'hostId': 'h1'});
      expect(status['commandCount'], 0);
      // All retained low-level channels count against the same exec_run limit.
      final sessionId = status['sessionId'];
      final channels = <String>[];
      for (var i = 0; i < 16; i++) {
        final channel = await f.call('exec_start', {
          'sessionId': sessionId,
          'command': 'true',
        });
        channels.add(channel['commandId'] as String);
      }
      final full = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': 'echo must-not-start',
        }),
      );
      expect(full['status'], 'FAILED_TO_START');
      expect(full['phase'], 'command_start');
      expect(full['submissionState'], 'not_submitted');
      expect(full['error']['code'], 'COMMAND_CHANNEL_LIMIT');
      expect(full['error']['limit'], 16);
      expect(full['error']['count'], 16);
      expect(full['error']['commandIds'], channels);
      for (final commandId in channels) {
        await f.call('exec_close', {
          'sessionId': sessionId,
          'commandId': commandId,
        });
      }
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['commandCount'],
        0,
      );
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test(
    'very short startup deadline stays unknown even without a command ID',
    () async {
      await f.start(ssh: true);
      await f.settle(await f.call('session_ensure', {'hostId': 'h1'}));
      final result = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': 'sleep 0.2',
          'timeoutMs': 1,
          'waitMs': 1000,
        }),
      );
      expect(result['status'], 'UNKNOWN');
      expect(result['remoteStatusKnown'], false);
      expect(result['timedOut'], true);
      expect(result['timeoutMs'], 1);
      expect(result['submissionState'], anyOf('unknown', 'submitted'));
      expect(result['phase'], anyOf('command_start', 'result_wait'));
      expect(result['error']['retryable'], false);
      expect(
        await f.call('request_status', {'requestId': result['requestId']}),
        result,
      );
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['commandCount'],
        0,
      );
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test(
    'timeout polling never replays a submitted write command',
    () async {
      await f.start(ssh: true);
      final path =
          '${Platform.environment['SALP_SSH_FIXTURE']}/once-${f.agent.id}';
      final result = await f.settle(
        await f.call('exec_run', {
          'hostId': 'h1',
          'command': "printf x >> '$path'; sleep 0.5",
          'timeoutMs': 100,
          'waitMs': 100,
        }),
      );
      expect(result['status'], 'UNKNOWN');
      expect(result['phase'], 'result_wait');
      expect(result['submissionState'], 'submitted');
      expect(result['timedOut'], true);
      for (var i = 0; i < 3; i++) {
        final poll = await f.call('request_status', {
          'requestId': result['requestId'],
        });
        expect(poll['status'], 'UNKNOWN');
        expect(poll, result);
      }
      expect(await File(path).readAsString(), 'x');
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['commandCount'],
        0,
      );
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test(
    'transport loss reports unknown and releases the command channel',
    () async {
      await f.start(ssh: true);
      final pending = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'sleep 10',
        'waitMs': 10000,
        'timeoutMs': 10000,
      });
      expect(pending['pending'], true);
      expect(pending['state'], 'CONNECTED');
      expect(pending['status'], 'RUNNING');
      expect(pending['error'], isNull);
      await f.opened.single.ssh!.close();
      final result = await f.settle(pending);
      expect(result['status'], 'UNKNOWN');
      expect(result['remoteStatusKnown'], false);
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['commandCount'],
        0,
      );
      expect(f.opened, hasLength(1));
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );

  test(
    'smart exec_run waits for approval and submits exactly once',
    () async {
      await f.start(ssh: true);
      f.repo.mcpMode = McpMode.smart;
      f.decision = Completer<bool>();
      final pending = await f.call('exec_run', {
        'hostId': 'h1',
        'command': 'printf approved',
      });
      expect(pending['state'], 'WAITING_APPROVAL');
      expect(f.opened, isEmpty);
      f.decision!.complete(true);
      f.decision = null;
      final result = await f.settle(pending);
      expect(result['stdout'], 'approved');
      expect(result['exitCode'], 0);
      expect(f.approvals, hasLength(1));
      expect(f.approvals.single.exactDisplay, contains('printf approved'));
      expect(
        (await f.call('session_status', {'hostId': 'h1'}))['commandCount'],
        0,
      );
    },
    skip: Platform.environment['SALP_SSH_FIXTURE'] == null
        ? 'Run with tool/verify_ssh.py'
        : false,
  );
}
