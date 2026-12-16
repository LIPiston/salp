import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/ssh_key.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixturePath = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'generated keys persist, copy and authenticate through host references',
    (tester) async {
      final fixture = jsonDecode(
        await File('$fixturePath/public.json').readAsString(),
      ) as Map<String, dynamic>;
      final directory = await Directory.systemTemp.createTemp(
        'salp-generated-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      var repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        language: 'zh',
        preset: AppearancePreset.termiusBlueGray,
      );
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      Future<void> show() async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: SalpRepositoryApp(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      await tester.tap(find.byKey(const Key('library-nav-keys')));
      await tester.pumpAndSettle();
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      if (evidence != null) await Directory(evidence).create(recursive: true);
      UiRecording? recording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/keygen-workflow.mp4');
      addTearDown(() async => recording?.stop());
      final ids = <SshKeyAlgorithm, String>{};
      for (final algorithm in SshKeyAlgorithm.values) {
        await tester.tap(find.byKey(const Key('key-generate')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('key-name')),
          '${algorithm.label} 部署密钥',
        );
        if (algorithm != SshKeyAlgorithm.ed25519) {
          await tester.tap(find.byKey(const Key('key-algorithm')));
          await tester.pumpAndSettle();
          await tester.tap(find.text(algorithm.label).last);
          await tester.pumpAndSettle();
        }
        await tester.enterText(
          find.byKey(const Key('key-passphrase')),
          'native-generated-passphrase',
        );
        if (algorithm == SshKeyAlgorithm.ed25519) {
          await shot(tester, root, 'keygen-form');
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          await shot(tester, root, 'keygen-zh-390');
          await repo.update(
            (draft) => draft.appearance.value = draft.appearance.value.copyWith(
              language: 'en',
            ),
          );
          await tester.pumpAndSettle();
          await shot(tester, root, 'keygen-en-390');
          await repo.update(
            (draft) => draft.appearance.value = draft.appearance.value.copyWith(
              language: 'zh',
            ),
          );
          tester.view.physicalSize = const Size(1280, 800);
          await tester.pumpAndSettle();
        }
        final count = repo.sshKeys.length;
        await tester.tap(find.byKey(const Key('key-save')));
        await until(tester, () => repo.sshKeys.length == count + 1);
        await tester.pumpAndSettle();
        final saved = repo.sshKeys.singleWhere(
          (key) => key.algorithm == algorithm.sshName,
        );
        ids[algorithm] = saved.id;
        expect(find.textContaining('BEGIN OPENSSH'), findsNothing);
        expect(find.text('native-generated-passphrase'), findsNothing);
        final copy = find.byKey(const Key('key-copy-public'));
        await tester.ensureVisible(copy);
        await tester.pumpAndSettle();
        await tester.tap(copy);
        await tester.pumpAndSettle();
        final public = (await Clipboard.getData(Clipboard.kTextPlain))!.text!;
        expect(public, saved.publicKey);
        await File('$fixturePath/authorized_keys')
            .writeAsString('$public\n', mode: FileMode.append);
        final checkFile = File('${directory.path}/${algorithm.name}');
        await checkFile.writeAsString(saved.privateKey);
        expect(
          (await Process.run('chmod', ['600', checkFile.path])).exitCode,
          0,
        );
        final decoded = await Process.run('ssh-keygen', [
          '-y',
          '-P',
          'native-generated-passphrase',
          '-f',
          checkFile.path,
        ]);
        expect(decoded.exitCode, 0, reason: '${decoded.stderr}');
        expect(
          (decoded.stdout as String).trim().split(' ').take(2).join(' '),
          public,
        );
        final fingerprint = await Process.run('ssh-keygen', [
          '-lf',
          checkFile.path,
        ]);
        expect(fingerprint.exitCode, 0);
        expect(fingerprint.stdout, contains(saved.fingerprint));
        expect(
          fingerprint.stdout,
          startsWith(algorithm == SshKeyAlgorithm.ed25519 ? '256 ' : '3072 '),
        );
        await checkFile.delete();
        debugPrint(
          'KEYGEN_OPENSSH_OK ${algorithm.label} encrypted-PEM public-key fingerprint',
        );
        await until(tester, () => find.byType(SnackBar).evaluate().isEmpty);
        await tester.pumpAndSettle();
        await shot(tester, root, 'keygen-${algorithm.name}-saved');
        await tester.tap(find.byKey(const Key('key-editor-close')));
        await tester.pumpAndSettle();
      }
      await recording?.stop();
      recording = null;
      for (final algorithm in SshKeyAlgorithm.values) {
        await repo.upsert(
          Host(
            id: algorithm.name,
            name: '${algorithm.label} 测试主机',
            address: '127.0.0.1',
            port: fixture['port'] as int,
            username: fixture['username'] as String,
          ),
          const Credential(),
        );
        await repo.update((draft) {
          final host = draft.hosts.singleWhere((h) => h.id == algorithm.name);
          draft.knownHosts[host.endpoint] =
              'ssh-ed25519 ${fixture['fingerprint']}';
        });
        await tester.tap(find.byKey(const Key('library-nav-hosts')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('host-inspect-${algorithm.name}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('host-detail-edit')));
        await tester.pumpAndSettle();
        final selector = find.byKey(const Key('host-saved-key'));
        await tester.ensureVisible(selector);
        await tester.pumpAndSettle();
        await tester.tap(selector);
        await tester.pumpAndSettle();
        await tester.tap(find.text('${algorithm.label} 部署密钥').last);
        await tester.pumpAndSettle();
        await shot(tester, root, 'keygen-host-reference');
        await tester.tap(find.byKey(const Key('host-editor-save')));
        await until(
          tester,
          () => repo.credentials[algorithm.name]!.keyId == ids[algorithm],
        );
        await tester.pumpAndSettle();
      }
      final disk = latin1.decode(
        await File('${directory.path}/vault.salp').readAsBytes(),
      );
      expect(disk, isNot(contains('native-generated-passphrase')));
      for (final key in repo.sshKeys) {
        expect(disk, isNot(contains(key.privateKey)));
      }
      await tester.pumpWidget(const SizedBox());
      repo = Repository(directory, Uint8List(32));
      await repo.load();
      await show();
      final dynamic workbench = tester.state(find.byType(Workbench));
      for (final algorithm in SshKeyAlgorithm.values) {
        expect(repo.credentials[algorithm.name]!.privateKey, isEmpty);
        expect(repo.credentials[algorithm.name]!.passphrase, isEmpty);
        expect(
          repo.sshKey(ids[algorithm]!)!.passphrase,
          'native-generated-passphrase',
        );
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('host-inspect-${algorithm.name}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('host-detail-connect')));
        await until(
          tester,
          () =>
              workbench.tabs.length ==
                  ids.keys.toList().indexOf(algorithm) + 1 &&
              workbench.tabs.last.terminal.host.id == algorithm.name &&
              workbench.tabs.last.terminal.connected as bool,
        );
        final session = workbench.tabs.last.terminal;
        await session.send("printf 'GENERATED_%s_OK\\n' '${algorithm.name}'\n");
        await until(
          tester,
          () => session.terminal.buffer.getText().contains(
            'GENERATED_${algorithm.name}_OK',
          ) as bool,
        );
        debugPrint(
          'KEYGEN_AUTH_OK ${algorithm.label} vault-reload host-reference no-embedded-private-key',
        );
      }
      expect(tester.takeException(), isNull);
      for (final tab in workbench.tabs.toList()) {
        await tab.close();
      }
      await tester.pumpWidget(const SizedBox());
      debugPrint(
        'KEYGEN_OK real-UI Ed25519 RSA3072 encrypted-save clipboard OpenSSH real-SSH zh-en-390-1280',
      );
    },
    skip: fixturePath == null,
  );
}
