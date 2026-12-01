import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/repository.dart';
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

  test('removal persists only selected trust and tolerates a missing row', () async {
    final check = await authorize();
    await repository.removeKnownHost(endpoint,
        expectedEpoch: repository.epoch, authorize: check);
    await repository.removeKnownHost(endpoint,
        expectedEpoch: repository.epoch, authorize: check);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.knownHosts, {'other:22': 'ssh-ed25519 SHA256:other'});
    expect(repository.knownHosts, reopened.knownHosts);
  });

  test('queued removal cannot outlive lock epoch', () async {
    final check = await authorize();
    final removal = repository.removeKnownHost(endpoint,
        expectedEpoch: repository.epoch, authorize: check);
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
    final removal = repository.removeKnownHost(endpoint,
        expectedEpoch: repository.epoch, authorize: check);
    repository.sensitiveAuthentication = repository.sensitiveAuthentication
        .withAction(SensitiveAction.credentialEdit, false);
    await expectLater(removal, throwsStateError);
    expect(repository.knownHosts[endpoint], pin);
  });

  test('failed durable write retains visible and persisted trust', () async {
    final check = await authorize();
    await Directory('${directory.path}/vault.pending').create();
    await expectLater(
      repository.removeKnownHost(endpoint,
          expectedEpoch: repository.epoch, authorize: check),
      throwsA(isA<FileSystemException>()),
    );
    expect(repository.knownHosts[endpoint], pin);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.knownHosts[endpoint], pin);
  });
}
