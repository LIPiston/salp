import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';

Future<void> writeVault(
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
  test('MCP startup defaults off and old vaults stay compatible', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-old-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      expect(repository.mcpAutoStart, isFalse);
      expect(repository.mcpListen, isEmpty);

      await writeVault(directory, key, {
        'hosts': <Object>[],
        'credentials': <String, Object>{},
        'knownHosts': <String, String>{},
      });
      await repository.load();
      expect(repository.mcpAutoStart, isFalse);
      expect(repository.mcpListen, isEmpty);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'MCP startup intent and listen config persist locally, not in sync',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-mcp-save-');
      final key = Uint8List(32);
      try {
        final repository = Repository(directory, key)..snippets['keep'] = 'ok';
        final syncBefore = jsonEncode(repository.syncEntries());
        final listen = <String, dynamic>{
          'address': '127.0.0.1',
          'port': 0,
          'allowedHosts': <String>[],
          'allowedOrigins': <String>['http://127.0.0.1:4321'],
        };
        await repository.setMcpStartup(true, listen, repository.epoch);

        expect(repository.mcpAutoStart, isTrue);
        expect(repository.mcpListen['address'], '127.0.0.1');
        expect(repository.mcpListen['port'], 0);
        expect(repository.mcpListen['allowedOrigins'], [
          'http://127.0.0.1:4321',
        ]);
        expect(
          repository.mcpListen.containsKey('confirmedNonLoopback'),
          isFalse,
        );
        expect(jsonEncode(repository.syncEntries()), syncBefore);

        final reopened = Repository(directory, key);
        await reopened.load();
        expect(reopened.mcpAutoStart, isTrue);
        expect(reopened.mcpListen['address'], '127.0.0.1');
        expect(reopened.syncEntries().keys, ['snippet:keep']);

        final disk = String.fromCharCodes(
          await File('${directory.path}/vault.salp').readAsBytes(),
        );
        expect(disk, isNot(contains('127.0.0.1')));
        expect(disk, isNot(contains('http://127.0.0.1:4321')));
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('disabling MCP startup keeps the last listen config', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-off-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      final listen = <String, dynamic>{
        'address': '127.0.0.1',
        'port': 4321,
        'allowedHosts': <String>[],
        'allowedOrigins': <String>[],
      };
      await repository.setMcpStartup(true, listen, repository.epoch);
      await repository.setMcpStartup(
        false,
        repository.mcpListen,
        repository.epoch,
      );
      expect(repository.mcpAutoStart, isFalse);
      expect(repository.mcpListen['port'], 4321);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('disabling can drop an unreadable saved listen config', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-drop-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key)
        ..mcpAutoStart = true
        ..mcpListen = <String, dynamic>{
          'address': '127.0.0.1',
          'port': 0,
          'token': 'unreadable',
        };
      await repository.setMcpStartup(
        false,
        repository.mcpListen,
        repository.epoch,
      );
      expect(repository.mcpAutoStart, isFalse);
      expect(repository.mcpListen, isEmpty);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('MCP startup rejects unknown or sensitive fields', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-bad-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      await expectLater(
        repository.setMcpStartup(true, <String, dynamic>{
          'address': '127.0.0.1',
          'port': 0,
          'confirmedNonLoopback': true,
        }, repository.epoch),
        throwsFormatException,
      );
      await expectLater(
        repository.setMcpStartup(true, <String, dynamic>{
          'address': '127.0.0.1',
          'port': 0,
          'token': 'secret-agent-token',
        }, repository.epoch),
        throwsFormatException,
      );
      expect(repository.mcpAutoStart, isFalse);
      expect(repository.mcpListen, isEmpty);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('MCP startup requires an unlocked current epoch', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-auth-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      final listen = <String, dynamic>{
        'address': '127.0.0.1',
        'port': 0,
        'allowedHosts': <String>[],
        'allowedOrigins': <String>[],
      };
      repository.locked = true;
      await expectLater(
        repository.setMcpStartup(true, listen, repository.epoch),
        throwsStateError,
      );
      repository.locked = false;
      await expectLater(
        repository.setMcpStartup(true, listen, repository.epoch - 1),
        throwsStateError,
      );
      expect(repository.mcpAutoStart, isFalse);
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
