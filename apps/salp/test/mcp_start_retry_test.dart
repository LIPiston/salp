import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';

Future<void> waitUntil(bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < const Duration(seconds: 5)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: 'startup did not reach the expected state');
}

void main() {
  late Directory directory;
  late Repository repo;
  late McpServer server;
  ServerSocket? blocker;
  Future<void>? starting;
  var finished = false;
  Object? failure;

  List<File> audits() {
    final auditDirectory = Directory('${directory.path}/mcp-audit');
    return auditDirectory.existsSync()
        ? auditDirectory.listSync().whereType<File>().toList()
        : [];
  }

  void start({int port = 0}) {
    starting = server.start(port: port).then<void>(
      (_) {
        finished = true;
      },
      onError: (Object error) {
        failure = error;
        finished = true;
      },
    );
  }

  Future<void> waitForBackoff() async {
    await waitUntil(() {
      final files = audits();
      return finished ||
          (files.isNotEmpty && files.every((file) => !SessionLog.isActive(file)));
    });
    expect(finished, isFalse, reason: 'a transient bind failure must retry');
    expect(server.running, isFalse);
    expect(audits(), hasLength(1));
  }

  setUp(() {
    directory = Directory.systemTemp.createTempSync('salp-mcp-start-retry-');
    repo = Repository(directory, Uint8List(32));
    server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async =>
          TerminalSession(title, host: host),
    );
    blocker = null;
    starting = null;
    finished = false;
    failure = null;
  });

  tearDown(() async {
    await server.close();
    await starting;
    await blocker?.close();
    directory.deleteSync(recursive: true);
  });

  test('bind failure retries the same port after releasing its audit', () async {
    blocker = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = blocker!.port;
    start(port: port);
    await waitForBackoff();
    await expectLater(server.start(port: 0), throwsStateError);

    await blocker!.close();
    await starting;

    expect(failure, isNull);
    expect(server.running, isTrue);
    expect(Uri.parse(server.url).port, port);
    expect(audits(), hasLength(2));
    expect(audits().where(SessionLog.isActive), hasLength(1));

    final agent = McpAgent.create('retry-client', []);
    repo.mcpAgents.add(agent.toJson());
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse(server.url));
      request.headers.set('authorization', 'Bearer ${agent.token}');
      request.write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}));
      final response = await request.close();
      expect(response.statusCode, 200);
      final body = jsonDecode(await utf8.decoder.bind(response).join()) as Map;
      expect(body['result'], isEmpty);
      expect(body['error'], isNull);
    } finally {
      client.close(force: true);
    }
  });

  test('persistent bind failure stops after 1, 2 and 4 second retries', () async {
    blocker = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final watch = Stopwatch()..start();
    start(port: blocker!.port);
    await starting;

    expect(failure, isA<SocketException>());
    expect(server.running, isFalse);
    expect(audits(), hasLength(4));
    expect(audits().any(SessionLog.isActive), isFalse);
    expect(watch.elapsed, greaterThanOrEqualTo(const Duration(seconds: 7)));
  });

  test('audit I/O failure retries after the obstruction is removed', () async {
    final obstruction = File('${directory.path}/mcp-audit')..createSync();
    start();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(finished, isFalse, reason: 'a transient audit I/O failure must retry');
    obstruction.deleteSync();
    await starting;

    expect(failure, isNull);
    expect(server.running, isTrue);
    expect(audits().where(SessionLog.isActive), hasLength(1));
  });

  test('close cancels backoff promptly and allows a fresh start', () async {
    blocker = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = blocker!.port;
    start(port: port);
    await waitForBackoff();
    await server.close();
    await starting!.timeout(const Duration(milliseconds: 500));

    expect(failure, isA<StateError>());
    expect(server.running, isFalse);
    expect(audits().any(SessionLog.isActive), isFalse);
    await blocker!.close();
    await server.start(port: port);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    expect(server.running, isTrue);
    expect(audits(), hasLength(2));
    expect(audits().where(SessionLog.isActive), hasLength(1));
  });

  test('lock and unlock during backoff cannot revive stale authority', () async {
    blocker = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    start(port: blocker!.port);
    await waitForBackoff();
    repo.locked = true;
    repo.epoch++;
    repo.locked = false;
    repo.epoch++;
    await blocker!.close();
    await starting;

    expect(failure, isA<StateError>());
    expect(server.running, isFalse);
    expect(audits(), hasLength(1));
    expect(audits().any(SessionLog.isActive), isFalse);
  });
}
