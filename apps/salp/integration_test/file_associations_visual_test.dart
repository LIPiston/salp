import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'file associations persist and open exact local and downloaded files',
    (tester) async {
      final config =
          jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
      final directory = await Directory('$fixture/associations-vault').create();
      final remote = await Directory('$fixture/associated-remote').create();
      final local = await Directory('$fixture/associated-local').create();
      final capture = File('$fixture/associated-received.json');
      final received = File('$fixture/associated-received.bin');
      final script = await File('$fixture/capture application.py')
          .writeAsString(
            'import json,sys,pathlib\n'
            'p=pathlib.Path(sys.argv[-1])\n'
            'pathlib.Path(sys.argv[2]).write_bytes(p.read_bytes())\n'
            'pathlib.Path(sys.argv[1]).write_text(json.dumps(sys.argv[3:]))\n',
          );
      final original = List<int>.generate(1024 * 1024 + 37, (i) => i % 251);
      final remoteFile = await File('${remote.path}/release ; literal.BIN')
          .writeAsBytes(original);
      final localFile = await File('${local.path}/local ; literal.bin')
          .writeAsBytes([0, 255, 42]);
      await File('${remote.path}/README.txt')
          .writeAsString('Unmatched text preview');
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        themeMode: AppearanceThemeMode.light,
        language: 'zh',
      );
      final host = Host(
        id: 'associations',
        name: '文件关联验证',
        address: '127.0.0.1',
        port: config['port'] as int,
        username: config['username'] as String,
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('主机操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开文件传输'));
      final dynamic workbench = tester.state(find.byType(Workbench));
      final files = workbench.tabs.single.files as SftpSession;
      addTearDown(files.close);
      await until(
        tester,
        () => files.phase == SftpPhase.connected && !files.loading,
      );
      await files.goTo(remote.path);
      await files.local.open(local.path);
      await tester.pumpAndSettle();

      Future<void> configure(String options, String title) async {
        await tester.tap(find.byTooltip(options));
        await tester.pumpAndSettle();
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
      }

      Future<void> fill(String key, String value) async {
        final field = find.byKey(Key(key));
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller!.text, value);
      }

      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      final recording = evidence == null
          ? null
          : await UiRecording.start(
              root,
              '$evidence/file-associations-workflow.mp4',
            );
      var stopped = false;
      addTearDown(() async {
        if (!stopped) await recording?.stop();
      });
      await configure('浏览选项', '文件关联');
      await tester.tap(find.byKey(const Key('association-add')));
      await tester.pumpAndSettle();
      await fill('association-extension', '*');
      await tester.tap(find.byKey(const Key('association-save')));
      await tester.pumpAndSettle();
      expect(repo.fileAssociations, isEmpty);
      expect(find.textContaining('请输入'), findsOneWidget);
      await fill('association-extension', 'BIN');
      await fill('association-executable', '/usr/bin/python3');
      final arguments =
          '${script.path}\n${capture.path}\n${received.path}\n--literal=two words\n{file}';
      await fill('association-arguments', arguments);
      await shot(tester, root, 'associations-editor-zh-wide');
      await tester.tap(find.byKey(const Key('association-save')));
      await until(tester, () => repo.fileAssociations.isNotEmpty);
      await tester.pumpAndSettle();
      await shot(tester, root, 'associations-list-zh-wide');
      final reopened = Repository(directory, repo.key);
      await reopened.load();
      expect(reopened.fileAssociations.single.arguments.last, '{file}');
      expect(
        jsonEncode(reopened.syncEntries()),
        isNot(contains('capture application')),
      );
      expect(
        latin1.decode(await File('${directory.path}/vault.salp').readAsBytes()),
        isNot(contains('capture application')),
      );
      await tester.tap(find.byKey(const ValueKey('association-edit-.bin')));
      await tester.pumpAndSettle();
      await fill('association-executable', '/cancelled');
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(repo.fileAssociations.single.executable, '/usr/bin/python3');
      await tester.tap(find.widgetWithText(TextButton, '关闭'));
      await tester.pumpAndSettle();

      Future<void> fileAction(String pane, String name, String action) async {
        final row = find.byKey(
          ValueKey(
            pane == 'sftp-local-pane'
                ? 'sftp-local-entry-${local.path}/$name'
                : 'sftp-entry-${base64.encode(utf8.encode(name))}',
          ),
        );
        await tester.tap(
          find.descendant(
            of: row,
            matching: find.byType(PopupMenuButton<String>),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }

      await fileAction('sftp-local-pane', 'local ; literal.bin', '打开');
      await until(tester, capture.existsSync);
      expect(jsonDecode(await capture.readAsString()), [
        '--literal=two words',
        localFile.path,
      ]);
      expect(await received.readAsBytes(), [0, 255, 42]);
      await capture.delete();
      final remoteLabel = find.descendant(
        of: find.byKey(const Key('sftp-remote-pane')),
        matching: find.text('release ; literal.BIN'),
      );
      await tester.tap(remoteLabel);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(remoteLabel);
      await until(
        tester,
        () =>
            capture.existsSync() &&
            files.jobs.isNotEmpty &&
            files.jobs.last.state == TransferState.complete,
      );
      final downloaded = File('${local.path}/release ; literal.BIN');
      expect(await downloaded.readAsBytes(), original);
      expect(await received.readAsBytes(), original);
      expect(jsonDecode(await capture.readAsString()), [
        '--literal=two words',
        downloaded.path,
      ]);
      expect(await remoteFile.readAsBytes(), original);
      await shot(tester, root, 'associations-opened-zh-wide');
      await fileAction('sftp-remote-pane', 'README.txt', '打开');
      await until(
        tester,
        () => find.text('Unmatched text preview').evaluate().isNotEmpty,
      );
      await tester.tap(find.widgetWithText(TextButton, '关闭'));
      await tester.pumpAndSettle();

      await configure('浏览选项', '文件关联');
      await tester.tap(find.byKey(const ValueKey('association-edit-.bin')));
      await tester.pumpAndSettle();
      await fill('association-executable', '/missing/application');
      await tester.tap(find.byKey(const Key('association-save')));
      await until(
        tester,
        () => repo.fileAssociations.single.executable == '/missing/application',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '关闭'));
      await tester.pumpAndSettle();
      await fileAction('sftp-remote-pane', 'release ; literal.BIN', '打开');
      await until(tester, () => find.text('保留双方').evaluate().isNotEmpty);
      await tester.tap(find.text('保留双方'));
      await until(
        tester,
        () =>
            files.jobs.length == 2 &&
            files.jobs.last.state == TransferState.complete,
      );
      await until(
        tester,
        () => find.textContaining('无法打开应用').evaluate().isNotEmpty,
      );
      expect(
        local
            .listSync()
            .whereType<File>()
            .where((f) => f.path.contains('.copy-'))
            .single
            .readAsBytesSync(),
        original,
      );
      await shot(tester, root, 'associations-open-error-zh-wide');
      await recording?.stop();
      stopped = true;

      for (final language in ['zh', 'en']) {
        await repo.update(
          (draft) => draft.appearance.value = draft.appearance.value.copyWith(
            language: language,
          ),
        );
        for (final width in [1280.0, 390.0]) {
          tester.view.physicalSize = Size(width, 844);
          await tester.pumpAndSettle();
          await configure(
            language == 'zh' ? '浏览选项' : 'Browse options',
            language == 'zh' ? '文件关联' : 'File associations',
          );
          await shot(
            tester,
            root,
            'associations-list-$language-${width.toInt()}',
          );
          await tester.tap(find.byKey(const ValueKey('association-edit-.bin')));
          await tester.pumpAndSettle();
          await shot(
            tester,
            root,
            'associations-editor-$language-${width.toInt()}',
          );
          expect(tester.takeException(), isNull);
          await tester.tap(
            find.widgetWithText(TextButton, language == 'zh' ? '取消' : 'Cancel'),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.widgetWithText(TextButton, language == 'zh' ? '关闭' : 'Close'),
          );
          await tester.pumpAndSettle();
        }
      }
      await tester.pumpWidget(const SizedBox());
      // ignore: avoid_print
      print(
        'FILE_ASSOCIATIONS_OK real-app local-menu remote-double-click full-download-over-1MiB literal-arguments encrypted-reload local-only cancel invalid failure-keeps-download conflict-complete unmatched-preview zh-en-390-1280',
      );
    },
    skip: fixture == null,
  );
}
