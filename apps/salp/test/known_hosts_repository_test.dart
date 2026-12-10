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
