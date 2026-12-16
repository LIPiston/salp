import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/host_exchange.dart';
import 'package:salp/core/repository.dart';

Map<String, dynamic> fixture() => {
  'format': 'salp-hosts',
  'version': 1,
  'groups': ['Empty/Nested'],
  'hosts': [
    {
      'ref': 'jump',
      'name': 'Jump',
      'address': 'jump.test',
      'port': 22,
      'username': 'ops',
      'protocol': 'ssh',
      'group': 'Production',
      'tags': [' Prod ', 'prod'],
      'jumps': <String>[],
    },
    {
      'ref': 'web',
      'name': 'Web',
      'address': 'web.test',
      'port': 2222,
      'username': 'deploy',
      'protocol': 'ssh',
      'group': 'Production/Web',
      'tags': ['web'],
      'jumps': ['jump'],
    },
  ],
};

void main() {
  late Directory dir;
  late Repository repo;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('salp-exchange-');
    repo = Repository(dir, Uint8List(32));
  });
  tearDown(() => dir.delete(recursive: true));

  test('preview is inert; apply persists fresh identities, groups, tags and routes', () async {
    repo.hosts.add(Host(id: 'web', name: 'Existing', address: 'old.test'));
    repo.credentials['web'] = const Credential(password: 'secret-sentinel');
    final preview = HostExchange.parse(jsonEncode(fixture()));
    expect(repo.hosts, hasLength(1));
    expect(File('${dir.path}/vault.salp').existsSync(), isFalse);
    await preview.apply(repo, repo.epoch);
    await preview.apply(repo, repo.epoch);
    final loaded = Repository(dir, repo.key);
    await loaded.load();
    expect(loaded.hosts, hasLength(5));
    expect(loaded.hosts.map((h) => h.id).toSet(), hasLength(5));
    expect(
      loaded.hostGroups,
      containsAll(['Empty', 'Empty/Nested', 'Production/Web']),
    );
    expect(loaded.hosts[1].tags, ['Prod']);
    expect(loaded.hosts[2].jumpIds, [loaded.hosts[1].id]);
    expect(loaded.hosts[4].jumpIds, [loaded.hosts[3].id]);
    expect(loaded.credentials.keys, ['web']);
    expect(loaded.credentials['web']!.password, 'secret-sentinel');
    expect(loaded.hosts.skip(1).every((h) => !h.probe.enabled), isTrue);
  });

  test(
    'export allowlist excludes credentials and sensitive preferences',
    () async {
      await HostExchange.parse(jsonEncode(fixture())).apply(repo, repo.epoch);
      final id = repo.hosts.first.id;
      repo.credentials[id] = const Credential(
        password: 'password-sentinel',
        privateKey: 'key-sentinel',
        passphrase: 'phrase-sentinel',
        keyId: 'ref-sentinel',
        useAgent: true,
      );
      repo.webDav = {'password': 'dav-sentinel'};
      repo.mcpListen = {'address': 'listen-sentinel'};
      final text = HostExchange.export(repo, repo.epoch);
      for (final secret in [
        'sentinel',
        'credentials',
        'privateKey',
        'passphrase',
        'useAgent',
        'keyId',
        'probe',
        'webDav',
        'mcpListen',
        'knownHosts',
      ]) {
        expect(text, isNot(contains(secret)));
      }
      final preview = HostExchange.parse(text);
      expect(preview.hosts.map((h) => h.name), ['Jump', 'Web']);
      expect(preview.hosts.last.jumpIds, [preview.hosts.first.id]);
      expect(preview.groups, contains('Empty/Nested'));
    },
  );

  test(
    'rejects malformed fields and unknown secrets without leaking input',
    () {
      final mutations = <void Function(Map<String, dynamic>)>[
        (j) => j['version'] = 2,
        (j) => j['password'] = 'secret-sentinel',
        (j) => j['groups'] = ['../Bad'],
        (j) => j['hosts'][0]['port'] = 0,
        (j) => j['hosts'][0]['port'] = 22.5,
        (j) => j['hosts'][0]['address'] = 'bad\naddress',
        (j) => j['hosts'][0]['username'] = '',
        (j) => j['hosts'][0]['tags'] = [3],
        (j) => j['hosts'][0]['tags'] = ['bad,tag'],
        (j) => j['hosts'][0]['protocol'] = 'unknown',
        (j) => j['hosts'][0]['credential'] = 'secret-sentinel',
        (j) => j['hosts'][0]['probe'] = {'enabled': true},
        (j) => j['hosts'][0]['ref'] = 'web',
        (j) => j['hosts'][0]['jumps'] = ['missing'],
        (j) => j['hosts'][0]['jumps'] = ['web'],
        (j) => j['hosts'][0]['protocol'] = 'telnet',
      ];
      for (final mutation in mutations) {
        final json = fixture();
        mutation(json);
        expect(
          () => HostExchange.parse(jsonEncode(json)),
          throwsFormatException,
        );
      }
      for (final text in [
        'secret-sentinel',
        '[]',
        '{}',
        '{"password":"secret-sentinel"}',
      ]) {
        try {
          HostExchange.parse(text);
          fail('accepted invalid JSON');
        } catch (error) {
          expect(error, isFormatException);
          expect(error.toString(), isNot(contains('secret-sentinel')));
        }
      }
    },
  );

  test('empty groups can be applied without any hosts', () async {
    final json = fixture()..['hosts'] = [];
    await HostExchange.parse(jsonEncode(json)).apply(repo, repo.epoch);
    final reload = Repository(dir, repo.key);
    await reload.load();
    expect(reload.hosts, isEmpty);
    expect(reload.hostGroups, {'Empty', 'Empty/Nested'});
  });

  test('stale authority and revoked authorization cannot apply', () async {
    final preview = HostExchange.parse(jsonEncode(fixture()));
    final authority = repo.epoch;
    repo.locked = true;
    await expectLater(preview.apply(repo, authority), throwsStateError);
    expect(() => HostExchange.export(repo, authority), throwsStateError);
    expect(repo.hosts, isEmpty);
    repo.locked = false;
    await expectLater(
      preview.apply(
        repo,
        repo.epoch,
        authorize: () => throw StateError('Closed'),
      ),
      throwsStateError,
    );
    expect(repo.hosts, isEmpty);
    expect(File('${dir.path}/vault.salp').existsSync(), isFalse);
  });
}
