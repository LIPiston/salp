import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/known_hosts_import.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import '../test/support/selected_key_file.dart';
import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixturePath = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'known_hosts preview, replacement, vault reload and real SSH trust',
    (tester) async {
      final fixture = jsonDecode(
        await File('$fixturePath/public.json').readAsString(),
      ) as Map;
      final directory = await Directory.systemTemp.createTemp(
        'salp-known-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final host = Host(
        id: 'imported',
        name: '导入信任测试',
        address: '127.0.0.1',
        port: fixture['port'] as int,
        username: fixture['username'] as String,
      );
      final public = (await File(
        '$fixturePath/host_key.pub',
      ).readAsString()).trim();
      final scan = File('${directory.path}/known_hosts');
      await scan.writeAsString('''
# OpenSSH fixture
${host.endpoint} $public
deploy.example,backup.example $public
|1|hidden|hash $public
@cert-authority *.example $public
broken entry
''');
      // A second, RSA-only local server proves that imported ssh-rsa pins also
      // match the RSA SHA2 signature name negotiated by the real transport.
      final rsaKey = '${directory.path}/host_rsa';
      final generated = await Process.run('ssh-keygen', [
        '-q',
        '-t',
        'rsa',
        '-b',
        '3072',
        '-N',
        '',
        '-f',
        rsaKey,
      ]);
      expect(generated.exitCode, 0, reason: '${generated.stderr}');
      final listener = await ServerSocket.bind('127.0.0.1', 0);
      final rsaPort = listener.port;
      await listener.close();
      final config = File('${directory.path}/sshd_config');
      await config.writeAsString('''
ListenAddress 127.0.0.1
Port $rsaPort
HostKey $rsaKey
PidFile ${directory.path}/sshd.pid
AuthorizedKeysFile $fixturePath/authorized_keys
StrictModes no
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
PermitRootLogin no
LogLevel ERROR
''');
      final rsaServer = await Process.start('/usr/bin/sshd', [
        '-D',
        '-e',
        '-f',
        config.path,
      ]);
      final rsaErrors = <int>[];
      rsaServer.stderr.listen(rsaErrors.addAll);
      rsaServer.stdout.drain<void>();
      addTearDown(() async {
        rsaServer.kill();
        await rsaServer.exitCode;
      });
      for (var attempt = 0; attempt < 100; attempt++) {
        try {
          final socket = await Socket.connect(
            '127.0.0.1',
            rsaPort,
            timeout: const Duration(milliseconds: 100),
          );
          socket.destroy();
          break;
        } on SocketException {
          if (attempt == 99) {
            fail('RSA server did not start: ${utf8.decode(rsaErrors)}');
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }
      final rsaHost = Host(
        id: 'rsa-imported',
        name: 'RSA 信任测试',
        address: '127.0.0.1',
        port: rsaPort,
        username: host.username,
      );
      final rsaPublic = (await File('$rsaKey.pub').readAsString()).trim();
      await scan.writeAsString(
        '${rsaHost.endpoint} $rsaPublic\n',
        mode: FileMode.append,
      );
      final ecdsaKey = '${directory.path}/host_ecdsa';
      expect(
        (await Process.run('ssh-keygen', [
          '-q',
          '-t',
          'ecdsa',
          '-b',
          '256',
          '-N',
          '',
          '-f',
          ecdsaKey,
        ])).exitCode,
        0,
      );
      await scan.writeAsString(
        'ecdsa.example ${await File('$ecdsaKey.pub').readAsString()}',
        mode: FileMode.append,
      );
      final parsed = KnownHostsImport.parse(await scan.readAsString());
      for (final entry in parsed.entries) {
        final path = entry.algorithm == 'ssh-rsa'
            ? '$rsaKey.pub'
            : entry.algorithm.startsWith('ecdsa')
            ? '$ecdsaKey.pub'
            : '$fixturePath/host_key.pub';
        final checked = await Process.run('ssh-keygen', ['-lf', path]);
        expect(checked.exitCode, 0);
        expect(checked.stdout, contains(entry.fingerprint));
      }
      debugPrint(
        'KNOWN_HOSTS_OPENSSH_OK Ed25519 RSA3072 ECDSA256 SHA256 fingerprints',
      );
      var repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        language: 'zh',
        preset: AppearancePreset.termiusBlueGray,
      );
      repo.masterPassword = await MasterPassword.create(
        'fixture-trust-password',
      );
      for (final target in [host, rsaHost]) {
        repo.hosts.add(target);
        repo.credentials[target.id] = Credential(
          privateKey: await File('$fixturePath/client_key').readAsString(),
        );
      }
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 SHA256:previous';
      await repo.save();
      final originalPicker = FilePickerPlatform.instance;
      addTearDown(() => FilePickerPlatform.instance = originalPicker);
      FilePickerPlatform.instance = SelectedKeyPicker(
        Future.value([SelectedKeyFile(scan)]),
      );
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
      }

      await show();
      await tester.tap(find.byKey(const Key('library-nav-known-hosts')));
      await tester.pumpAndSettle();
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      if (evidence != null) await Directory(evidence).create(recursive: true);
      UiRecording? recording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/known-hosts-workflow.mp4');
      addTearDown(() async => recording?.stop());
      await tester.tap(find.byKey(const Key('known-hosts-import')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('known-import-dialog')), findsNothing);
      expect(find.text('修改凭据或主机信任前验证主密码'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).last,
        'fixture-trust-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '确定'));
      await until(
        tester,
        () =>
            find.byKey(const Key('known-import-dialog')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      await shot(tester, root, 'known-hosts-preview');
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await shot(tester, root, 'known-hosts-preview-390');
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      final conflict = find.byKey(
        ValueKey('known-import-${host.endpoint}-${fixture['fingerprint']}'),
      );
      expect(tester.widget<CheckboxListTile>(conflict).value, false);
      await tester.tap(
        find.descendant(of: conflict, matching: find.byType(Checkbox)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '导入所选'));
      await tester.pumpAndSettle();
      await shot(tester, root, 'known-hosts-replace');
      await tester.tap(find.widgetWithText(TextButton, '取消').last);
      await tester.pumpAndSettle();
      expect(repo.knownHosts[host.endpoint], endsWith('SHA256:previous'));
      await tester.tap(find.widgetWithText(FilledButton, '导入所选'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await until(
        tester,
        () =>
            repo.knownHosts.length == 5 &&
            repo.knownHosts[host.endpoint] ==
                'ssh-ed25519 ${fixture['fingerprint']}',
      );
      await until(tester, () => find.byType(SnackBar).evaluate().isEmpty);
      await tester.pumpAndSettle();
      await shot(tester, root, 'known-hosts-cards');
      await tester.tap(find.byKey(Key('known-host-card-${host.endpoint}')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'known-hosts-details');
      await tester.tap(find.widgetWithText(OutlinedButton, '复制公开指纹'));
      await tester.pumpAndSettle();
      expect(
        (await Clipboard.getData(Clipboard.kTextPlain))!.text,
        fixture['fingerprint'],
      );
      await until(tester, () => find.byType(SnackBar).evaluate().isEmpty);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await shot(tester, root, 'known-hosts-zh-390');
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'en',
        ),
      );
      await tester.pumpAndSettle();
      await shot(tester, root, 'known-hosts-en-390');
      await recording?.stop();
      recording = null;
      final disk = latin1.decode(
        await File('${directory.path}/vault.salp').readAsBytes(),
      );
      expect(disk, isNot(contains(fixture['fingerprint'] as String)));
      expect(disk, isNot(contains(host.endpoint)));
      await tester.pumpWidget(const SizedBox());
      repo = Repository(directory, Uint8List(32));
      await repo.load();
      expect(repo.knownHosts.length, 5);
      for (final target in [host, rsaHost]) {
        var asked = false;
        final ssh = await SshConnection.connect(repo, target, (
          _,
          _,
          _,
          _,
        ) async {
          asked = true;
          return false;
        }, (_) async => null);
        try {
          expect(
            utf8.decode(await ssh.client.run('printf IMPORTED_TRUST_OK')),
            'IMPORTED_TRUST_OK',
          );
          expect(asked, false);
        } finally {
          await ssh.close();
        }
        debugPrint(
          'KNOWN_HOSTS_AUTH_OK ${target.id} encrypted-reload no-new-trust-prompt',
        );
      }
      tester.view.physicalSize = const Size(1280, 800);
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'zh',
        ),
      );
      await show();
      await tester.tap(find.byKey(const Key('host-card-imported')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-connect')));
      final dynamic workbench = tester.state(find.byType(Workbench));
      await until(
        tester,
        () =>
            workbench.tabs.length == 1 &&
            workbench.tabs.last.terminal.connected as bool,
      );
      await shot(tester, root, 'known-hosts-connected');
      expect(tester.takeException(), isNull);
      for (final tab in workbench.tabs.toList()) {
        await tab.close();
      }
      await tester.pumpWidget(const SizedBox());
      debugPrint(
        'KNOWN_HOSTS_OK real-file preview replacement-confirmation encrypted-reload clipboard real-SSH Ed25519 RSA-SHA2 zh-en-390-1280',
      );
    },
    skip: fixturePath == null,
  );
}
