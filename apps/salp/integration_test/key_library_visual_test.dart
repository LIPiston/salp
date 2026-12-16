import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:salp/ui/key_editor.dart';
import 'package:salp/ui/dialogs.dart';

import '../test/support/selected_key_file.dart';
import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixturePath = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'independent encrypted key import, host references and real SSH authentication',
    (tester) async {
      final fixture = jsonDecode(
        await File('$fixturePath/public.json').readAsString(),
      ) as Map<String, dynamic>;
      final directory = await Directory.systemTemp.createTemp(
        'salp-key-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final keyFile = await File('$fixturePath/client_key')
          .copy('${directory.path}/team-key');
      final encrypted = await Process.run('ssh-keygen', [
        '-q',
        '-p',
        '-P',
        '',
        '-N',
        'fixture-passphrase',
        '-f',
        keyFile.path,
      ]);
      expect(encrypted.exitCode, 0);
      final picker = FilePickerPlatform.instance;
      FilePickerPlatform.instance = SelectedKeyPicker(
        Future.value([SelectedKeyFile(keyFile)]),
      );
      addTearDown(() => FilePickerPlatform.instance = picker);
      var repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        language: 'zh',
        preset: AppearancePreset.termiusBlueGray,
        themeMode: bool.fromEnvironment('SALP_LIGHT_WORKFLOWS')
            ? AppearanceThemeMode.light
            : AppearanceThemeMode.dark,
      );
      for (final id in ['first', 'second']) {
        final host = Host(
          id: id,
          name: id == 'first' ? '开发环境' : '部署环境',
          address: '127.0.0.1',
          port: fixture['port'] as int,
          username: fixture['username'] as String,
        );
        repo.hosts.add(host);
        repo.knownHosts[host.endpoint] =
            'ssh-ed25519 ${fixture['fingerprint']}';
      }
      final root = GlobalKey();
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> show() async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: SalpRepositoryApp(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(Workbench))).brightness,
          const bool.fromEnvironment('SALP_LIGHT_WORKFLOWS')
              ? Brightness.light
              : Brightness.dark,
        );
      }

      Future<void> navigateKeys() async {
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('library-nav-keys')));
        await tester.pumpAndSettle();
      }

      Future<void> selectKey(String id, String label) async {
        await tester.tap(find.byKey(const Key('library-nav-hosts')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('host-inspect-$id')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('host-detail-edit')));
        await tester.pumpAndSettle();
        final selector = find.byKey(const Key('host-saved-key'));
        await tester.ensureVisible(selector);
        await tester.pumpAndSettle();
        await tester.tap(selector);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('host-editor-save')));
        await tester.pumpAndSettle();
        await until(
          tester,
          () =>
              repo.credentials[id] != null &&
              (label == '不使用独立密钥'
                  ? repo.credentials[id]!.keyId.isEmpty
                  : repo.credentials[id]!.keyId.isNotEmpty),
        );
      }

      await show();
      await navigateKeys();
      await shot(tester, root, 'keys-empty');
      await tester.tap(find.byKey(const Key('key-import')));
      await tester.pumpAndSettle();
      await until(
        tester,
        () => tester
            .widget<TextField>(find.byKey(const Key('key-private')))
            .controller!
            .text
            .isNotEmpty,
      );
      await tester.enterText(find.byKey(const Key('key-name')), '团队部署密钥');
      await tester.enterText(
        find.byKey(const Key('key-passphrase')),
        'fixture-passphrase',
      );
      await tester.tap(find.byKey(const Key('key-save')));
      await until(tester, () => repo.sshKeys.length == 1);
      await tester.pumpAndSettle();
      final keyId = repo.sshKeys.single.id;
      expect(find.textContaining('BEGIN OPENSSH'), findsNothing);
      expect(find.text('fixture-passphrase'), findsNothing);
      await shot(tester, root, 'keys-editor');
      await tester.tap(find.byKey(const Key('key-editor-close')));
      await tester.pumpAndSettle();
      await selectKey('first', '团队部署密钥');
      await selectKey('second', '团队部署密钥');
      expect(
        repo.credentials.values.every(
          (c) =>
              c.keyId == keyId && c.privateKey.isEmpty && c.passphrase.isEmpty,
        ),
        true,
      );
      await tester.pumpWidget(const SizedBox());
      repo = Repository(directory, Uint8List(32));
      await repo.load();
      expect(repo.sshKeys.single.passphrase, 'fixture-passphrase');
      await show();
      final dynamic workbench = tester.state(find.byType(Workbench));
      for (final id in ['first', 'second']) {
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('host-inspect-$id')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('host-detail-connect')));
        await until(
          tester,
          () =>
              workbench.tabs.length == (id == 'first' ? 1 : 2) &&
              workbench.tabs.last.terminal.host.id == id &&
              workbench.tabs.last.terminal.connected as bool,
        );
        final session = workbench.tabs.last.terminal;
        await session.send("printf 'KEY_AUTH_%s\\n' '$id'\n");
        await until(
          tester,
          () =>
              session.terminal.buffer.getText().contains('KEY_AUTH_$id')
                  as bool,
        );
        debugPrint('KEY_AUTH_OK $id shared-id no-embedded-private-key');
      }
      await navigateKeys();
      await shot(tester, root, 'keys-cards');
      await tester.tap(find.byKey(Key('key-delete-$keyId')));
      await tester.pumpAndSettle();
      expect(repo.sshKeys, hasLength(1));
      expect(find.textContaining('先移除'), findsOneWidget);
      await shot(tester, root, 'keys-protected-delete');
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      UiRecording? recording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/keys-workflow.mp4');
      addTearDown(() async => recording?.stop());
      await tester.tap(find.byKey(Key('key-card-$keyId')));
      await tester.pumpAndSettle();
      expect(find.textContaining('BEGIN OPENSSH'), findsNothing);
      await shot(tester, root, 'keys-references');
      await tester.enterText(find.byKey(const Key('key-name')), '需要放弃的草稿');
      final linkedHost = find.descendant(
        of: find.byType(KeyEditor),
        matching: find.text('开发环境'),
      );
      await tester.ensureVisible(linkedHost);
      await tester.pumpAndSettle();
      await tester.tap(linkedHost);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      await shot(tester, root, 'keys-linked-host');
      expect(
        tester.widget<HostEditor>(find.byType(HostEditor)).host?.id,
        'first',
      );
      await tester.tap(find.byKey(const Key('host-editor-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-keys')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'keys-return-after-discard');
      expect(find.byKey(const Key('key-name')), findsNothing);
      await tester.tap(find.byKey(Key('key-card-$keyId')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('key-name')), '团队部署密钥 · 已更新');
      await tester.tap(find.byKey(const Key('key-save')));
      await until(tester, () => repo.sshKeys.single.name.endsWith('已更新'));
      await tester.pumpAndSettle();
      await shot(tester, root, 'keys-renamed');
      await recording?.stop();
      recording = null;
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await shot(tester, root, 'keys-zh-390');
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'en',
        ),
      );
      await tester.pumpAndSettle();
      await shot(tester, root, 'keys-en-390');
      expect(tester.takeException(), isNull);
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'zh',
        ),
      );
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('key-editor-close')));
      await tester.pumpAndSettle();
      await selectKey('first', '不使用独立密钥');
      await selectKey('second', '不使用独立密钥');
      await navigateKeys();
      await tester.tap(find.byKey(Key('key-delete-$keyId')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await until(tester, () => repo.sshKeys.isEmpty);
      await tester.pumpAndSettle();
      final reloaded = Repository(directory, Uint8List(32));
      await reloaded.load();
      expect(reloaded.sshKeys, isEmpty);
      expect(reloaded.credentials.values.every((c) => c.keyId.isEmpty), true);
      for (final tab in workbench.tabs.toList()) {
        await tab.close();
      }
      await tester.pumpWidget(const SizedBox());
      debugPrint(
        'KEY_LIBRARY_OK real-file encrypted-PEM import reload two-host-references real-SSH rename block-referenced-delete detach delete zh-en-390-1280',
      );
    },
    skip: fixturePath == null,
  );
}
