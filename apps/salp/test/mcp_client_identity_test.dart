import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/repository.dart';

void main() {
  setUp(() => HttpOverrides.global = null);
  test(
    'same-token clients keep independent authenticated initialize identities',
    () async {
      final dir = Directory.systemTemp.createTempSync('salp-mcp-client-');
      final repo = Repository(dir, Uint8List(32));
      repo.hosts.add(Host(id: 'host', name: 'fixture', address: 'localhost'));
      final agent = McpAgent.create('Configured agent', [
        'host',
      ], mode: McpMode.yolo);
      final other = McpAgent.create('Other', ['host'], mode: McpMode.yolo);
      repo.mcpAgents.addAll([agent.toJson(), other.toJson()]);
      final labels = <String>[];
      final server = McpServer(
        repo,
        approve: (_) async => false,
        openSession: (h, label, check) async {
          check();
          labels.add(label);
          return TerminalSession(label, host: h);
        },
      );
      final http = HttpClient();
      Future<(Map, String?)> call(
        String method,
        Map params, {
        String? context,
        String? token,
      }) async {
        final req = await http.postUrl(Uri.parse(server.url));
        req.headers.set('authorization', 'Bearer ${token ?? agent.token}');
        if (context != null) req.headers.set('Mcp-Session-Id', context);
        req.write(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 1,
            'method': method,
            'params': params,
          }),
        );
        final res = await req.close();
        return (
          jsonDecode(await utf8.decoder.bind(res).join()) as Map,
          res.headers.value('Mcp-Session-Id'),
        );
      }

      try {
        await server.start();
        final a = await call('initialize', {
          'clientInfo': {'name': 'Alpha', 'version': '1.2'},
        });
        final b = await call('initialize', {
          'clientInfo': {'name': 'Beta', 'version': '2.0'},
        });
        expect(a.$2, isNotNull);
        expect(b.$2, isNot(a.$2));
        final args = {
          'name': 'terminal_open',
          'arguments': {'hostId': 'host'},
        };
        await call('tools/call', args, context: a.$2);
        await call('tools/call', args, context: b.$2);
        await call('tools/call', args);
        expect(labels, [
          'Alpha 1.2 · fixture',
          'Beta 2.0 · fixture',
          'Configured agent · fixture',
        ]);
        expect(
          (await call(
            'tools/call',
            args,
            context: a.$2,
            token: other.token,
          )).$1['error'],
          isNotNull,
        );
        repo.epoch++;
        expect(
          (await call('tools/call', args, context: a.$2)).$1['error'],
          isNotNull,
        );
        expect(labels.length, 3);
      } finally {
        http.close(force: true);
        await server.close();
        dir.deleteSync(recursive: true);
      }
    },
  );
}
