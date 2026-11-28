import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/host.dart';

void main() {
  test(
    'recent successful connections are bounded, encrypted and local only',
    () async {
      final dir = Directory.systemTemp.createTempSync('salp-recent-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dynamic repo = Repository(dir, Uint8List(32));
      for (var i = 0; i < 52; i++) {
        repo.hosts.add(
          Host(
            id: '$i',
            name: 'Server $i',
            address: 'localhost',
            username: 'test',
          ),
        );
        await repo.recordConnection('$i', 'terminal');
      }
      await repo.recordConnection('2', 'terminal');
      expect(repo.recentConnections.length, 50);
      expect(repo.recentConnections.first.hostId, '2');
      expect(repo.recentConnections.first.count, 2);
      final dynamic reopened = Repository(dir, Uint8List(32));
      await reopened.load();
      expect(reopened.recentConnections.first.hostId, '2');
      expect(
        reopened.syncEntries().keys.any(
          (dynamic key) => key.toString().contains('recent'),
        ),
        isFalse,
      );
      expect(
        File('${dir.path}/vault.salp').readAsStringSync,
        throwsA(isA<FileSystemException>()),
      );
      await reopened.update(
        (Repository draft) => draft.hosts.removeWhere((h) => h.id == '2'),
      );
      expect(
        reopened.recentConnections.any((dynamic r) => r.hostId == '2'),
        isFalse,
      );
    },
  );
}
