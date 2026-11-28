import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sync.dart';
import 'package:salp/core/sync_service.dart';

void main() {
  final fixture = Platform.environment['SALP_WEBDAV_FIXTURE'];
  test('WsgiDAV complete staged payload and interrupted commit cannot publish', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/commit.salp',
    );
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final vault = await SyncVault.create({
        'snippet:old': 'kept',
      }, 'fixture-master-password');
      await client.put(vault.bytes, etag: null);
      final before = (await client.fetch())!;
      final next = await vault.seal({
        'snippet:new': 'not published',
      }, 'fixture-master-password');
      await File('$fixture/fault.json').writeAsString(
        jsonEncode({
          'path': 'commit.salp.salp-revisions/c-',
          'mode': 'interrupt',
        }),
      );
      await expectLater(
        client.put(next.bytes, etag: before.etag),
        throwsA(anything),
      );
      expect(
        (await client.fetch())!.bytes,
        vault.bytes,
        reason: 'a complete staging object without a complete commit must stay invisible',
      );
      expect((await client.fetch())!.etag, before.etag);
      await client.put(next.bytes, etag: before.etag);
      expect((await client.fetch())!.bytes, next.bytes);
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV missing committed object never falls back to an older vault', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/missing.salp',
    );
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final vault = await SyncVault.create({
        'snippet:old': 'old',
      }, 'fixture-master-password');
      await client.put(vault.bytes, etag: null);
      final next = await vault.seal({
        'snippet:new': 'new',
      }, 'fixture-master-password');
      await client.put(next.bytes, etag: (await client.fetch())!.etag);
      final id = (await client.fetch())!.branches.single.id;
      await File('$fixture/share/missing.salp.salp-revisions/r-$id').delete();
      await expectLater(client.fetch(), throwsA(isA<SyncException>()));
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV exclusive lock blocks a second client during upload', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/locked.salp',
    );
    final a = WebDavClient(uri, 'fixture', 'fixture-only-password');
    final b = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final old = await SyncVault.create({
        'snippet:old': 'old',
      }, 'fixture-master-password');
      await a.put(old.bytes, etag: null);
      final etag = (await a.fetch())!.etag;
      final next = await old.seal({
        'snippet:new': 'new',
      }, 'fixture-master-password');
      for (final name in ['fault-started', 'fault-release']) {
        final file = File('$fixture/$name');
        if (await file.exists()) await file.delete();
      }
      await File('$fixture/fault.json').writeAsString(
        jsonEncode({'path': 'locked.salp.salp-revisions/r-', 'mode': 'pause'}),
      );
      final pending = a.put(next.bytes, etag: etag);
      for (
        var i = 0;
        !await File('$fixture/fault-started').exists() && i < 200;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(await File('$fixture/fault-started').exists(), true);
      expect((await b.fetch())!.bytes, old.bytes);
      await expectLater(
        b.put(old.bytes, etag: etag),
        throwsA(isA<SyncRemoteChanged>()),
      );
      await File('$fixture/fault-release').writeAsString('resume');
      await pending;
      expect((await b.fetch())!.bytes, next.bytes);
    } finally {
      await File('$fixture/fault-release').writeAsString('resume');
      a.close();
      b.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV legacy migration interruption retries and late legacy edits remain conflicts', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/legacy.salp',
    );
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final old = await SyncVault.create({
        'snippet:old': 'kept',
      }, 'fixture-master-password');
      final next = await old.seal({
        'snippet:new': 'new',
      }, 'fixture-master-password');
      final original = File('$fixture/share/legacy.salp');
      await original.writeAsBytes(old.bytes);
      final before = (await client.fetch())!;
      await client.put(next.bytes, etag: before.etag);
      expect(
        await original.readAsBytes(),
        old.bytes,
        reason: 'migration must never write the legacy URL',
      );
      final afterMigration = (await client.fetch())!;
      final interrupted = await next.seal({
        'snippet:interrupted': 'not published',
      }, 'fixture-master-password');
      await File('$fixture/fault.json').writeAsString(
        jsonEncode({
          'path': 'legacy.salp.salp-revisions/r-',
          'mode': 'interrupt',
        }),
      );
      await expectLater(
        client.put(interrupted.bytes, etag: afterMigration.etag),
        throwsA(anything),
      );
      expect(await original.readAsBytes(), old.bytes);
      expect((await client.fetch())!.bytes, next.bytes);
      await client.put(next.bytes, etag: (await client.fetch())!.etag);
      expect(await original.readAsBytes(), old.bytes);
      expect((await client.fetch())!.bytes, next.bytes);
      final late = await old.seal({
        'snippet:late': 'late old client',
      }, 'fixture-master-password');
      await original.writeAsBytes(late.bytes);
      final fork = (await client.fetch())!;
      expect(fork.branches, hasLength(2));
      final contents = await Future.wait(
        fork.branches.map(
          (branch) => SyncVault.open(branch.bytes, 'fixture-master-password'),
        ),
      );
      expect(
        contents.map((vault) => vault.entries).toList(),
        containsAll([
          {'snippet:new': 'new'},
          {'snippet:late': 'late old client'},
        ]),
      );
      final merged = await old.seal({
        'snippet:new': 'new',
        'snippet:late': 'late old client',
      }, 'fixture-master-password');
      await client.put(merged.bytes, etag: fork.etag);
      expect((await client.fetch())!.branches, hasLength(1));
      expect(
        await original.readAsBytes(),
        late.bytes,
        reason:
            'resolving a late legacy branch must preserve the legacy URL too',
      );
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV committed object corruption never falls back to an older vault', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/corruption.salp',
    );
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final old = await SyncVault.create({
        'snippet:old': 'old',
      }, 'fixture-master-password');
      await client.put(old.bytes, etag: null);
      final before = (await client.fetch())!;
      final next = await old.seal({
        'snippet:new': 'new',
      }, 'fixture-master-password');
      await client.put(next.bytes, etag: before.etag);
      final head = (await client.fetch())!.branches.single.id;
      await File('$fixture/share/corruption.salp.salp-revisions/r-$head')
          .writeAsBytes([0, 1, 2]);
      await expectLater(client.fetch(), throwsA(isA<SyncException>()));
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV keeps a local deletion protected across fork branches', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/delete-fork.salp',
    );
    final pass = 'fixture-master-password';
    final base = await SyncVault.create({}, pass);
    final left = await base.seal({'snippet:key': 'A'}, pass);
    final right = await base.seal({'snippet:key': 'B'}, pass);
    final branches = await _seedFork(
      Directory('$fixture/share'),
      'delete-fork.salp',
      base.bytes,
      [
        (label: 'A', bytes: left.bytes, value: 'A'),
        (label: 'B', bytes: right.bytes, value: 'B'),
      ],
    );
    final repoDir = await Directory('$fixture/delete-repo').create();
    final repo = Repository(repoDir, Uint8List(32))
      ..syncBase = {'snippet:key': branches.first.value}
      ..syncEndpoint = uri.toString()
      ..syncKeyPin = base.keyPin;
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final service = SyncService(repo, client);
      final prepared = await service.prepare(pass);
      expect(prepared.merge.conflicts, isEmpty);
      prepared.acceptBranch({});
      expect(prepared.merge.conflicts.map((conflict) => conflict.key), [
        'snippet:key',
      ]);
      expect(prepared.merge.conflicts.single.local, isNull);
      expect(prepared.merge.conflicts.single.remote, branches.last.value);
      await service.commit(prepared, {'snippet:key': SyncChoice.local});
      expect(repo.snippets, isEmpty);
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV asks again when a chosen branch differs from a later branch', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/choice-fork.salp',
    );
    const pass = 'fixture-master-password';
    final base = await SyncVault.create({'snippet:key': 'root'}, pass);
    late SyncVault left, right, rootHead;
    late List<({String label, String id, String value})> ordered;
    do {
      left = await base.seal({'snippet:key': 'A'}, pass);
      right = await base.seal({'snippet:key': 'B'}, pass);
      rootHead = await base.seal(base.entries, pass);
      ordered = _sortForkBranches([
        (label: 'A', bytes: left.bytes, value: 'A'),
        (label: 'B', bytes: right.bytes, value: 'B'),
        (label: 'root', bytes: rootHead.bytes, value: 'root'),
      ], base.bytes);
    } while (ordered.last.label != 'root');
    final branches = await _seedFork(
      Directory('$fixture/share'),
      'choice-fork.salp',
      base.bytes,
      [
        (label: 'A', bytes: left.bytes, value: 'A'),
        (label: 'B', bytes: right.bytes, value: 'B'),
        (label: 'root', bytes: rootHead.bytes, value: 'root'),
      ],
    );
    final repo = Repository(
      await Directory('$fixture/choice-repo').create(),
      Uint8List(32),
    )
      ..snippets['key'] = branches.first.value
      ..syncBase = {'snippet:key': branches.first.value}
      ..syncEndpoint = uri.toString()
      ..syncKeyPin = base.keyPin;
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final service = SyncService(repo, client);
      final prepared = await service.prepare(pass);
      expect(prepared.merge.conflicts, isEmpty);
      prepared.acceptBranch({});
      expect(prepared.merge.conflicts.single.key, 'snippet:key');
      prepared.acceptBranch({'snippet:key': SyncChoice.local});
      expect(prepared.merge.conflicts.single.key, 'snippet:key');
      expect(prepared.merge.conflicts.single.local, branches.first.value);
      expect(prepared.merge.conflicts.single.remote, 'root');
      await service.commit(prepared, {'snippet:key': SyncChoice.local});
      expect(repo.snippets, {'key': branches.first.value});
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV rejects an unrelated fork ancestor even with the same password', () async {
    const password = 'fixture-master-password';
    final ancestor = await SyncVault.create({
      'snippet:key': 'ancestor',
    }, password);
    final left = await SyncVault.create({'snippet:key': 'left'}, password);
    final right = await left.seal({'snippet:key': 'right'}, password);
    await _seedFork(
      Directory('$fixture/share'),
      'unrelated-ancestor.salp',
      ancestor.bytes,
      [
        (label: 'left', bytes: left.bytes, value: 'left'),
        (label: 'right', bytes: right.bytes, value: 'right'),
      ],
    );
    final repo = Repository(
      await Directory('$fixture/unrelated-ancestor-repo').create(),
      Uint8List(32),
    )..snippets['local'] = 'preserved';
    final client = WebDavClient(
      Uri.parse(
        'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/unrelated-ancestor.salp',
      ),
      'fixture',
      'fixture-only-password',
    );
    try {
      await expectLater(
        SyncService(repo, client).prepare(password),
        throwsA(isA<SyncException>()),
      );
      expect(repo.snippets, {'local': 'preserved'});
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV merges fork descendants after master password rotation', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/rotated-fork.salp',
    );
    const previous = 'fixture-master-password';
    const next = 'fixture-new-master-password';
    final base = await SyncVault.create({'snippet:key': 'base'}, previous);
    final rotated = await base.seal(base.entries, next);
    final left = await rotated.seal({'snippet:key': 'A'}, next);
    final right = await rotated.seal({'snippet:key': 'B'}, next);
    final branches = await _seedFork(
      Directory('$fixture/share'),
      'rotated-fork.salp',
      base.bytes,
      [
        (label: 'A', bytes: left.bytes, value: 'A'),
        (label: 'B', bytes: right.bytes, value: 'B'),
      ],
    );
    final repo = Repository(
      await Directory('$fixture/rotated-repo').create(),
      Uint8List(32),
    )..masterPassword = await MasterPassword.create(next);
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final service = SyncService(repo, client);
      final prepared = await service.prepare(next);
      expect(prepared.merge.conflicts, isEmpty);
      prepared.acceptBranch({});
      expect(prepared.merge.conflicts.single.key, 'snippet:key');
      await service.commit(prepared, {'snippet:key': SyncChoice.local});
      expect(repo.snippets, {'key': branches.first.value});
      expect((await client.fetch())!.branches, hasLength(1));
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  for (final stage in ['r-', 'c-']) {
    test(
      'WsgiDAV retries interrupted first legacy migration at $stage',
      () async {
        final name = 'first-migration-$stage.salp';
        final uri = Uri.parse(
          'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/$name',
        );
        final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
        try {
          final old = await SyncVault.create({
            'snippet:old': 'preserved legacy',
          }, 'fixture-master-password');
          final next = await old.seal({
            'snippet:new': 'published after retry',
          }, 'fixture-master-password');
          final original = File('$fixture/share/$name');
          await original.writeAsBytes(old.bytes);
          final before = (await client.fetch())!;
          await File('$fixture/fault.json').writeAsString(
            jsonEncode({
              'path': '$name.salp-revisions/$stage',
              'mode': 'interrupt',
            }),
          );
          await expectLater(
            client.put(next.bytes, etag: before.etag),
            throwsA(anything),
          );
          final interruptedPath = await File('$fixture/fault-path')
              .readAsString();
          final partial = File('$fixture/share$interruptedPath');
          final partialBytes = await partial.readAsBytes();
          expect((await client.fetch())!.bytes, old.bytes);
          await client.put(next.bytes, etag: (await client.fetch())!.etag);
          expect((await client.fetch())!.bytes, next.bytes);
          expect((await client.fetch())!.branches, hasLength(1));
          expect(await original.readAsBytes(), old.bytes);
          expect(
            await partial.readAsBytes(),
            partialBytes,
            reason: 'retries must abandon partial immutable objects',
          );
        } finally {
          client.close();
        }
      },
      skip: fixture == null ? 'Run tool/verify_webdav.py' : false,
    );
  }
  test('WsgiDAV expired upload creates recoverable branches without losing either client', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/lease.salp',
    );
    final a = WebDavClient(uri, 'fixture', 'fixture-only-password');
    final b = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final vault = await SyncVault.create({
        'snippet:shared': 'base',
      }, 'fixture-master-password');
      await a.put(vault.bytes, etag: null);
      final before = (await a.fetch())!;
      final left = await vault.seal({
        'snippet:shared': 'left',
        'snippet:a': 'kept A',
      }, 'fixture-master-password');
      final right = await vault.seal({
        'snippet:shared': 'right',
        'snippet:b': 'kept B',
      }, 'fixture-new-password');
      for (final name in ['fault-started', 'fault-release']) {
        final file = File('$fixture/$name');
        if (await file.exists()) await file.delete();
      }
      await File('$fixture/fault.json').writeAsString(
        jsonEncode({'path': 'lease.salp.salp-revisions/c-', 'mode': 'expire'}),
      );
      final late = a.put(left.bytes, etag: before.etag);
      final lateResult = expectLater(late, throwsA(isA<SyncRemoteChanged>()));
      for (
        var i = 0;
        !await File('$fixture/fault-started').exists() && i < 200;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(await File('$fixture/fault-started').exists(), true);
      await b.put(right.bytes, etag: before.etag);
      await File('$fixture/fault-release').writeAsString('resume');
      await lateResult;
      final heads = (await b.fetch())!;
      expect(heads.branches, hasLength(2));
      final repo = Repository(
        await Directory('$fixture/lease-repo').create(),
        Uint8List(32),
      );
      repo.masterPassword = await MasterPassword.create(
        'fixture-master-password',
      );
      final service = SyncService(repo, b);
      final prepared = await service.prepare(
        'fixture-new-password',
        localPassword: 'fixture-master-password',
      );
      expect(prepared.remainingBranches, 1);
      await expectLater(service.commit(prepared, {}), throwsStateError);
      prepared.acceptBranch({});
      expect(prepared.remainingBranches, 0);
      expect(prepared.merge.conflicts.single.key, 'snippet:shared');
      await service.commit(prepared, {'snippet:shared': SyncChoice.local});
      expect(repo.snippets['a'], 'kept A');
      expect(repo.snippets['b'], 'kept B');
      expect(repo.syncBackup['remoteBranchIds'], hasLength(2));
      expect(repo.syncBackup['remote'], isA<Map>());
      expect(repo.syncBackup['remote:1'], isA<Map>());
      expect((await b.fetch())!.branches, hasLength(1));
    } finally {
      await File('$fixture/fault-release').writeAsString('resume');
      a.close();
      b.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV interrupted replacement keeps the last complete encrypted vault', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/interrupt.salp',
    );
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    final reader = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final old = await SyncVault.create({
        'snippet:old': 'kept',
      }, 'fixture-master-password');
      await client.verifyConditionalWrites();
      await client.put(old.bytes, etag: null);
      final before = (await client.fetch())!;
      final next = await old.seal({
        'snippet:new': 'must-not-replace-old',
      }, 'fixture-master-password');
      await File('$fixture/fault.json').writeAsString(
        jsonEncode({'path': 'interrupt.salp', 'mode': 'interrupt'}),
      );
      await expectLater(
        client.put(next.bytes, etag: before.etag),
        throwsA(anything),
      );
      expect(await File('$fixture/fault-path').exists(), true);
      final remote = (await reader.fetch())!;
      expect(
        remote.bytes,
        old.bytes,
        reason: 'a partial PUT must never become the published vault',
      );
      expect(
        (await SyncVault.open(remote.bytes, 'fixture-master-password')).entries,
        {'snippet:old': 'kept'},
      );
    } finally {
      client.close();
      reader.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
  test('WsgiDAV real authentication, encrypted two-client sync, stale ETag and backup restore', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/vault.salp',
    );
    final wrong = WebDavClient(uri, 'fixture', 'wrong-password');
    final first = WebDavClient(uri, 'fixture', 'fixture-only-password');
    final second = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      await expectLater(wrong.fetch(), throwsA(isA<SyncException>()));
      await first.verifyConditionalWrites();
      final a = Repository(
        await Directory('$fixture/a').create(),
        Uint8List(32),
      );
      final b = Repository(
        await Directory('$fixture/b').create(),
        Uint8List(32),
      );
      a.masterPassword = await MasterPassword.create('fixture-master-password');
      b.masterPassword = Map.of(a.masterPassword!);
      a.snippets['shared'] = 'secret shared content';
      final sa = SyncService(a, first), sb = SyncService(b, second);
      await sa.commit(await sa.prepare('fixture-master-password'), {});
      await sb.commit(await sb.prepare('fixture-master-password'), {});
      expect(a.syncKeyPin, isNotEmpty);
      expect(b.syncKeyPin, a.syncKeyPin);
      expect(b.snippets['shared'], 'secret shared content');
      final remoteFile = File(
        '$fixture/share/vault.salp.salp-revisions/r-${(await first.fetch())!.branches.single.id}',
      );
      expect(
        latin1.decode(await remoteFile.readAsBytes()),
        isNot(contains('secret shared content')),
      );
      a.snippets['a'] = 'A';
      b.snippets['b'] = 'B';
      final pinBeforeStale = b.syncKeyPin;
      final pa = await sa.prepare('fixture-master-password');
      final pb = await sb.prepare('fixture-master-password');
      await sa.commit(pa, {});
      await expectLater(sb.commit(pb, {}), throwsA(isA<SyncRemoteChanged>()));
      expect(b.syncKeyPin, pinBeforeStale);
      expect(b.snippets, {'shared': 'secret shared content', 'b': 'B'});
      expect(b.syncBackup['local']['snippet:b'], 'B');
      await sb.commit(await sb.prepare('fixture-master-password'), {});
      expect(b.snippets, {
        'shared': 'secret shared content',
        'a': 'A',
        'b': 'B',
      });
      final beforeRestore = await remoteFile.readAsBytes();
      await b.restoreSyncBackup(
        version: 'local',
        password: 'fixture-master-password',
        authority: b.epoch,
        expectedEntries: b.syncEntries(),
        expectedBackup: b.syncBackup,
      );
      expect(b.snippets, {'shared': 'secret shared content', 'b': 'B'});
      expect(await remoteFile.readAsBytes(), beforeRestore);
      final files = await Directory('$fixture/share/vault.salp.salp-revisions')
          .list()
          .toList();
      expect(files, isNotEmpty);
      for (final file in files.whereType<File>()) {
        expect(
          latin1.decode(await file.readAsBytes()),
          isNot(contains('secret shared content')),
        );
      }
    } finally {
      wrong.close();
      first.close();
      second.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV rejects same-password replacement at a pinned endpoint without changing local or remote', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/pinned-replacement.salp',
    );
    const password = 'fixture-master-password';
    final original = await SyncVault.create({
      'snippet:kept': 'original',
    }, password);
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      await client.put(original.bytes, etag: null);
      final repo = Repository(
        await Directory(
          '$fixture/pinned-replacement-repo',
        ).create(recursive: true),
        Uint8List(32),
      )
        ..snippets['kept'] = 'original'
        ..syncBase = {'snippet:kept': 'original'}
        ..syncEndpoint = uri.toString()
        ..syncKeyPin = original.keyPin;
      final replacement = await SyncVault.create({
        'snippet:evil': 'evil',
      }, password);
      await client.put(
        replacement.bytes,
        etag: (await client.fetch())!.etag,
      );
      final replaced = (await client.fetch())!;
      final entries = repo.syncEntries();
      await expectLater(
        SyncService(repo, client).prepare(password),
        throwsA(isA<SyncException>()),
      );
      expect(repo.syncEntries(), entries);
      expect(repo.syncBase, {'snippet:kept': 'original'});
      expect(repo.syncEndpoint, uri.toString());
      expect(repo.syncKeyPin, original.keyPin);
      expect((await client.fetch())!.bytes, replaced.bytes);
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV rejects replacement and missing vault when the synced base is empty but pinned', () async {
    const password = 'fixture-master-password';
    final replaceUri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/empty-replace.salp',
    );
    final replaceClient = WebDavClient(
      replaceUri,
      'fixture',
      'fixture-only-password',
    );
    try {
      final repo = Repository(
        await Directory(
          '$fixture/empty-replace-repo',
        ).create(recursive: true),
        Uint8List(32),
      )..masterPassword = await MasterPassword.create(password);
      final service = SyncService(repo, replaceClient);
      await service.commit(await service.prepare(password), {});
      expect(repo.syncBase, isEmpty);
      final pin = repo.syncKeyPin;
      expect(pin, isNotEmpty);
      final replacement = await SyncVault.create({
        'snippet:evil': 'evil',
      }, password);
      await replaceClient.put(
        replacement.bytes,
        etag: (await replaceClient.fetch())!.etag,
      );
      final replaced = (await replaceClient.fetch())!;
      await expectLater(
        service.prepare(password),
        throwsA(isA<SyncException>()),
      );
      expect(repo.syncKeyPin, pin);
      expect(repo.syncBase, isEmpty);
      expect((await replaceClient.fetch())!.bytes, replaced.bytes);
    } finally {
      replaceClient.close();
    }

    final missingUri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/empty-missing.salp',
    );
    final missingClient = WebDavClient(
      missingUri,
      'fixture',
      'fixture-only-password',
    );
    try {
      final repo = Repository(
        await Directory(
          '$fixture/empty-missing-repo',
        ).create(recursive: true),
        Uint8List(32),
      )..masterPassword = await MasterPassword.create(password);
      final service = SyncService(repo, missingClient);
      await service.commit(await service.prepare(password), {});
      expect(repo.syncBase, isEmpty);
      final pin = repo.syncKeyPin;
      expect(pin, isNotEmpty);
      await _deleteRemote(Directory('$fixture/share'), 'empty-missing.salp');
      await expectLater(
        service.prepare(password),
        throwsA(isA<SyncException>()),
      );
      expect(repo.syncKeyPin, pin);
      expect(repo.syncBase, isEmpty);
      expect(await missingClient.fetch(), isNull);
    } finally {
      missingClient.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV rejects legacy endpoint history without a key pin', () async {
    const password = 'fixture-master-password';
    final cases = <(String, Map<String, dynamic>)>[
      ('legacy-empty.salp', {}),
      ('legacy-base.salp', {'snippet:key': 'value'}),
    ];
    for (final (name, base) in cases) {
      final uri = Uri.parse(
        'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/$name',
      );
      final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
      try {
        final remote = await SyncVault.create({
          'snippet:remote': 'remote',
        }, password);
        await client.put(remote.bytes, etag: null);
        final before = (await client.fetch())!;
        final repo = Repository(
          await Directory(
            '$fixture/legacy-${name.replaceAll('.', '-')}-repo',
          ).create(recursive: true),
          Uint8List(32),
        )
          ..syncBase = Map.of(base)
          ..syncEndpoint = uri.toString();
        final entries = repo.syncEntries();
        await expectLater(
          SyncService(repo, client).prepare(password),
          throwsA(isA<SyncException>()),
        );
        expect(repo.syncEntries(), entries);
        expect(repo.syncBase, base);
        expect(repo.syncEndpoint, uri.toString());
        expect(repo.syncKeyPin, isEmpty);
        expect((await client.fetch())!.bytes, before.bytes);
      } finally {
        client.close();
      }
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV keeps a legitimate full deletion syncable with an empty base', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/full-delete.salp',
    );
    const password = 'fixture-master-password';
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final repo = Repository(
        await Directory('$fixture/full-delete-repo').create(recursive: true),
        Uint8List(32),
      )..masterPassword = await MasterPassword.create(password);
      final service = SyncService(repo, client);
      repo.snippets['key'] = 'value';
      await service.commit(await service.prepare(password), {});
      final pin = repo.syncKeyPin;
      expect(pin, isNotEmpty);
      repo.snippets.clear();
      await service.commit(await service.prepare(password), {});
      expect(repo.snippets, isEmpty);
      expect(repo.syncBase, isEmpty);
      expect(repo.syncKeyPin, pin);
      await service.commit(await service.prepare(password), {});
      expect(repo.syncBase, isEmpty);
      expect(repo.syncKeyPin, pin);
      expect(
        (await SyncVault.open(
          (await client.fetch())!.bytes,
          password,
        )).entries,
        isEmpty,
      );
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV rejects independent initial heads without a common data key and preserves all heads', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/independent-heads.salp',
    );
    const password = 'fixture-master-password';
    final first = await SyncVault.create({
      'snippet:key': 'one',
    }, password);
    final second = await SyncVault.create({
      'snippet:key': 'two',
    }, password);
    final heads = await _seedHeads(
      Directory('$fixture/share'),
      'independent-heads.salp',
      [
        (bytes: first.bytes, nonce: 0),
        (bytes: second.bytes, nonce: 0),
      ],
    );
    final repo = Repository(
      await Directory(
        '$fixture/independent-heads-repo',
      ).create(recursive: true),
      Uint8List(32),
    )..snippets['local'] = 'preserved';
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      await expectLater(
        SyncService(repo, client).prepare(password),
        throwsA(isA<SyncException>()),
      );
      expect(repo.snippets, {'local': 'preserved'});
      expect(repo.syncEndpoint, isEmpty);
      expect(repo.syncKeyPin, isEmpty);
      final remote = (await client.fetch())!;
      expect(remote.branches, hasLength(2));
      expect(remote.branches.map((branch) => branch.id).toSet(), heads.toSet());
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV checks every fork head, not only the first', () async {
    const password = 'fixture-master-password';
    final base = await SyncVault.create({
      'snippet:key': 'root',
    }, password);
    final left = await base.seal({'snippet:key': 'A'}, password);
    final right = await base.seal({'snippet:key': 'B'}, password);
    final independent = await SyncVault.create({
      'snippet:key': 'C',
    }, password);
    final leftId = _journalId(left.bytes, const []);
    final rightId = _journalId(right.bytes, const []);
    var nonce = 0;
    while (true) {
      final id = _journalId(independent.bytes, const [], nonce);
      if (id.compareTo(leftId) > 0 && id.compareTo(rightId) > 0) break;
      nonce++;
    }
    final independentId = _journalId(independent.bytes, const [], nonce);
    final ids = await _seedHeads(
      Directory('$fixture/share'),
      'every-head.salp',
      [
        (bytes: left.bytes, nonce: 0),
        (bytes: right.bytes, nonce: 0),
        (bytes: independent.bytes, nonce: nonce),
      ],
    );
    final repo = Repository(
      await Directory('$fixture/every-head-repo').create(recursive: true),
      Uint8List(32),
    )..snippets['local'] = 'preserved';
    final client = WebDavClient(
      Uri.parse(
        'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/every-head.salp',
      ),
      'fixture',
      'fixture-only-password',
    );
    try {
      await expectLater(
        SyncService(repo, client).prepare(password),
        throwsA(isA<SyncException>()),
      );
      expect(repo.snippets, {'local': 'preserved'});
      final remote = (await client.fetch())!;
      expect(remote.branches, hasLength(3));
      expect(remote.branches.map((branch) => branch.id).toSet(), ids.toSet());
      expect(remote.branches.last.id, independentId);
      expect(remote.branches.last.bytes, independent.bytes);
      expect(ids.contains(independentId), true);
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV rotation refuses unbound or mismatched endpoint before PUT and keeps pin', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/rotation.salp',
    );
    const previous = 'fixture-master-password';
    const next = 'fixture-new-master-password';
    final vault = await SyncVault.create({
      'snippet:key': 'value',
    }, previous);
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      await client.put(vault.bytes, etag: null);
      final before = (await client.fetch())!;
      Future<Repository> makeRepo(
        String name, {
        required String endpoint,
        required String pin,
      }) async => Repository(
        await Directory(
          '$fixture/rotation-$name-repo',
        ).create(recursive: true),
        Uint8List(32),
      )
        ..masterPassword = await MasterPassword.create(previous)
        ..webDav = {
          'url': uri.toString(),
          'username': 'fixture',
          'password': 'fixture-only-password',
        }
        ..syncEndpoint = endpoint
        ..syncKeyPin = pin;
      for (final repo in [
        await makeRepo('unbound', endpoint: '', pin: ''),
        await makeRepo('nopin', endpoint: uri.toString(), pin: ''),
      ]) {
        await expectLater(
          changeMasterPassword(repo, previous, next),
          throwsA(isA<SyncException>()),
        );
        expect((await client.fetch())!.bytes, before.bytes);
      }
      final different = await SyncVault.create({
        'snippet:key': 'value',
      }, previous);
      final mismatch = await makeRepo(
        'mismatch',
        endpoint: uri.toString(),
        pin: different.keyPin,
      );
      await expectLater(
        changeMasterPassword(mismatch, previous, next),
        throwsA(isA<SyncException>()),
      );
      expect((await client.fetch())!.bytes, before.bytes);
      expect(mismatch.syncKeyPin, different.keyPin);
      final pin = vault.keyPin;
      final bound = await makeRepo(
        'bound',
        endpoint: uri.toString(),
        pin: pin,
      );
      await changeMasterPassword(bound, previous, next);
      expect(bound.syncKeyPin, pin);
      expect(await MasterPassword.verify(next, bound.masterPassword!), true);
      final rotated = (await client.fetch())!;
      expect(rotated.bytes, isNot(before.bytes));
      final opened = await SyncVault.open(rotated.bytes, next);
      expect(opened.keyPin, pin);
      expect(opened.entries, {'snippet:key': 'value'});
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV rotation accepts a non-normalized equivalent endpoint', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/rotation-normalized.salp',
    );
    const previous = 'fixture-master-password';
    const next = 'fixture-new-master-password';
    final vault = await SyncVault.create({
      'snippet:key': 'value',
    }, previous);
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      await client.put(vault.bytes, etag: null);
      final before = (await client.fetch())!;
      final rawEndpoint = uri.toString().replaceFirst('http://', 'HTTP://');
      expect(rawEndpoint, isNot(uri.toString()));
      expect(Uri.parse(rawEndpoint).toString(), uri.toString());
      final repo = Repository(
        await Directory(
          '$fixture/rotation-normalized-repo',
        ).create(recursive: true),
        Uint8List(32),
      )
        ..masterPassword = await MasterPassword.create(previous)
        ..webDav = {
          'url': rawEndpoint,
          'username': 'fixture',
          'password': 'fixture-only-password',
        }
        ..syncEndpoint = uri.toString()
        ..syncKeyPin = vault.keyPin;
      final pin = vault.keyPin;
      await changeMasterPassword(repo, previous, next);
      expect(repo.syncKeyPin, pin);
      expect(await MasterPassword.verify(next, repo.masterPassword!), true);
      final rotated = (await client.fetch())!;
      expect(rotated.bytes, isNot(before.bytes));
      final opened = await SyncVault.open(rotated.bytes, next);
      expect(opened.keyPin, pin);
      expect(opened.entries, {'snippet:key': 'value'});
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV preview pin change never uploads or changes local state', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/preview-pin.salp',
    );
    const password = 'fixture-master-password';
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final repo = Repository(
        await Directory('$fixture/preview-pin-repo').create(recursive: true),
        Uint8List(32),
      )..masterPassword = await MasterPassword.create(password);
      final service = SyncService(repo, client);
      repo.snippets['key'] = 'value';
      await service.commit(await service.prepare(password), {});
      final prepared = await service.prepare(password);
      final entries = repo.syncEntries();
      final base = Map<String, dynamic>.of(repo.syncBase);
      final endpoint = repo.syncEndpoint;
      final remoteBefore = (await client.fetch())!;
      final otherPin = (await SyncVault.create({}, password)).keyPin;
      repo.syncKeyPin = otherPin;
      await expectLater(service.commit(prepared, {}), throwsStateError);
      expect((await client.fetch())!.bytes, remoteBefore.bytes);
      expect(repo.syncEntries(), entries);
      expect(repo.syncBase, base);
      expect(repo.syncEndpoint, endpoint);
      expect(repo.syncKeyPin, otherPin);
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV first trust binds the pin only after a successful commit', () async {
    final uri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/first-trust.salp',
    );
    const password = 'fixture-master-password';
    final client = WebDavClient(uri, 'fixture', 'fixture-only-password');
    try {
      final repo = Repository(
        await Directory('$fixture/first-trust-repo').create(recursive: true),
        Uint8List(32),
      )..masterPassword = await MasterPassword.create(password);
      repo.snippets['key'] = 'value';
      final service = SyncService(repo, client);
      final prepared = await service.prepare(password);
      expect(repo.syncKeyPin, isEmpty);
      expect(repo.syncEndpoint, isEmpty);
      expect(prepared.expectedPin, isEmpty);
      expect(prepared.keyPin, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(prepared.keyPin, prepared.vault.keyPin);
      await service.commit(prepared, {});
      expect(repo.syncKeyPin, prepared.keyPin);
      expect(repo.syncEndpoint, uri.toString());
      expect(repo.syncBase, {'snippet:key': 'value'});
      final remote = (await client.fetch())!;
      expect((await SyncVault.open(remote.bytes, password)).keyPin, prepared.keyPin);
    } finally {
      client.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);

  test('WsgiDAV endpoint migration binds a new pin and leaves the old history untouched', () async {
    final oldUri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/migration-old.salp',
    );
    final newUri = Uri.parse(
      'http://127.0.0.1:${Platform.environment['SALP_WEBDAV_PORT']}/migration-new.salp',
    );
    const password = 'fixture-master-password';
    final oldClient = WebDavClient(oldUri, 'fixture', 'fixture-only-password');
    final newClient = WebDavClient(newUri, 'fixture', 'fixture-only-password');
    try {
      final repo = Repository(
        await Directory('$fixture/migration-repo').create(recursive: true),
        Uint8List(32),
      )
        ..masterPassword = await MasterPassword.create(password)
        ..webDav = {
          'url': oldUri.toString(),
          'username': 'fixture',
          'password': 'fixture-only-password',
        };
      repo.snippets['key'] = 'value';
      final oldService = SyncService(repo, oldClient);
      await oldService.commit(await oldService.prepare(password), {});
      final oldPin = repo.syncKeyPin;
      expect(oldPin, isNotEmpty);
      final oldBytes = (await oldClient.fetch())!.bytes;
      repo.webDav['url'] = newUri.toString();
      final newService = SyncService(repo, newClient);
      final prepared = await newService.prepare(password);
      expect(prepared.expectedPin, oldPin);
      expect(prepared.keyPin, isNot(oldPin));
      await newService.commit(prepared, {});
      expect(repo.syncEndpoint, newUri.toString());
      expect(repo.syncKeyPin, prepared.keyPin);
      expect(repo.syncKeyPin, isNot(oldPin));
      expect(repo.syncBase, {'snippet:key': 'value'});
      final oldAfter = (await oldClient.fetch())!;
      expect(oldAfter.bytes, oldBytes);
      expect((await SyncVault.open(oldAfter.bytes, password)).keyPin, oldPin);
      final newRemote = (await newClient.fetch())!;
      final newVault = await SyncVault.open(newRemote.bytes, password);
      expect(newVault.keyPin, prepared.keyPin);
      expect(newVault.entries, {'snippet:key': 'value'});
    } finally {
      oldClient.close();
      newClient.close();
    }
  }, skip: fixture == null ? 'Run tool/verify_webdav.py' : false);
}

Future<List<({String label, String id, String value})>> _seedFork(
  Directory share,
  String name,
  Uint8List common,
  List<({String label, Uint8List bytes, String value})> branches,
) async {
  final directory = await Directory('${share.path}/$name.salp-revisions')
      .create(recursive: true);
  String digest(List<int> bytes) => SHA256Digest()
      .process(Uint8List.fromList(bytes))
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  Future<String> writeNode(Uint8List vault, List<String> parents) async {
    final raw = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': 'salp-journal-1',
          'parents': parents,
          'vault': base64.encode(vault),
        }),
      ),
    );
    final id = digest(raw);
    await File('${directory.path}/r-$id').writeAsBytes(raw);
    await File('${directory.path}/c-$id').writeAsBytes([1]);
    return id;
  }

  final root = await writeNode(common, []);
  final seeded = <({String label, String id, String value})>[];
  for (final branch in branches) {
    final id = await writeNode(branch.bytes, [root]);
    seeded.add((label: branch.label, id: id, value: branch.value));
  }
  seeded.sort((a, b) => a.id.compareTo(b.id));
  return seeded;
}

List<({String label, String id, String value})> _sortForkBranches(
  List<({String label, Uint8List bytes, String value})> branches,
  Uint8List common,
) {
  String digest(List<int> bytes) => SHA256Digest()
      .process(Uint8List.fromList(bytes))
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  Uint8List record(Uint8List vault, List<String> parents) =>
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'salp-journal-1',
            'parents': parents,
            'vault': base64.encode(vault),
          }),
        ),
      );
  final root = digest(record(common, []));
  final sorted = branches
      .map((branch) => (
        label: branch.label,
        id: digest(record(branch.bytes, [root])),
        value: branch.value,
      ))
      .toList()
    ..sort((a, b) => a.id.compareTo(b.id));
  return sorted;
}

String _sha256Hex(List<int> bytes) => SHA256Digest()
    .process(Uint8List.fromList(bytes))
    .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
    .join();

Uint8List _journalRecord(
  Uint8List vault,
  List<String> parents, [
  int nonce = 0,
]) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'format': 'salp-journal-1',
      'parents': parents,
      'nonce': nonce,
      'vault': base64.encode(vault),
    }),
  ),
);

String _journalId(Uint8List vault, List<String> parents, [int nonce = 0]) =>
    _sha256Hex(_journalRecord(vault, parents, nonce));

Future<List<String>> _seedHeads(
  Directory share,
  String name,
  List<({Uint8List bytes, int nonce})> heads,
) async {
  final directory = await Directory(
    '${share.path}/$name.salp-revisions',
  ).create(recursive: true);
  final ids = <String>[];
  for (final head in heads) {
    final raw = _journalRecord(head.bytes, const [], head.nonce);
    final id = _sha256Hex(raw);
    await File('${directory.path}/r-$id').writeAsBytes(raw);
    await File('${directory.path}/c-$id').writeAsBytes([1]);
    ids.add(id);
  }
  return ids;
}

Future<void> _deleteRemote(Directory share, String name) async {
  final revisions = Directory('${share.path}/$name.salp-revisions');
  if (await revisions.exists()) await revisions.delete(recursive: true);
  final original = File('${share.path}/$name.salp');
  if (await original.exists()) await original.delete();
}
