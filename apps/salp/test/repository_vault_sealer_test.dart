import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';
import 'package:salp/core/vault_sealer.dart';

void main() {
  late Directory dir;
  late Repository repo;
  final key = Uint8List.fromList(List<int>.generate(32, (i) => i));

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('salp-vault-sealer-');
    repo = Repository(dir, key);
  });

  tearDown(() async {
    debugVaultSealOverride = null;
    await dir.delete(recursive: true);
  });

  Future<void> seedBaseline() async {
    await repo.upsert(
      Host(id: 'old', name: 'old', address: 'old.test'),
      const Credential(),
    );
  }

  Future<void> expectUnchangedBaseline(Uint8List before, int revision) async {
    expect(repo.hosts.map((h) => h.id), ['old']);
    expect(repo.revision.value, revision);
    expect(await File('${dir.path}/vault.pending').exists(), isFalse);
    expect(await File('${dir.path}/vault.salp').readAsBytes(), before);
  }

  test(
    'background sealer round-trips with a fresh nonce and rejects tampering',
    () async {
      final clear = Uint8List.fromList(
        utf8.encode('sealed-worker-payload-' * 4096),
      );

      final first = await sealVaultInBackground(clear, key);
      final second = await sealVaultInBackground(clear, key);

      expect(first, isNot(equals(second)));
      expect(VaultCipher().open(first, key), clear);
      expect(VaultCipher().open(second, key), clear);
      expect(
        utf8.decode(first, allowMalformed: true),
        isNot(contains('payload')),
      );
      final tampered = Uint8List.fromList(first)..[first.length - 1] ^= 1;
      expect(() => VaultCipher().open(tampered, key), throwsA(anything));
    },
  );

  test(
    'seal worker failure leaves disk untouched and the queue recovers',
    () async {
      await seedBaseline();
      final before = await File('${dir.path}/vault.salp').readAsBytes();
      final revision = repo.revision.value;
      debugVaultSealOverride = (clear, key) async {
        throw StateError('seal worker failed');
      };

      await expectLater(
        repo.upsert(
          Host(id: 'new', name: 'new', address: 'new.test'),
          const Credential(),
        ),
        throwsA(isA<StateError>()),
      );
      await expectUnchangedBaseline(before, revision);

      debugVaultSealOverride = (clear, key) async =>
          VaultCipher().seal(clear, key);
      await repo.upsert(
        Host(id: 'kept', name: 'kept', address: 'kept.test'),
        const Credential(),
      );
      final reopened = Repository(dir, key);
      await reopened.load();
      expect(reopened.hosts.map((h) => h.id), ['old', 'kept']);
    },
  );

  for (final invalidation in ['lock', 'epoch']) {
    test(
      '$invalidation during the seal wait does not rename or poison the queue',
      () async {
        await seedBaseline();
        final before = await File('${dir.path}/vault.salp').readAsBytes();
        final revision = repo.revision.value;
        final entered = Completer<void>();
        final release = Completer<void>();
        debugVaultSealOverride = (clear, key) {
          entered.complete();
          return release.future.then((_) => VaultCipher().seal(clear, key));
        };

        final write = repo.upsert(
          Host(id: 'new', name: 'new', address: 'new.test'),
          const Credential(),
        );
        await entered.future;
        if (invalidation == 'lock') {
          repo.locked = true;
        } else {
          repo.epoch++;
        }
        release.complete();

        await expectLater(write, throwsA(isA<StateError>()));
        await expectUnchangedBaseline(before, revision);

        repo.locked = false;
        debugVaultSealOverride = (clear, key) async =>
            VaultCipher().seal(clear, key);
        await repo.upsert(
          Host(id: 'kept', name: 'kept', address: 'kept.test'),
          const Credential(),
        );
        final reopened = Repository(dir, key);
        await reopened.load();
        expect(reopened.hosts.map((h) => h.id), ['old', 'kept']);
      },
    );
  }
}
