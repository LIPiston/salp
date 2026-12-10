import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/ssh_key.dart';
import 'package:salp/core/sync.dart';
import 'package:salp/core/vault_cipher.dart';

import 'support/key_fixture.dart';

void main() {
  late Directory directory;
  late Repository repo;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('salp-keys-test-');
    repo = Repository(directory, Uint8List(32));
  });
  tearDown(() => directory.delete(recursive: true));
  Future<SavedSshKey> key({String name = 'Shared key'}) =>
      SavedSshKey.parse(id: 'shared', name: name, privateKey: testPrivateKey);
  Host host(String id) => Host(id: id, name: id, address: '$id.example');

  test(
    'independent keys encrypt, reload, edit and delete without a host',
    () async {
      final saved = await key();
      await repo.saveSshKey(saved, repo.epoch);
      expect(repo.hosts, isEmpty);
      final disk = File('${directory.path}/vault.salp').readAsBytesSync();
      expect(latin1.decode(disk), isNot(contains('OPENSSH PRIVATE')));
      final loaded = Repository(directory, Uint8List(32));
      await loaded.load();
      expect(loaded.sshKeys.single.toJson(), saved.toJson());
      expect(saved.algorithm, 'ssh-ed25519');
      expect(saved.fingerprint, startsWith('SHA256:'));
      expect(saved.publicKey, startsWith('ssh-ed25519 '));
      await loaded.saveSshKey(
        await key(name: 'Renamed'),
        loaded.epoch,
        expected: saved,
      );
      await loaded.load();
      expect(loaded.sshKeys.single.name, 'Renamed');
      await loaded.removeSshKey('shared', loaded.epoch);
      await loaded.load();
      expect(loaded.sshKeys, isEmpty);
    },
  );

  test(
    'generated Ed25519 and RSA keys parse and retain encrypted passphrases',
    () async {
      for (final algorithm in SshKeyAlgorithm.values) {
        final generated = await SavedSshKey.generate(
          id: 'generated-${algorithm.name}',
          name: 'Generated ${algorithm.label}',
          algorithm: algorithm,
          passphrase: 'generated-secret',
        );
        final parsed = await SavedSshKey.parse(
          id: generated.id,
          name: generated.name,
          privateKey: generated.privateKey,
          passphrase: 'generated-secret',
        );
        expect(parsed.algorithm, algorithm.sshName);
        expect(parsed.publicKey, startsWith('${algorithm.sshName} '));
        expect(parsed.fingerprint, startsWith('SHA256:'));
        expect(generated.privateKey, contains('BEGIN OPENSSH PRIVATE KEY'));
        expect(SSHKeyPair.isEncryptedPem(generated.privateKey), true);
        expect(
          () => SSHKeyPair.fromPem(generated.privateKey, 'wrong-passphrase'),
          throwsA(anything),
        );
        final other = await SavedSshKey.generate(
          id: 'other-${algorithm.name}',
          name: 'Other',
          algorithm: algorithm,
        );
        expect(other.fingerprint, isNot(generated.fingerprint));
        expect(SSHKeyPair.isEncryptedPem(other.privateKey), false);
        await repo.saveSshKey(generated, repo.epoch);
        await repo.upsert(
          host(algorithm.name),
          Credential(keyId: generated.id),
        );
        await repo.load();
        expect(repo.sshKey(generated.id)!.toJson(), generated.toJson());
        expect(repo.credentials[algorithm.name]!.privateKey, isEmpty);
        expect(
          repo.sshCredential(algorithm.name).privateKey,
          generated.privateKey,
        );
        final disk = latin1.decode(
          File('${directory.path}/vault.salp').readAsBytesSync(),
        );
        expect(disk, isNot(contains('generated-secret')));
        expect(disk, isNot(contains(generated.privateKey)));
      }
    },
  );

  test(
    'generation rejects invalid metadata before doing expensive work',
    () async {
      for (final input in [
        (id: '../bad', name: 'Key', passphrase: ''),
        (id: 'valid', name: '  ', passphrase: ''),
        (id: 'valid', name: 'Bad\nname', passphrase: ''),
        (id: 'valid', name: 'Key', passphrase: 'x' * 4097),
      ]) {
        await expectLater(
          SavedSshKey.generate(
            id: input.id,
            name: input.name,
            passphrase: input.passphrase,
          ),
          throwsA(isA<FormatException>()),
        );
      }
    },
  );

  test(
    'two hosts share one key; referenced deletion and dangling saves fail',
    () async {
      await repo.saveSshKey(await key(), repo.epoch);
      for (final id in ['first', 'second']) {
        await repo.upsert(host(id), const Credential(keyId: 'shared'));
        expect(repo.credentials[id]!.privateKey, isEmpty);
        expect(repo.sshCredential(id).privateKey, testPrivateKey);
      }
      await expectLater(
        repo.removeSshKey('shared', repo.epoch),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repo.upsert(host('missing'), const Credential(keyId: 'absent')),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        repo.upsert(
          host('mixed'),
          const Credential(keyId: 'shared', useAgent: true),
        ),
        throwsA(isA<FormatException>()),
      );
      expect(repo.hosts.map((h) => h.id), ['first', 'second']);
      await repo.upsert(host('first'), const Credential());
      await expectLater(
        repo.removeSshKey('shared', repo.epoch),
        throwsA(isA<StateError>()),
      );
      await repo.upsert(host('second'), const Credential());
      await repo.removeSshKey('shared', repo.epoch);
      expect(repo.sshKeys, isEmpty);
      repo.credentials['first'] = const Credential(keyId: 'absent');
      expect(() => repo.sshCredential('first'), throwsA(isA<StateError>()));
    },
  );

  test(
    'sync carries one key and preserves references; rejects orphaned merge',
    () async {
      await repo.saveSshKey(await key(), repo.epoch);
      await repo.upsert(host('first'), const Credential(keyId: 'shared'));
      final entries = repo.syncEntries();
      expect(entries.keys, contains('key:shared'));
      Repository.validateSyncEntries(entries);
      final sealed = await SyncVault.create(entries, 'test-vault-password');
      expect(utf8.decode(sealed.bytes), isNot(contains('OPENSSH PRIVATE')));
      final opened = await SyncVault.open(sealed.bytes, 'test-vault-password');
      expect(opened.entries, entries);
      final other = Repository(
        Directory('${directory.path}/other')..createSync(),
        Uint8List(32),
      );
      await other.applySync(
        entries,
        base: entries,
        endpoint: '',
        keyPin: '',
        backup: {},
        authority: other.epoch,
      );
      await other.load();
      expect(other.sshKeys.single.id, 'shared');
      expect(other.credentials['first']!.privateKey, isEmpty);
      expect(other.sshCredential('first').privateKey, testPrivateKey);
      final broken = {...entries}..remove('key:shared');
      expect(
        () => Repository.validateSyncEntries(broken),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        other.applySync(
          broken,
          base: {},
          endpoint: '',
          keyPin: '',
          backup: {},
          authority: other.epoch,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(other.sshKeys.single.id, 'shared');
    },
  );

  test('replacing shared key material updates every reference and rejects stale edits', () async {
    final original = await key();
    await repo.saveSshKey(original, repo.epoch);
    for (final id in ['first', 'second']) {
      await repo.upsert(host(id), const Credential(keyId: 'shared'));
    }
    final replacement = await SavedSshKey.parse(
      id: 'shared',
      name: 'Protected replacement',
      privateKey: testEncryptedKey,
      passphrase: 'test-passphrase',
    );
    await repo.saveSshKey(replacement, repo.epoch, expected: original);
    await repo.load();
    for (final id in ['first', 'second']) {
      expect(repo.credentials[id]!.keyId, 'shared');
      expect(repo.credentials[id]!.privateKey, isEmpty);
      expect(repo.sshCredential(id).privateKey, testEncryptedKey);
      expect(repo.sshCredential(id).passphrase, 'test-passphrase');
    }
    await expectLater(
      repo.saveSshKey(original, repo.epoch, expected: original),
      throwsA(isA<StateError>()),
    );
    expect(repo.sshKeys.single.toJson(), replacement.toJson());
  });

  test('old embedded credentials remain usable and stale edits cannot recreate keys', () async {
    await repo.upsert(
      host('old'),
      const Credential(privateKey: testPrivateKey),
    );
    final file = File('${directory.path}/vault.salp');
    final cipher = VaultCipher();
    final old = jsonDecode(
      utf8.decode(cipher.open(await file.readAsBytes(), Uint8List(32))),
    ) as Map<String, dynamic>;
    old.remove('sshKeys');
    await file.writeAsBytes(
      cipher.seal(
        Uint8List.fromList(utf8.encode(jsonEncode(old))),
        Uint8List(32),
      ),
    );
    await repo.load();
    expect(repo.sshKeys, isEmpty);
    expect(repo.sshCredential('old').privateKey, testPrivateKey);
    final saved = await key();
    await repo.saveSshKey(saved, repo.epoch);
    await repo.removeSshKey(saved.id, repo.epoch);
    await expectLater(
      repo.saveSshKey(await key(name: 'stale'), repo.epoch, expected: saved),
      throwsA(isA<StateError>()),
    );
    repo.locked = true;
    await expectLater(
      repo.saveSshKey(saved, repo.epoch),
      throwsA(isA<StateError>()),
    );
  });

  test('encrypted PEM validates passphrase and invalid material never leaks in errors', () async {
    final saved = await SavedSshKey.parse(
      id: 'encrypted',
      name: 'Protected',
      privateKey: testEncryptedKey,
      passphrase: 'test-passphrase',
    );
    expect(saved.fingerprint, (await key()).fingerprint);
    for (final pem in [
      'SECRET_BAD_KEY',
      testEncryptedKey,
      'x' * (1024 * 1024 + 1),
    ]) {
      try {
        await SavedSshKey.parse(
          id: 'bad',
          name: 'Invalid',
          privateKey: pem,
          passphrase: 'WRONG_SECRET',
        );
        fail('invalid key accepted');
      } catch (error) {
        expect(error, isA<FormatException>());
        expect('$error', isNot(contains('SECRET')));
        expect('$error', isNot(contains('PRIVATE KEY')));
      }
    }
  });
}
