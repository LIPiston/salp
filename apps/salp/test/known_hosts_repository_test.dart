import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/known_hosts_import.dart';
import 'package:salp/core/sensitive_authentication.dart';

void main() {
  late Directory directory;
  late Repository repository;
  const endpoint = '[127.0.0.1]:22';
  const pin = 'ssh-ed25519 SHA256:loopback';

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('salp-trust-');
    repository = Repository(directory, Uint8List(32));
    repository.knownHosts[endpoint] = pin;
    repository.knownHosts['other:22'] = 'ssh-ed25519 SHA256:other';
    await repository.save();
  });
  tearDown(() => directory.delete(recursive: true));

  Future<void Function()> authorize() => repository.authorizeSensitive(
    SensitiveAction.credentialEdit,
    authority: repository.epoch,
  );

  test(
    'removal persists only selected trust and tolerates a missing row',
    () async {
      final check = await authorize();
      await repository.removeKnownHost(
        endpoint,
        expectedEpoch: repository.epoch,
        authorize: check,
      );
      await repository.removeKnownHost(
        endpoint,
        expectedEpoch: repository.epoch,
        authorize: check,
      );
      final reopened = Repository(directory, Uint8List(32));
      await reopened.load();
      expect(reopened.knownHosts, {'other:22': 'ssh-ed25519 SHA256:other'});
      expect(repository.knownHosts, reopened.knownHosts);
    },
  );

  test('queued removal cannot outlive lock epoch', () async {
    final check = await authorize();
    final removal = repository.removeKnownHost(
      endpoint,
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    repository.epoch++;
    repository.locked = true;
    await expectLater(removal, throwsStateError);
    expect(repository.knownHosts[endpoint], pin);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.knownHosts[endpoint], pin);
  });

  test('policy change invalidates authorization queued for removal', () async {
    final check = await authorize();
    final removal = repository.removeKnownHost(
      endpoint,
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    repository.sensitiveAuthentication = repository.sensitiveAuthentication
        .withAction(SensitiveAction.credentialEdit, false);
    await expectLater(removal, throwsStateError);
    expect(repository.knownHosts[endpoint], pin);
  });

  test('failed durable write retains visible and persisted trust', () async {
    final check = await authorize();
    await Directory('${directory.path}/vault.pending').create();
    await expectLater(
      repository.removeKnownHost(
        endpoint,
        expectedEpoch: repository.epoch,
        authorize: check,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(repository.knownHosts[endpoint], pin);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.knownHosts[endpoint], pin);
  });

  const blob =
      'AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
  const importedPin =
      'ssh-ed25519 SHA256:kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk';
  List<KnownHostPin> imports(String host) =>
      KnownHostsImport.parse('$host ssh-ed25519 $blob').entries;

  test('public keys survive encrypted reload and export round-trips only matching trust', () async {
    final check = await authorize();
    await repository.importKnownHosts(
      imports('new.test'),
      expected: {'[new.test]:22': null},
      replace: {},
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.knownHostKeys['[new.test]:22'], 'ssh-ed25519 $blob');
    expect(
      await File('${directory.path}/vault.salp').readAsString(encoding: latin1),
      isNot(contains(blob)),
    );
    expect(jsonEncode(reopened.syncEntries()), isNot(contains(blob)));
    final exported = reopened.exportKnownHosts(
      reopened.knownHosts.keys,
      authorize: check,
    );
    expect(exported.count, 1);
    expect(exported.skipped, 2);
    final imported = KnownHostsImport.parse(exported.text);
    expect(imported.skipped, 0);
    expect(imported.entries.single.endpoint, '[new.test]:22');
    expect(imported.entries.single.pin, importedPin);
    reopened.knownHosts['[new.test]:22'] = pin;
    expect(
      reopened
          .exportKnownHosts(reopened.knownHosts.keys, authorize: check)
          .count,
      0,
    );
    await repository.removeKnownHost(
      '[new.test]:22',
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    expect(repository.knownHostKeys, isEmpty);
  });

  test('verified key capture cannot change trust and export authorization stays live', () async {
    final check = await authorize();
    final key = KnownHostPin.fromKey(endpoint, base64.decode(blob));
    expect(
      await repository.rememberKnownHostKey(
        key,
        expectedEpoch: repository.epoch,
        authorize: check,
      ),
      false,
    );
    expect(repository.knownHostKeys, isEmpty);
    repository.knownHosts[endpoint] = key.pin;
    expect(
      await repository.rememberKnownHostKey(
        key,
        expectedEpoch: repository.epoch,
        authorize: check,
      ),
      true,
    );
    expect(
      repository.exportKnownHosts([endpoint, endpoint], authorize: check).count,
      1,
    );
    repository.epoch++;
    expect(
      () => repository.exportKnownHosts([endpoint], authorize: check),
      throwsStateError,
    );
  });

  test('queued public key capture rechecks changed trust and lock before publishing', () async {
    final entry = imports('new.test').single;
    repository.knownHosts[entry.endpoint] = entry.pin;
    final check = await authorize();
    final replacement = repository.update(
      (draft) => draft.knownHosts[entry.endpoint] = pin,
    );
    final capture = repository.rememberKnownHostKey(
      entry,
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    await replacement;
    expect(await capture, false);
    expect(repository.knownHostKeys, isEmpty);
    repository.knownHosts[entry.endpoint] = entry.pin;
    final pending = repository.rememberKnownHostKey(
      entry,
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    repository.epoch++;
    await expectLater(pending, throwsStateError);
    expect(repository.knownHostKeys, isEmpty);
  });

  test(
    'corrupt public keys and changed protection cannot escape through export',
    () async {
      final entry = imports('new.test').single;
      repository.knownHosts[entry.endpoint] = entry.pin;
      final check = await authorize();
      for (final corrupt in [
        'ssh-ed25519 not-base64',
        'ssh-rsa $blob',
        'ssh-ed25519 $blob extra',
      ]) {
        repository.knownHostKeys[entry.endpoint] = corrupt;
        final export = repository.exportKnownHosts([
          entry.endpoint,
        ], authorize: check);
        expect(export.text, isEmpty);
        expect(export.skipped, 1);
      }
      repository.knownHostKeys[entry.endpoint] = entry.publicKey;
      repository.sensitiveAuthentication = repository.sensitiveAuthentication
          .withAction(SensitiveAction.credentialEdit, false);
      expect(
        () => repository.exportKnownHosts([entry.endpoint], authorize: check),
        throwsStateError,
      );
    },
  );

  test(
    'import persists atomically, stays local and requires explicit replacement',
    () async {
      final check = await authorize();
      final items = imports('[127.0.0.1]:22');
      await expectLater(
        repository.importKnownHosts(
          items,
          expected: {endpoint: pin},
          replace: {},
          expectedEpoch: repository.epoch,
          authorize: check,
        ),
        throwsStateError,
      );
      expect(repository.knownHosts[endpoint], pin);
      await repository.importKnownHosts(
        items,
        expected: {endpoint: pin},
        replace: {endpoint},
        expectedEpoch: repository.epoch,
        authorize: check,
      );
      await repository.importKnownHosts(
        imports('new.test'),
        expected: {'[new.test]:22': null},
        replace: {},
        expectedEpoch: repository.epoch,
        authorize: check,
      );
      final reopened = Repository(directory, Uint8List(32));
      await reopened.load();
      expect(reopened.knownHosts[endpoint], importedPin);
      expect(reopened.knownHosts['[new.test]:22'], importedPin);
      expect(reopened.knownHosts['other:22'], 'ssh-ed25519 SHA256:other');
      expect(reopened.syncEntries().keys, isNot(contains('[new.test]:22')));
      expect(
        await File('${directory.path}/vault.salp')
            .readAsString(encoding: latin1),
        isNot(contains('kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk')),
      );
    },
  );

  test('stale preview or two selected keys for one endpoint cannot overwrite trust', () async {
    final check = await authorize();
    await expectLater(
      repository.importKnownHosts(
        imports('[127.0.0.1]:22'),
        expected: {endpoint: 'obsolete'},
        replace: {endpoint},
        expectedEpoch: repository.epoch,
        authorize: check,
      ),
      throwsStateError,
    );
    await expectLater(
      repository.importKnownHosts(
        [...imports('new.test'), ...imports('new.test')],
        expected: {'[new.test]:22': null},
        replace: {},
        expectedEpoch: repository.epoch,
        authorize: check,
      ),
      throwsStateError,
    );
    expect(repository.knownHosts, {
      endpoint: pin,
      'other:22': 'ssh-ed25519 SHA256:other',
    });
  });

  test('queued import cannot survive lock', () async {
    final check = await authorize();
    final write = repository.importKnownHosts(
      imports('new.test'),
      expected: {'[new.test]:22': null},
      replace: {},
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    repository.epoch++;
    repository.locked = true;
    await expectLater(write, throwsStateError);
    expect(repository.knownHosts.containsKey('[new.test]:22'), isFalse);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.knownHosts.containsKey('[new.test]:22'), isFalse);
  });

  test('import rechecks policy and leaves disk unchanged after failed durable write', () async {
    final check = await authorize();
    final write = repository.importKnownHosts(
      imports('new.test'),
      expected: {'[new.test]:22': null},
      replace: {},
      expectedEpoch: repository.epoch,
      authorize: check,
    );
    repository.sensitiveAuthentication = repository.sensitiveAuthentication
        .withAction(SensitiveAction.credentialEdit, false);
    await expectLater(write, throwsStateError);
    final refreshed = await authorize();
    await Directory('${directory.path}/vault.pending').create();
    await expectLater(
      repository.importKnownHosts(
        imports('new.test'),
        expected: {'[new.test]:22': null},
        replace: {},
        expectedEpoch: repository.epoch,
        authorize: refreshed,
      ),
      throwsA(isA<FileSystemException>()),
    );
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(repository.knownHosts.containsKey('[new.test]:22'), false);
    expect(reopened.knownHosts, repository.knownHosts);
  });
}
