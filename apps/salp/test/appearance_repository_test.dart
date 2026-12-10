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
      expect(repository.appearance.value.autoReconnect, isFalse);
      expect(repository.appearance.value.importShellHistory, isFalse);
      expect(
        repository.appearance.value.autocompleteMode,
        TerminalAutocomplete.disabled,
      );
      expect(repository.appearance.value.copyOnSelect, isFalse);
      expect(repository.appearance.value.rightClickPaste, isFalse);
      expect(repository.appearance.value.bellSound, isFalse);
      expect(repository.appearance.value.brightBold, isFalse);
      expect(repository.appearance.value.terminalEmulation, 'xterm-256color');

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
          'autoReconnect': true,
          'importShellHistory': true,
          'autocompleteMode': 'shellHistory',
          'shellHistory': ['git status', 'ssh host'],
          'copyOnSelect': true,
          'rightClickPaste': true,
          'bellSound': true,
          'brightBold': true,
          'terminalEmulation': 'xterm',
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
      expect(restored.autoReconnect, isTrue);
      expect(restored.importShellHistory, isTrue);
      expect(restored.autocompleteMode, TerminalAutocomplete.shellHistory);
      expect(restored.shellHistory, ['git status', 'ssh host']);
      expect(restored.copyOnSelect, isTrue);
      expect(restored.rightClickPaste, isTrue);
      expect(restored.bellSound, isTrue);
      expect(restored.brightBold, isTrue);
      expect(restored.terminalEmulation, 'xterm');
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
          themeMode: AppearanceThemeMode.system,
          uiFontFamily: 'Fixture UI Font',
          uiFontSize: 16,
          terminalFontFamily: 'Fixture Mono',
          terminalFontSize: 18,
          showStatusBarHints: true,
          autoReconnect: true,
          importShellHistory: true,
          autocompleteMode: TerminalAutocomplete.shellHistory,
          shellHistory: ['git status', 'ssh host'],
          copyOnSelect: true,
          rightClickPaste: true,
          bellSound: true,
          brightBold: true,
          terminalEmulation: 'xterm',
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
        expect(reopened.appearance.value.shellHistory, [
          'git status',
          'ssh host',
        ]);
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
