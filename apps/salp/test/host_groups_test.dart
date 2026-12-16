import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/host_groups.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';

void main() {
  test(
    'empty groups survive encryption, reload and sync without hosts',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-empty-group-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      await repo.createHostGroup('客户甲/待上线', repo.epoch);
      final reload = Repository(dir, repo.key);
      await reload.load();
      expect(reload.hostGroups, contains('客户甲/待上线'));
      expect(
        HostGroups(reload.hosts, paths: reload.hostGroups).children('客户甲'),
        ['客户甲/待上线'],
      );
      expect(
        HostGroups(reload.hosts, paths: reload.hostGroups).count('客户甲'),
        0,
      );
      expect(
        utf8.decode(
          await File('${dir.path}/vault.salp').readAsBytes(),
          allowMalformed: true,
        ),
        isNot(contains('待上线')),
      );
      final targetDir = await Directory('${dir.path}/other').create();
      final target = Repository(targetDir, Uint8List(32)..fillRange(0, 32, 4));
      final entries = reload.syncEntries();
      Repository.validateSyncEntries(entries);
      await target.applySync(
        entries,
        base: entries,
        endpoint: '',
        keyPin: '',
        backup: {},
        authority: target.epoch,
      );
      final other = Repository(targetDir, target.key);
      await other.load();
      expect(other.hostGroups, contains('客户甲/待上线'));
      expect(other.hosts, isEmpty);
    },
  );

  test('rename and move atomically update descendant paths and preserve host metadata', () async {
    final dir = await Directory.systemTemp.createTemp('salp-relocate-group-');
    addTearDown(() => dir.delete(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    final host = Host(
      id: 'api',
      name: 'API',
      address: 'api.test',
      group: '客户甲/生产/Web/API',
      tags: ['web'],
      jumpIds: ['jump'],
    );
    repo.hosts.addAll([
      host,
      Host(id: 'jump', name: '', address: 'jump.test', group: '客户甲/生产'),
      Host(id: 'other', name: '', address: 'other.test', group: '客户甲/生产备份'),
    ]);
    repo.credentials['api'] = const Credential(password: 'secret');
    await repo.save();
    await repo.createHostGroup('客户甲/生产/待上线', repo.epoch);
    await repo.createHostGroup('目标', repo.epoch);
    await repo.relocateHostGroup('客户甲/生产', '客户甲/正式', repo.epoch);
    expect(repo.host('api').group, '客户甲/正式/Web/API');
    expect(repo.host('jump').group, '客户甲/正式');
    expect(repo.host('other').group, '客户甲/生产备份');
    expect(repo.hostGroups, contains('客户甲/正式/待上线'));
    await repo.relocateHostGroup('客户甲/正式', '目标/正式', repo.epoch);
    expect(repo.host('api').toJson(), {
      ...host.toJson(),
      'group': '目标/正式/Web/API',
    });
    expect(repo.credentials['api']!.password, 'secret');
    expect(repo.hostGroups, contains('目标/正式/待上线'));
    expect(
      HostGroups(repo.hosts, paths: repo.hostGroups).paths,
      contains('客户甲'),
    );
    final reload = Repository(dir, repo.key);
    await reload.load();
    expect(reload.host('api').group, '目标/正式/Web/API');
    expect(reload.hostGroups, contains('目标/正式/待上线'));
  });

  test('collisions, cycles, invalid names and stale authority leave state unchanged', () async {
    final dir = await Directory.systemTemp.createTemp('salp-group-guards-');
    addTearDown(() => dir.delete(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    await repo.createHostGroup('A/B', repo.epoch);
    await repo.createHostGroup('C', repo.epoch);
    final before = await File('${dir.path}/vault.salp').readAsBytes();
    for (final path in [
      '',
      'A//C',
      'A/../C',
      '/C',
      'C/',
      'C/ bad',
      'bad\nname',
      'bad\u0085name',
    ]) {
      await expectLater(
        repo.createHostGroup(path, repo.epoch),
        throwsFormatException,
      );
    }
    await expectLater(repo.createHostGroup('A', repo.epoch), throwsStateError);
    await expectLater(
      repo.relocateHostGroup('A', 'A/B/New', repo.epoch),
      throwsStateError,
    );
    await expectLater(
      repo.relocateHostGroup('A', 'C', repo.epoch),
      throwsStateError,
    );
    await expectLater(
      repo.relocateHostGroup('missing', 'D', repo.epoch),
      throwsStateError,
    );
    final authority = repo.epoch;
    repo.locked = true;
    repo.epoch++;
    await expectLater(
      repo.relocateHostGroup('A', 'D', authority),
      throwsStateError,
    );
    expect(await File('${dir.path}/vault.salp').readAsBytes(), before);
  });

  test('legacy vault without group records loads and sync rejects malformed group entries', () async {
    final dir = await Directory.systemTemp.createTemp('salp-old-groups-');
    addTearDown(() => dir.delete(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    repo.hosts.add(
      Host(id: 'old', name: '', address: 'old.test', group: 'A/B'),
    );
    await repo.save();
    final file = File('${dir.path}/vault.salp');
    final data = jsonDecode(
      utf8.decode(VaultCipher().open(await file.readAsBytes(), repo.key)),
    ) as Map<String, dynamic>;
    data.remove('hostGroups');
    await file.writeAsBytes(
      VaultCipher().seal(
        Uint8List.fromList(utf8.encode(jsonEncode(data))),
        repo.key,
      ),
    );
    final legacy = Repository(dir, repo.key);
    await legacy.load();
    expect(legacy.hostGroups, isEmpty);
    expect(HostGroups(legacy.hosts, paths: legacy.hostGroups).paths, [
      'A',
      'A/B',
    ]);
    expect(
      () => Repository.validateSyncEntries({
        'group:A': {'path': 'B'},
      }),
      throwsFormatException,
    );
    expect(
      () => Repository.validateSyncEntries({
        'group:A//B': {'path': 'A//B'},
      }),
      throwsFormatException,
    );
  });

  test('group index exposes implicit parents and counts descendant hosts', () {
    final groups = HostGroups([
      Host(id: 'a', name: '', address: 'a', group: 'Production/Web/API'),
      Host(id: 'b', name: '', address: 'b', group: 'Production/Database'),
      Host(id: 'c', name: '', address: 'c', group: 'Production'),
      Host(id: 'd', name: '', address: 'd', group: 'Production-old/Web'),
      Host(id: 'e', name: '', address: 'e'),
    ]);
    expect(groups.children(null), ['', 'Production', 'Production-old']);
    expect(groups.children('Production'), [
      'Production/Database',
      'Production/Web',
    ]);
    expect(groups.children('Production/Web'), ['Production/Web/API']);
    expect(groups.children(''), isEmpty);
    expect(groups.count('Production'), 3);
    expect(groups.count('Production/Web'), 1);
    expect(groups.count(''), 1);
    expect(HostGroups.includes('Production', 'Production-old/Web'), isFalse);
    expect(HostGroups.includes('Production', 'Production/Web/API'), isTrue);
    expect(HostGroups.includes('', 'Production/Web'), isFalse);
    expect(HostGroups.ancestors('Production/Web/API'), [
      'Production',
      'Production/Web',
      'Production/Web/API',
    ]);
    expect(HostGroups.label('Production/Web/API'), 'API');
  });

  test('legacy ambiguous group labels remain literal and case sensitive', () {
    final groups = HostGroups([
      for (final value in [
        'A//B',
        '/Root',
        'Root/',
        ' A /B',
        'A/../B',
        'A/B',
        'a/b',
      ])
        Host(id: value, name: '', address: 'local', group: value),
    ]);
    expect(groups.children(null), [
      ' A /B',
      '/Root',
      'A',
      'A/../B',
      'A//B',
      'Root/',
      'a',
    ]);
    expect(groups.count('A'), 1);
    expect(HostGroups.includes('A', 'A//B'), isFalse);
    expect(HostGroups.includes('A//B', 'A//B'), isTrue);
    expect(HostGroups.label('A//B'), 'A//B');
    expect(groups.children('a'), ['a/b']);
  });

  test(
    'old group strings survive vault reload and validated sync apply',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-groups-');
      addTearDown(() => directory.delete(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      final legacy = <String, dynamic>{
        'id': 'legacy',
        'name': 'API',
        'address': 'api.test',
        'port': 22,
        'username': 'deploy',
        'group': '客户甲/生产/API',
      };
      repo.hosts.add(Host.fromJson(legacy));
      await repo.save();
      final reopened = Repository(directory, Uint8List(32));
      await reopened.load();
      expect(reopened.hosts.single.group, '客户甲/生产/API');
      expect(reopened.hosts.single.tags, isEmpty);
      expect(HostGroups(reopened.hosts).count('客户甲'), 1);
      final syncDir = await Directory('${directory.path}/sync').create();
      final target = Repository(syncDir, Uint8List(32)..fillRange(0, 32, 1));
      final entries = reopened.syncEntries();
      await target.applySync(
        entries,
        base: entries,
        endpoint: '',
        keyPin: '',
        backup: {},
        authority: target.epoch,
      );
      final syncReload = Repository(syncDir, target.key);
      await syncReload.load();
      expect(syncReload.hosts.single.group, '客户甲/生产/API');
      expect(HostGroups(syncReload.hosts).children('客户甲'), ['客户甲/生产']);
      expect(syncReload.hosts.single.toJson()['group'], legacy['group']);
    },
  );
  test(
    'bulk host patches commit together and group defaults inherit by depth',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-host-bulk-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      repo.hosts.addAll([
        Host(id: 'one', name: 'One', address: 'one.test', group: 'team/prod'),
        Host(id: 'two', name: 'Two', address: 'two.test', group: 'team/prod'),
      ]);
      await repo.save();

      await repo.setHostGroupDefaults('team', {
        'username': 'operator',
      }, repo.epoch);
      await repo.setHostGroupDefaults('team/prod', {'port': 2202}, repo.epoch);
      await repo.bulkEditHosts(
        ['one', 'two'],
        tags: ['reviewed'],
        group: 'team/prod',
        authority: repo.epoch,
      );
      expect(repo.host('one').tags, ['reviewed']);
      expect(repo.host('two').tags, ['reviewed']);
      expect(repo.inheritedHostDefaults('team/prod'), {
        'username': 'operator',
        'port': 2202,
        'protocol': 'ssh',
      });
      final reopened = Repository(dir, repo.key);
      await reopened.load();
      expect(reopened.hostGroupDefaults, repo.hostGroupDefaults);
      expect(reopened.host('one').tags, ['reviewed']);
      await expectLater(
        repo.bulkEditHosts(
          ['one', 'missing'],
          name: 'Partial',
          authority: repo.epoch,
        ),
        throwsA(isA<Exception>()),
      );
      expect(repo.host('one').name, 'One');
    },
  );
}
