import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';
import 'package:salp/core/vault_cipher.dart';
import 'package:salp/l10n/localization.dart';

Future<(int, Map<String, dynamic>)> _call(
  HttpClient client,
  McpServer server,
  String? token,
  String tool,
  Map<String, dynamic> arguments,
) async {
  final request = await client.postUrl(Uri.parse(server.url));
  if (token != null) {
    request.headers.set('authorization', 'Bearer $token');
  }
  request.write(
    jsonEncode({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'tools/call',
      'params': {'name': tool, 'arguments': arguments},
    }),
  );
  final response = await request.close();
  final text = await utf8.decoder.bind(response).join();
  return (response.statusCode, jsonDecode(text) as Map<String, dynamic>);
}

Object? _value(Map<String, dynamic> body) {
  final result = body['result'];
  if (result is! Map) return null;
  final content = result['content'];
  if (content is! List || content.isEmpty) return null;
  return jsonDecode((content.first as Map)['text'] as String);
}

String? _error(Map<String, dynamic> body) {
  final error = body['error'];
  return error is Map ? error['message'] as String? : null;
}

Future<List<Map<String, dynamic>>> _auditRows(Repository repo) async {
  final directory = Directory('${repo.directory.path}/mcp-audit');
  final files = await directory
      .list()
      .where((entry) => entry is File)
      .cast<File>()
      .toList();
  final rows = <Map<String, dynamic>>[];
  for (final file in files) {
    for (final row in await SessionLog.read(file, repo.key)) {
      rows.add(
        Map<String, dynamic>.from(jsonDecode(row['text'] as String) as Map),
      );
    }
  }
  return rows;
}

Future<void> _writeVault(
  Directory directory,
  Uint8List key,
  Map<String, dynamic> data,
) async {
  final bytes = VaultCipher().seal(
    Uint8List.fromList(utf8.encode(jsonEncode(data))),
    key,
  );
  await File('${directory.path}/vault.salp').writeAsBytes(bytes, flush: true);
}

void main() {
  setUp(() => LocaleController.synchronize(AppLanguage.zh.id));
  tearDown(() => LocaleController.synchronize(AppLanguage.zh.id));

  test('ALL scope lists and opens every current and future host', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-all-');
    final repo = Repository(directory, Uint8List(32));
    repo.mcpMode = McpMode.yolo;
    repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
    repo.hosts.add(Host(id: 'h2', name: 'two', address: 'two.test'));
    final agent = McpAgent.create('all-agent', [McpAgent.allHosts]);
    repo.mcpAgents.add(agent.toJson());
    final opened = <String>[];
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async {
        opened.add(host.id);
        return TerminalSession(title, host: host);
      },
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.close();
      await directory.delete(recursive: true);
    });

    await server.start(port: 0);
    final (_, first) = await _call(
      client,
      server,
      agent.token,
      'hosts_list',
      {},
    );
    expect((_value(first) as List).map((row) => (row as Map)['id']), [
      'h1',
      'h2',
    ]);

    repo.hosts.add(Host(id: 'h3', name: 'three', address: 'three.test'));
    final (_, second) = await _call(
      client,
      server,
      agent.token,
      'hosts_list',
      {},
    );
    expect((_value(second) as List).map((row) => (row as Map)['id']), [
      'h1',
      'h2',
      'h3',
    ]);
    final (status, openedResult) = await _call(
      client,
      server,
      agent.token,
      'terminal_open',
      {'hostId': 'h3'},
    );
    expect(status, 200);
    expect(openedResult['error'], isNull);
    expect(_value(openedResult), containsPair('sessionId', isA<String>()));
    expect(opened, ['h3']);
  });

  test('ID-scoped agent opens only the listed hosts', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-ids-');
    final repo = Repository(directory, Uint8List(32));
    repo.mcpMode = McpMode.yolo;
    repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
    repo.hosts.add(Host(id: 'h2', name: 'two', address: 'two.test'));
    final agent = McpAgent.create('id-agent', ['h1']);
    repo.mcpAgents.add(agent.toJson());
    final opened = <String>[];
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async {
        opened.add(host.id);
        return TerminalSession(title, host: host);
      },
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.close();
      await directory.delete(recursive: true);
    });

    await server.start(port: 0);
    final (allowedStatus, allowed) = await _call(
      client,
      server,
      agent.token,
      'terminal_open',
      {'hostId': 'h1'},
    );
    expect(allowedStatus, 200);
    expect(_value(allowed), containsPair('sessionId', isA<String>()));
    final (deniedStatus, denied) = await _call(
      client,
      server,
      agent.token,
      'terminal_open',
      {'hostId': 'h2'},
    );
    expect(deniedStatus, 200);
    expect(_error(denied), appStrings.mcpErrorScope);
    expect(opened, ['h1']);
  });

  test('empty scope has no host access and opens nothing', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-none-');
    final repo = Repository(directory, Uint8List(32));
    repo.mcpMode = McpMode.yolo;
    repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
    final agent = McpAgent.create('empty-agent', []);
    repo.mcpAgents.add(agent.toJson());
    var opened = 0;
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async {
        opened++;
        return TerminalSession(title, host: host);
      },
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.close();
      await directory.delete(recursive: true);
    });

    await server.start(port: 0);
    final (listStatus, list) = await _call(
      client,
      server,
      agent.token,
      'hosts_list',
      {},
    );
    expect(listStatus, 200);
    expect(_value(list), isEmpty);
    final (deniedStatus, denied) = await _call(
      client,
      server,
      agent.token,
      'terminal_open',
      {'hostId': 'h1'},
    );
    expect(deniedStatus, 200);
    expect(_error(denied), appStrings.mcpErrorScope);
    expect(opened, 0);
  });

  test('McpAgent.create rejects ALL mixed with explicit host ids', () {
    expect(
      () => McpAgent.create('mixed', [McpAgent.allHosts, 'h1']),
      throwsFormatException,
    );
    expect(
      () => McpAgent.create('mixed', ['h1', McpAgent.allHosts]),
      throwsFormatException,
    );
    expect(() => McpAgent.create('all', [McpAgent.allHosts]), returnsNormally);
  });

  test('McpAgent.fromJson rejects ALL mixed with explicit host ids', () {
    Map<String, dynamic> record(List<String> hosts) => {
      'id': 'mixed',
      'name': 'Mixed',
      'token': 'mixed-token-0123456789',
      'hosts': hosts,
    };

    expect(
      () => McpAgent.fromJson(record([McpAgent.allHosts, 'h1'])),
      throwsFormatException,
    );
    expect(
      () => McpAgent.fromJson(record(['h1', McpAgent.allHosts])),
      throwsFormatException,
    );
    expect(McpAgent.fromJson(record([McpAgent.allHosts])).hostIds, [
      McpAgent.allHosts,
    ]);
  });

  test('a persisted mixed-ALL record authenticates nothing', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-mixed-');
    final repo = Repository(directory, Uint8List(32));
    repo.mcpMode = McpMode.yolo;
    repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
    const token = 'mixed-token-0123456789';
    repo.mcpAgents.add({
      'id': 'mixed',
      'name': 'Mixed',
      'token': token,
      'hosts': [McpAgent.allHosts, 'h1'],
    });
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async =>
          TerminalSession(title, host: host),
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.close();
      await directory.delete(recursive: true);
    });

    await server.start(port: 0);
    final (status, body) = await _call(client, server, token, 'hosts_list', {});
    expect(status, 401);
    expect(body['error'], isNotNull);
    expect(_value(body), isNull);
  });

  test('deleting a scoped host never widens the agent to all hosts', () async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-mcp-deleted-',
    );
    final repo = Repository(directory, Uint8List(32));
    repo.mcpMode = McpMode.yolo;
    repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
    repo.hosts.add(Host(id: 'h2', name: 'two', address: 'two.test'));
    final agent = McpAgent.create('deleted-agent', ['h1']);
    repo.mcpAgents.add(agent.toJson());
    var opened = 0;
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async {
        opened++;
        return TerminalSession(title, host: host);
      },
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.close();
      await directory.delete(recursive: true);
    });

    await server.start(port: 0);
    repo.hosts.removeWhere((host) => host.id == 'h1');
    expect(agent.hostIds, ['h1']);

    final (listStatus, list) = await _call(
      client,
      server,
      agent.token,
      'hosts_list',
      {},
    );
    expect(listStatus, 200);
    expect(_value(list), isEmpty);
    final (deletedStatus, deleted) = await _call(
      client,
      server,
      agent.token,
      'terminal_open',
      {'hostId': 'h1'},
    );
    expect(deletedStatus, 200);
    // The deleted id is no longer a host; it is denied rather than promoted
    // to the all-hosts scope.
    expect(_error(deleted), isNotNull);
    expect(opened, 0);
    final (otherStatus, other) = await _call(
      client,
      server,
      agent.token,
      'terminal_open',
      {'hostId': 'h2'},
    );
    expect(otherStatus, 200);
    expect(_error(other), appStrings.mcpErrorScope);
    expect(opened, 0);
  });

  test('hosts_list hides every host outside the agent scope', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-filter-');
    final repo = Repository(directory, Uint8List(32));
    repo.mcpMode = McpMode.yolo;
    repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
    repo.hosts.add(Host(id: 'h2', name: 'two', address: 'two.test'));
    repo.hosts.add(Host(id: 'h3', name: 'three', address: 'three.test'));
    final agent = McpAgent.create('filter-agent', ['h1', 'h3']);
    repo.mcpAgents.add(agent.toJson());
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async =>
          TerminalSession(title, host: host),
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.close();
      await directory.delete(recursive: true);
    });

    await server.start(port: 0);
    final (status, body) = await _call(
      client,
      server,
      agent.token,
      'hosts_list',
      {},
    );
    expect(status, 200);
    final ids = (_value(body) as List)
        .map((row) => (row as Map)['id'] as String)
        .toList();
    expect(ids, ['h1', 'h3']);
    expect(ids, isNot(contains('h2')));
  });

  test(
    'out-of-scope operations are rejected and audited without a host id',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'salp-mcp-audit-',
      );
      final repo = Repository(directory, Uint8List(32));
      repo.mcpMode = McpMode.yolo;
      repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
      repo.hosts.add(Host(id: 'h2', name: 'two', address: 'two.test'));
      final agent = McpAgent.create('audited-agent', ['h1']);
      repo.mcpAgents.add(agent.toJson());
      final server = McpServer(
        repo,
        approve: (_) async => false,
        openSession: (host, title, authorize) async =>
            TerminalSession(title, host: host),
      );
      final client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await server.close();
        await directory.delete(recursive: true);
      });

      await server.start(port: 0);
      final (status, body) = await _call(
        client,
        server,
        agent.token,
        'terminal_open',
        {'hostId': 'h2'},
      );
      expect(status, 200);
      expect(_error(body), appStrings.mcpErrorScope);
      await server.close();

      final rows = await _auditRows(repo);
      expect(rows, hasLength(2));
      expect(rows[0]['result'], 'started');
      expect(rows[1]['result'], 'failed_or_unknown');
      for (final row in rows) {
        expect(row['agentId'], agent.id);
        expect(row['hostId'], isNull);
        expect(row['operation'], 'terminal_open');
        expect(row['requestId'], rows.first['requestId']);
      }
    },
  );

  test('legacy agent records keep identity and ignore per-agent mode', () async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-mcp-legacy-agent-',
    );
    final key = Uint8List(32);
    const token = 'legacy-token-0123456789abcdef';
    final repo = Repository(directory, key);
    final client = HttpClient();
    McpServer? running;
    addTearDown(() async {
      client.close(force: true);
      await running?.close();
      await directory.delete(recursive: true);
    });
    await _writeVault(directory, key, {
      'hosts': <Object>[],
      'credentials': <String, Object>{},
      'knownHosts': <String, String>{},
      'mcpAgents': [
        {
          'id': 'legacy-agent',
          'name': 'Legacy Agent',
          'token': token,
          'hosts': ['h1'],
          'mode': 'yolo',
        },
      ],
    });
    await repo.load();
    expect(repo.mcpMode, McpMode.approve);
    expect(repo.mcpAgents, hasLength(1));
    expect(repo.mcpAgents.single['mode'], 'yolo');
    final agent = McpAgent.fromJson(repo.mcpAgents.single);
    expect(agent.id, 'legacy-agent');
    expect(agent.name, 'Legacy Agent');
    expect(agent.token, token);
    expect(agent.hostIds, ['h1']);
    expect(agent.toJson().containsKey('mode'), isFalse);

    repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
    var approvals = 0;
    running = McpServer(
      repo,
      approve: (_) async {
        approvals++;
        return false;
      },
      openSession: (host, title, authorize) async =>
          TerminalSession(title, host: host),
    );
    await running.start(port: 0);

    // The old per-agent `mode: yolo` must not bypass the global approve level.
    final (_, denied) = await _call(client, running, token, 'terminal_open', {
      'hostId': 'h1',
    });
    expect(_error(denied), appStrings.mcpErrorNotApproved);
    expect(approvals, 1);

    // Changing the global level takes effect for the same unchanged agent.
    repo.mcpMode = McpMode.yolo;
    final (status, allowed) = await _call(
      client,
      running,
      token,
      'terminal_open',
      {'hostId': 'h1'},
    );
    expect(status, 200);
    expect(allowed['error'], isNull);
    expect(approvals, 1);
  });

  test('legacy mcpListen drops allowedOrigins and missing mcpMode defaults '
      'to approve', () async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-mcp-legacy-listen-',
    );
    final key = Uint8List(32);
    try {
      await _writeVault(directory, key, {
        'hosts': <Object>[],
        'credentials': <String, Object>{},
        'knownHosts': <String, String>{},
        'mcpAutoStart': true,
        'mcpListen': {
          'address': '127.0.0.1',
          'port': 7789,
          'allowedHosts': ['127.0.0.1'],
          'allowedOrigins': ['http://127.0.0.1:7789'],
        },
      });
      final repo = Repository(directory, key);
      await repo.load();
      expect(repo.mcpMode, McpMode.approve);
      expect(repo.mcpAutoStart, isTrue);
      expect(repo.mcpListen['address'], '127.0.0.1');
      expect(repo.mcpListen['port'], 7789);
      expect(repo.mcpListen['allowedHosts'], ['127.0.0.1']);
      expect(repo.mcpListen.containsKey('allowedOrigins'), isFalse);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'the same agent follows the global approve, smart and yolo levels',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-mcp-mode-');
      final repo = Repository(directory, Uint8List(32));
      repo.hosts.add(Host(id: 'h1', name: 'one', address: 'one.test'));
      final agent = McpAgent.create('mode-agent', ['h1']);
      repo.mcpAgents.add(agent.toJson());
      repo.mcpMode = McpMode.yolo;
      final approvals = <String>[];
      final server = McpServer(
        repo,
        approve: (approval) async {
          approvals.add(approval.operation);
          return true;
        },
        openSession: (host, title, authorize) async =>
            TerminalSession(title, host: host),
      );
      final client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await server.close();
        await directory.delete(recursive: true);
      });

      await server.start(port: 0);
      final (_, opened) = await _call(
        client,
        server,
        agent.token,
        'terminal_open',
        {'hostId': 'h1'},
      );
      final sessionId = (_value(opened) as Map)['sessionId'] as String;
      expect(approvals, isEmpty);

      // approve: even a read needs a human decision.
      repo.mcpMode = McpMode.approve;
      final (_, approvedRead) = await _call(
        client,
        server,
        agent.token,
        'terminal_read',
        {'sessionId': sessionId},
      );
      expect(approvedRead['error'], isNull);
      expect(approvals, ['terminal_read']);

      // smart: the same read is automatic, but opening a session still asks.
      repo.mcpMode = McpMode.smart;
      final (_, smartRead) = await _call(
        client,
        server,
        agent.token,
        'terminal_read',
        {'sessionId': sessionId},
      );
      expect(smartRead['error'], isNull);
      expect(approvals, ['terminal_read']);
      final (_, smartOpen) = await _call(
        client,
        server,
        agent.token,
        'terminal_open',
        {'hostId': 'h1'},
      );
      expect(smartOpen['error'], isNull);
      expect(approvals, ['terminal_read', 'terminal_open']);

      // yolo: opening another session no longer asks.
      repo.mcpMode = McpMode.yolo;
      final (_, yoloOpen) = await _call(
        client,
        server,
        agent.token,
        'terminal_open',
        {'hostId': 'h1'},
      );
      expect(yoloOpen['error'], isNull);
      expect(approvals, ['terminal_read', 'terminal_open']);
    },
  );
}
