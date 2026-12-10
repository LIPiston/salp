import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/forwarding_rule.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/tunnels.dart';
import 'package:salp/core/vault_cipher.dart';

ForwardingRule rule({
  String name = 'Database',
  int listen = 5433,
  String host = 'ssh',
  TunnelKind kind = TunnelKind.local,
}) => ForwardingRule(
  id: 'database',
  name: name,
  hostId: host,
  kind: kind,
  listenPort: listen,
  target: 'db.internal',
  targetPort: 5432,
);

void main() {
  late Directory dir;
  late Repository repo;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('salp-forwarding-');
    repo = Repository(dir, Uint8List(32));
    await repo.upsert(
      Host(id: 'ssh', name: 'Server', address: 'ssh.test'),
      const Credential(password: 'not-in-rule'),
    );
  });
  tearDown(() async => dir.delete(recursive: true));

  test(
    'rules survive encrypted reload, edit and deletion without runtime state',
    () async {
      await repo.saveForwardingRule(rule(), repo.epoch);
      final reopened = Repository(dir, Uint8List(32));
      await reopened.load();
      expect(reopened.forwardingRules.single.toJson(), {
        'id': 'database',
        'name': 'Database',
        'hostId': 'ssh',
        'kind': 'local',
        'listenPort': 5433,
        'target': 'db.internal',
        'targetPort': 5432,
      });
      final bytes = await File('${dir.path}/vault.salp').readAsBytes();
      expect(String.fromCharCodes(bytes), isNot(contains('db.internal')));
      expect(reopened.syncEntries().keys, ['host:ssh']);
      await reopened.saveForwardingRule(
        rule(name: 'SOCKS', kind: TunnelKind.dynamic, listen: 1080),
        reopened.epoch,
      );
      await repo.load();
      expect(repo.forwardingRules, hasLength(1));
      expect(repo.forwardingRules.single.name, 'SOCKS');
      expect(repo.forwardingRules.single.kind, TunnelKind.dynamic);
      await repo.removeForwardingRule('database', repo.epoch);
      await reopened.load();
      expect(reopened.forwardingRules, isEmpty);
    },
  );

  test('old vault without rules loads and missing hosts do not destroy saved rules', () async {
    final file = File('${dir.path}/vault.salp');
    final data = jsonDecode(
      utf8.decode(VaultCipher().open(await file.readAsBytes(), repo.key)),
    ) as Map<String, dynamic>;
    data.remove('forwardingRules');
    await file.writeAsBytes(
      VaultCipher().seal(
        Uint8List.fromList(utf8.encode(jsonEncode(data))),
        repo.key,
      ),
    );
    await repo.load();
    expect(repo.forwardingRules, isEmpty);
    await repo.saveForwardingRule(rule(), repo.epoch);
    await repo.update((draft) => draft.hosts.clear());
    await repo.load();
    expect(repo.forwardingRules.single.hostId, 'ssh');
    await expectLater(
      repo.saveForwardingRule(rule(name: 'Missing'), repo.epoch),
      throwsFormatException,
    );
  });

  test('invalid ports, labels and non-SSH hosts never commit; stale and locked writes fail', () async {
    for (final invalid in [
      rule(listen: -1),
      rule(listen: 65536),
      rule(name: ''),
      rule(host: 'missing'),
    ]) {
      await expectLater(
        repo.saveForwardingRule(invalid, repo.epoch),
        throwsFormatException,
      );
    }
    await repo.upsert(
      Host(
        id: 'rdp',
        name: 'Desktop',
        address: 'desktop.test',
        protocol: Protocol.rdp,
      ),
      const Credential(),
    );
    await expectLater(
      repo.saveForwardingRule(rule(host: 'rdp'), repo.epoch),
      throwsFormatException,
    );
    expect(repo.forwardingRules, isEmpty);
    await repo.saveForwardingRule(rule(listen: 0), repo.epoch);
    repo.epoch++;
    await expectLater(
      repo.saveForwardingRule(rule(name: 'Stale'), repo.epoch - 1),
      throwsStateError,
    );
    repo.locked = true;
    await expectLater(
      repo.removeForwardingRule('database', repo.epoch),
      throwsStateError,
    );
    expect(repo.forwardingRules.single.listenPort, 0);
  });
}
