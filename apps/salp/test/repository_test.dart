import 'webdav_fixture.dart';

import 'dart:io';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sync.dart';
import 'package:salp/core/sync_service.dart';
import 'package:salp/core/master_password.dart';

void main() {
  test(
    'saved log bookmarks persist locally and stay out of sync entries',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-saved-logs-');
      try {
        final repo = Repository(dir, Uint8List(32));
        const path = '/tmp/salp-saved-log.salp-log';
        await repo.setLogSaved(path, true, repo.epoch);
        expect(repo.savedLogs, contains(path));
        expect(repo.syncEntries(), isEmpty);

        final reopened = Repository(dir, Uint8List(32));
        await reopened.load();
        expect(reopened.savedLogs, contains(path));
        await reopened.setLogSaved(path, false, reopened.epoch);
        expect(reopened.savedLogs, isEmpty);
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'sync backup restore is local, authenticated, atomic and undoable',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-sync-restore-');
      try {
        final repo = Repository(dir, Uint8List(32));
        repo.masterPassword = await MasterPassword.create('restore-password');
        repo.snippets['current'] = 'current secret';
        repo.syncBase = {'snippet:base': 'server-known'};
        repo.syncEndpoint = 'https://dav.invalid/vault';
        final pin = (await SyncVault.create({}, 'master-password')).keyPin;
        repo.syncKeyPin = pin;
        repo.knownHosts['example:22'] = 'pinned-key';
        repo.mcpAgents.add({'id': 'agent-kept'});
        repo.syncBackup = {
          'local': {'snippet:old': 'old secret'},
          'remote': {'snippet:remote': 'remote secret'},
        };
        await repo.save();
        final current = repo.syncEntries(), backup = repo.syncBackup;
        Future<void> restore(String password) => repo.restoreSyncBackup(
          version: 'local',
          password: password,
          authority: repo.epoch,
          expectedEntries: current,
          expectedBackup: backup,
        );
        await expectLater(restore('wrong-password'), throwsStateError);
        expect(repo.snippets, {'current': 'current secret'});
        await restore('restore-password');
        expect(repo.snippets, {'old': 'old secret'});
        expect(repo.syncBackup['undo'], current);
        expect(repo.syncBase, {'snippet:base': 'server-known'});
        expect(repo.syncEndpoint, 'https://dav.invalid/vault');
        expect(repo.syncKeyPin, pin);
        expect(repo.knownHosts, {'example:22': 'pinned-key'});
        expect(repo.mcpAgents.single['id'], 'agent-kept');
        final reopened = Repository(dir, Uint8List(32));
        await reopened.load();
        expect(reopened.snippets, {'old': 'old secret'});
        expect(reopened.syncKeyPin, pin);
        final disk = String.fromCharCodes(
          await File('${dir.path}/vault.salp').readAsBytes(),
        );
        expect(disk, isNot(contains('old secret')));
        expect(disk, isNot(contains('current secret')));
        await reopened.restoreSyncBackup(
          version: 'undo',
          password: 'restore-password',
          authority: reopened.epoch,
          expectedEntries: reopened.syncEntries(),
          expectedBackup: reopened.syncBackup,
        );
        expect(reopened.snippets, {'current': 'current secret'});
        await expectLater(
          restore('restore-password'),
          throwsStateError,
          reason: 'preview cannot replace a later committed change',
        );
        final latest = repo.syncEntries(), latestBackup = repo.syncBackup;
        repo.epoch++;
        await expectLater(
          repo.restoreSyncBackup(
            version: 'remote',
            password: 'restore-password',
            authority: repo.epoch - 1,
            expectedEntries: latest,
            expectedBackup: latestBackup,
          ),
          throwsStateError,
        );
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test('sync applies validated data with credentials and retains an encrypted conflict backup', () async {
    final dir = await Directory.systemTemp.createTemp('salp-sync-repo-');
    try {
      final repo = Repository(dir, Uint8List(32));
      await repo.upsert(
        Host(id: 'one', name: 'local', address: 'local.test'),
        const Credential(password: 'secret-local'),
      );
      final before = repo.syncEntries();
      final pin = (await SyncVault.create({}, 'master-password')).keyPin;
      final remote = {
        'host:one': {
          'host': Host(
            id: 'one',
            name: 'remote',
            address: 'remote.test',
          ).toJson(),
          'credential': const Credential(password: 'secret-remote').toJson(),
        },
      };
      await repo.applySync(
        remote,
        base: remote,
        endpoint: 'https://dav.test/vault',
        backup: {'local': before, 'remote': remote},
        authority: repo.epoch,
        keyPin: pin,
      );
      final reopened = Repository(dir, Uint8List(32));
      await reopened.load();
      expect(reopened.hosts.single.name, 'remote');
      expect(reopened.credentials['one']!.password, 'secret-remote');
      expect(reopened.syncBackup['local'], before);
      expect(reopened.syncBase, remote);
      expect(reopened.syncKeyPin, pin);
      final disk = String.fromCharCodes(
        await File('${dir.path}/vault.salp').readAsBytes(),
      );
      expect(disk.contains('secret-local'), false);
      expect(disk.contains('secret-remote'), false);
      await expectLater(
        repo.applySync(
          {
            'host:bad': {
              'host': {'id': 'bad'},
            },
          },
          base: {},
          endpoint: '',
          backup: {},
          authority: repo.epoch,
          keyPin: '',
        ),
        throwsA(anything),
      );
      expect(repo.hosts.single.name, 'remote');
      repo.epoch++;
      await expectLater(
        repo.applySync(
          before,
          base: {},
          endpoint: '',
          backup: {},
          authority: repo.epoch - 1,
          keyPin: '',
        ),
        throwsStateError,
      );
      expect(repo.hosts.single.name, 'remote');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('sync key pin persists across reopen and backup restore', () async {
    final dir = await Directory.systemTemp.createTemp('salp-sync-pin-');
    try {
      final pin = (await SyncVault.create({}, 'pin-password')).keyPin;
      final repo = Repository(dir, Uint8List(32));
      repo.masterPassword = await MasterPassword.create('restore-password');
      repo.snippets['current'] = 'current secret';
      repo.syncBase = {'snippet:base': 'server-known'};
      repo.syncEndpoint = 'https://dav.invalid/vault';
      repo.syncKeyPin = pin;
      repo.syncBackup = {
        'local': {'snippet:old': 'old secret'},
      };
      await repo.save();
      final reopened = Repository(dir, Uint8List(32));
      await reopened.load();
      expect(reopened.syncKeyPin, pin);
      await reopened.restoreSyncBackup(
        version: 'local',
        password: 'restore-password',
        authority: reopened.epoch,
        expectedEntries: reopened.syncEntries(),
        expectedBackup: reopened.syncBackup,
      );
      expect(reopened.snippets, {'old': 'old secret'});
      expect(reopened.syncKeyPin, pin);
      expect(reopened.syncBase, {'snippet:base': 'server-known'});
      expect(reopened.syncEndpoint, 'https://dav.invalid/vault');
      final again = Repository(dir, Uint8List(32));
      await again.load();
      expect(again.syncKeyPin, pin);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test(
    'applySync rejects missing or malformed key pin for a bound endpoint',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'salp-sync-pin-validation-',
      );
      try {
        final pin = (await SyncVault.create({}, 'pin-password')).keyPin;
        final repo = Repository(dir, Uint8List(32));
        Future<void> apply({
          required String endpoint,
          required String keyPin,
        }) => repo.applySync(
          {},
          base: {},
          endpoint: endpoint,
          backup: {},
          authority: repo.epoch,
          keyPin: keyPin,
        );
        await expectLater(
          apply(endpoint: 'https://dav.test/vault', keyPin: ''),
          throwsA(anything),
        );
        await expectLater(
          apply(
            endpoint: 'https://dav.test/vault',
            keyPin: List.filled(64, 'A').join(),
          ),
          throwsA(anything),
        );
        await expectLater(
          apply(endpoint: 'https://dav.test/vault', keyPin: pin.substring(1)),
          throwsA(anything),
        );
        await expectLater(apply(endpoint: '', keyPin: pin), throwsA(anything));
        expect(repo.syncEndpoint, '');
        expect(repo.syncKeyPin, '');
        await apply(endpoint: 'https://dav.test/vault', keyPin: pin);
        expect(repo.syncEndpoint, 'https://dav.test/vault');
        expect(repo.syncKeyPin, pin);
        await apply(endpoint: '', keyPin: '');
        expect(repo.syncEndpoint, '');
        expect(repo.syncKeyPin, '');
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test('sync excludes concurrent password changes and rejects stale password previews', () async {
    final dir = await Directory.systemTemp.createTemp('salp-sync-concurrent-');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final entered = Completer<void>(), release = Completer<void>();
    var gets = 0;
    server.listen((request) async {
      if (request.method == 'GET' && gets++ == 0) {
        entered.complete();
        await release.future;
      }
      request.response.statusCode = 404;
      await request.response.close();
    });
    final client = WebDavClient(
      Uri.parse('http://127.0.0.1:${server.port}/vault'),
      '',
      '',
    );
    try {
      final repo = Repository(dir, Uint8List(32));
      repo.masterPassword = await MasterPassword.create('original-password');
      await repo.save();
      final service = SyncService(repo, client);
      final pending = service.prepare('original-password');
      await entered.future;
      await expectLater(
        changeMasterPassword(repo, 'original-password', 'changed-password'),
        throwsStateError,
      );
      release.complete();
      final prepared = await pending;
      await changeMasterPassword(repo, 'original-password', 'changed-password');
      await expectLater(
        service.commit(prepared, {}),
        throwsStateError,
        reason: 'an old preview must not upload with the previous password',
      );
      expect(repo.syncBackup, isEmpty);
      expect(
        await MasterPassword.verify('changed-password', repo.masterPassword!),
        true,
      );
      prepared.forget();
    } finally {
      if (!release.isCompleted) release.complete();
      client.close();
      await server.close(force: true);
      await dir.delete(recursive: true);
    }
  });

  test('two actual clients sync independent edits and keep delete/edit conflicts until selected', () async {
    final dir = await Directory.systemTemp.createTemp('salp-sync-clients-');
    final server = await startWebDavFixture();
    final uri = Uri.parse('http://127.0.0.1:${server.port}/vault');
    final ca = WebDavClient(uri, 'u', 'p'), cb = WebDavClient(uri, 'u', 'p');
    try {
      final a = Repository(
        await Directory('${dir.path}/a').create(),
        Uint8List(32),
      );
      final b = Repository(
        await Directory('${dir.path}/b').create(),
        Uint8List(32),
      );
      a.masterPassword = await MasterPassword.create('master-password');
      b.masterPassword = await MasterPassword.create('master-password');
      a.webDav = {'url': uri.toString(), 'username': 'u', 'password': 'p'};
      b.webDav = {...a.webDav};
      final sa = SyncService(a, ca), sb = SyncService(b, cb);
      a.snippets['shared'] = 'original';
      await sa.commit(await sa.prepare('master-password'), {});
      await sb.commit(await sb.prepare('master-password'), {});
      expect(b.snippets['shared'], 'original');
      a.snippets['left'] = 'one';
      b.snippets['right'] = 'two';
      await sa.commit(await sa.prepare('master-password'), {});
      await sb.commit(await sb.prepare('master-password'), {});
      expect(b.snippets, {'shared': 'original', 'left': 'one', 'right': 'two'});
      a.snippets.remove('shared');
      await sa.commit(await sa.prepare('master-password'), {});
      b.snippets['shared'] = 'edited';
      final conflict = await sb.prepare('master-password');
      expect(conflict.merge.conflicts.single.key, 'snippet:shared');
      expect(b.snippets['shared'], 'edited');
      await expectLater(sb.commit(conflict, {}), throwsStateError);
      await sb.commit(conflict, {'snippet:shared': SyncChoice.local});
      expect(b.snippets['shared'], 'edited');
      final stale = await sb.prepare('master-password');
      b.epoch += 2;
      await expectLater(sb.commit(stale, {}), throwsStateError);
      await expectLater(
        sb.prepare('wrong-password'),
        throwsA(isA<SyncException>()),
      );
      expect(b.snippets['shared'], 'edited');
      await changeMasterPassword(a, 'master-password', 'new-master-password');
      expect(
        await MasterPassword.verify('new-master-password', a.masterPassword!),
        true,
      );
      await expectLater(
        sb.prepare('master-password'),
        throwsA(isA<SyncException>()),
      );
      final adoption = await sb.prepare(
        'new-master-password',
        localPassword: 'master-password',
      );
      await sb.commit(adoption, {});
      expect(
        await MasterPassword.verify('new-master-password', b.masterPassword!),
        true,
      );
      expect(b.snippets['shared'], 'edited');
    } finally {
      ca.close();
      cb.close();
      await server.close(force: true);
      await dir.delete(recursive: true);
    }
  });

  test(
    'encrypted repository survives reopen without plaintext credentials',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-repo-test-');
      try {
        final repo = Repository(dir, Uint8List(32));
        await repo.upsert(
          Host(id: 'one', name: '生产', address: 'example.test'),
          const Credential(password: 'never-plaintext-123'),
        );
        expect(
          String.fromCharCodes(
            await File('${dir.path}/vault.salp').readAsBytes(),
          ).contains('never-plaintext-123'),
          false,
        );
        final reopened = Repository(dir, Uint8List(32));
        await reopened.load();
        expect(reopened.hosts.single.name, '生产');
        expect(reopened.credentials['one']!.password, 'never-plaintext-123');
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
}
