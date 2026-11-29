import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';

Future<void> writeVault(
  Directory directory,
  Uint8List key,
  Map<String, dynamic> data,
) async {
  final bytes = VaultCipher().seal(
    Uint8List.fromList(utf8.encode(jsonEncode(data))),
    key,
  );
  await File('${directory.path}/vault.salp').writeAsBytes(bytes, flush: true);
}

void main() {
  test('legacy or malformed appearance restores safe defaults', () async {
    final directory = await Directory.systemTemp.createTemp('salp-appearance-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      expect(repository.appearance.value, const AppearanceSettings());

      await writeVault(directory, key, {
        'hosts': <Object>[],
        'credentials': <String, Object>{},
        'knownHosts': <String, String>{},
      });
      await repository.load();
      expect(repository.appearance.value, const AppearanceSettings());
      expect(repository.appearance.value.showStatusBarHints, isFalse);

      await writeVault(directory, key, {
        'hosts': <Object>[],
        'credentials': <String, Object>{},
        'knownHosts': <String, String>{},
        'appearance': {
          'preset': 'violet-unknown',
          'uiFontFamily': 42,
          'uiFontSize': 'not-a-number',
          'terminalFontFamily': '   ',
          'terminalFontSize': 1000,
        },
      });
      await repository.load();
      final restored = repository.appearance.value;
      expect(restored.preset, AppearancePreset.graphiteTeal);
      expect(restored.uiFontFamily, isNull);
      expect(restored.uiFontSize, AppearanceSettings.defaultUiFontSize);
      expect(restored.terminalFontFamily, isNull);
      expect(restored.terminalFontSize, AppearanceSettings.maxTerminalFontSize);
      expect(restored.showStatusBarHints, isFalse);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'valid appearance persists encrypted and never enters syncEntries',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'salp-appearance-',
      );
      final key = Uint8List(32);
      try {
        final repository = Repository(directory, key)
          ..snippets['sync-me'] = 'ok';
        final syncBefore = jsonEncode(repository.syncEntries());
        const appearance = AppearanceSettings(
          preset: AppearancePreset.slateAzure,
          uiFontFamily: 'Fixture UI Font',
          uiFontSize: 16,
          terminalFontFamily: 'Fixture Mono',
          terminalFontSize: 18,
          showStatusBarHints: true,
        );
        await repository.update((draft) => draft.appearance.value = appearance);

        expect(repository.appearance.value, appearance);
        expect(jsonEncode(repository.syncEntries()), syncBefore);
        final disk = await File('${directory.path}/vault.salp').readAsBytes();
        final raw = utf8.decode(disk, allowMalformed: true);
        expect(raw, isNot(contains('Fixture UI Font')));
        expect(raw, isNot(contains('slateAzure')));

        final reopened = Repository(directory, key);
        await reopened.load();
        expect(reopened.appearance.value, appearance);
        expect(reopened.syncEntries(), repository.syncEntries());
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('appearance notifier changes only after a real vault commit', () async {
    final directory = await Directory.systemTemp.createTemp('salp-appearance-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      var notifications = 0;
      repository.appearance.addListener(() => notifications++);

      final staleEpoch = repository.epoch;
      repository.epoch++;
      await expectLater(
        repository.update(
          (draft) => draft.appearance.value = const AppearanceSettings(
            preset: AppearancePreset.nocturneAmber,
          ),
          authority: staleEpoch,
        ),
        throwsStateError,
      );
      expect(notifications, 0);
      expect(repository.appearance.value, const AppearanceSettings());

      // Force the encrypted temporary write to succeed but the commit rename
      // to fail: a failed transaction must not publish the draft appearance.
      await Directory('${directory.path}/vault.salp').create();
      await expectLater(
        repository.update(
          (draft) => draft.appearance.value = const AppearanceSettings(
            preset: AppearancePreset.nocturneAmber,
          ),
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(notifications, 0);
      expect(repository.appearance.value, const AppearanceSettings());
      expect(
        File('${directory.path}/vault.pending').existsSync(),
        false,
        reason: 'failed commit must remove its pending temporary file',
      );
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
