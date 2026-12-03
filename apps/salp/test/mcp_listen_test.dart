import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/mcp_dialog.dart';

Future<int> _status(
  HttpClient client,
  McpServer server,
  String token, {
  String? host,
  String? origin,
  bool authenticate = true,
}) async {
  final request = await client.postUrl(Uri.parse(server.url));
  if (authenticate) {
    request.headers.set('authorization', 'Bearer $token');
  }
  if (host != null) request.headers.set('host', host);
  if (origin != null) request.headers.set('origin', origin);
  request.write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}));
  final response = await request.close();
  await response.drain<void>();
  return response.statusCode;
}

Future<InternetAddress> _nonLoopbackIPv4() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLoopback: false,
  );
  for (final interface in interfaces) {
    for (final address in interface.addresses) {
      if (!address.isLoopback && !address.isLinkLocal && !address.isMulticast) {
        return address;
      }
    }
  }
  throw StateError('no non-loopback IPv4 interface is available');
}

Widget _app(Widget body) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: body),
);

void main() {
  setUp(() => LocaleController.synchronize(AppLanguage.zh.id));
  tearDown(() => LocaleController.synchronize(AppLanguage.zh.id));

  test('MCP defaults to port 7789 and port 0 binds an actual port', () async {
    expect(McpServer.defaultPort, 7789);
    final directory = await Directory.systemTemp.createTemp('salp-mcp-port-');
    final repo = Repository(directory, Uint8List(32));
    final agent = McpAgent.create('port-agent', []);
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
    final port = Uri.parse(server.url).port;
    expect(port, isNot(0));
    expect(port, greaterThan(0));
    expect(await _status(client, server, agent.token), 200);
  });

  testWidgets('MCP dialog shows the 7789 default when no config was saved', (
    tester,
  ) async {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (host, title, authorize) async =>
          TerminalSession(title, host: host),
    );
    await tester.pumpWidget(_app(McpDialog(repository: repo, server: server)));
    await tester.pumpAndSettle();
    final port = find.widgetWithText(TextField, '端口（0 表示系统分配）');
    expect(port, findsOneWidget);
    expect(tester.widget<TextField>(port).controller!.text, '7789');
    await tester.pumpWidget(const SizedBox());
  });

  test('loopback listener accepts only its derived Host and Origin', () async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-mcp-loopback-',
    );
    final repo = Repository(directory, Uint8List(32));
    final agent = McpAgent.create('loopback-agent', []);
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
    final port = Uri.parse(server.url).port;
    final authority = '127.0.0.1:$port';
    expect(await _status(client, server, agent.token), 200);
    expect(
      await _status(client, server, agent.token, host: 'localhost:$port'),
      200,
    );
    expect(
      await _status(client, server, agent.token, host: 'attacker.test:$port'),
      403,
    );
    expect(
      await _status(client, server, agent.token, host: '127.0.0.1:1'),
      403,
    );
    expect(
      await _status(client, server, agent.token, origin: 'http://$authority'),
      200,
    );
    expect(
      await _status(
        client,
        server,
        agent.token,
        origin: 'http://localhost:$port',
      ),
      200,
    );
    expect(
      await _status(client, server, agent.token, origin: 'https://$authority'),
      403,
    );
    expect(
      await _status(
        client,
        server,
        agent.token,
        origin: 'http://other.test:$port',
      ),
      403,
    );
    // No Origin header: only the Host header decides.
    expect(await _status(client, server, agent.token), 200);
    expect(
      await _status(client, server, agent.token, host: 'other.test:$port'),
      403,
    );
  });

  test('wildcard listener accepts only the configured access Host', () async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-mcp-wildcard-',
    );
    final repo = Repository(directory, Uint8List(32));
    final agent = McpAgent.create('wildcard-agent', []);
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

    await server.start(
      port: 0,
      address: '0.0.0.0',
      allowedHosts: ['127.0.0.1'],
      confirmedNonLoopback: true,
    );
    final port = Uri.parse(server.url).port;
    final authority = '127.0.0.1:$port';
    expect(await _status(client, server, agent.token), 200);
    expect(
      await _status(client, server, agent.token, host: 'localhost:$port'),
      403,
    );
    expect(
      await _status(client, server, agent.token, host: '127.0.0.1:1'),
      403,
    );
    expect(
      await _status(client, server, agent.token, origin: 'http://$authority'),
      200,
    );
    expect(
      await _status(client, server, agent.token, origin: 'https://$authority'),
      403,
    );
    expect(
      await _status(
        client,
        server,
        agent.token,
        origin: 'http://other.test:$port',
      ),
      403,
    );
    expect(await _status(client, server, agent.token), 200);
    expect(
      await _status(client, server, agent.token, host: 'other.test:$port'),
      403,
    );
  });

  test(
    'non-loopback listener accepts its address and configured Host',
    () async {
      final address = await _nonLoopbackIPv4();
      final directory = await Directory.systemTemp.createTemp(
        'salp-mcp-nonloopback-',
      );
      final repo = Repository(directory, Uint8List(32));
      final agent = McpAgent.create('nonloopback-agent', []);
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

      await server.start(
        port: 0,
        address: address.address,
        allowedHosts: ['salp.test'],
        confirmedNonLoopback: true,
      );
      final port = Uri.parse(server.url).port;
      final authority = '${address.address}:$port';
      expect(await _status(client, server, agent.token), 200);
      expect(
        await _status(client, server, agent.token, host: 'salp.test:$port'),
        200,
      );
      expect(
        await _status(client, server, agent.token, host: 'localhost:$port'),
        403,
      );
      expect(
        await _status(
          client,
          server,
          agent.token,
          host: '${address.address}:1',
        ),
        403,
      );
      expect(
        await _status(client, server, agent.token, origin: 'http://$authority'),
        200,
      );
      expect(
        await _status(
          client,
          server,
          agent.token,
          origin: 'http://salp.test:$port',
        ),
        200,
      );
      expect(
        await _status(
          client,
          server,
          agent.token,
          origin: 'https://$authority',
        ),
        403,
      );
      expect(
        await _status(
          client,
          server,
          agent.token,
          origin: 'http://other.test:$port',
        ),
        403,
      );
      expect(
        await _status(client, server, agent.token, host: 'localhost:$port'),
        403,
      );
    },
  );
}
