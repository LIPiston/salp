// Native UI evidence; SSH/SFTP uses only the ephemeral verify_ssh.py fixture.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/quick_switch.dart';
import 'package:salp/ui/sftp_view.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, chord, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets('Termius library to real SFTP, upload, reuse and SSH', (
    tester,
  ) async {
    final config =
        jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
    final directory = await Directory.systemTemp.createTemp(
      'salp-termius-flow-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final local = await Directory('${directory.path}/local').create();
    final remote = await Directory('${directory.path}/remote').create();
    final source = await File('${local.path}/release-notes.txt')
        .writeAsString('SALP_SFTP_WORKFLOW_OK\n');
    await File('${remote.path}/README.txt')
        .writeAsString('Isolated loopback verification');
    final repo = Repository(directory, Uint8List(32));
    repo.appearance.value = const AppearanceSettings(
      preset: AppearancePreset.termiusBlueGray,
      language: 'zh',
    );
    final host = Host(
      id: 'loopback',
      name: '本机开发环境',
      address: '127.0.0.1',
      port: config['port'] as int,
      username: config['username'] as String,
      group: '开发',
    );
    repo.hosts.addAll([
      host,
      Host(
        id: 'api',
        name: 'API 服务',
        address: 'api.example.test',
        username: 'deploy',
        group: '生产',
      ),
      Host(
        id: 'web',
        name: 'Web 服务',
        address: 'web.example.test',
        username: 'deploy',
        group: '生产',
      ),
      Host(
        id: 'jump',
        name: '访问跳板',
        address: 'jump.example.test',
        username: 'operator',
        group: '生产',
      ),
      Host(
        id: 'rdp',
        name: '桌面工作站',
        address: 'desktop.example.test',
        protocol: Protocol.rdp,
        group: '开发',
      ),
    ]);
    repo.credentials[host.id] = Credential(
      privateKey: await File('$fixture/client_key').readAsString(),
    );
    repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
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
    final dynamic workbench = tester.state(find.byType(Workbench));
    final videoRoot = Platform.environment['SALP_UI_EVIDENCE'];
    final recording = videoRoot == null
        ? null
        : await UiRecording.start(root, '$videoRoot/library-workflow.mp4');
    try {
      await shot(tester, root, 'hosts-grid');
      await tester.tap(find.byKey(const Key('host-card-loopback')));
      await tester.pumpAndSettle();
      expect(workbench.tabs, isEmpty);
      expect(find.byKey(const Key('host-detail')), findsOneWidget);
      await tester.pumpAndSettle();
      await shot(tester, root, 'hosts-inspector');
      await tester.tap(find.byKey(const Key('host-detail-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-view-list')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'hosts-list');
      await chord(tester, LogicalKeyboardKey.keyK, shift: false);
      expect(find.byType(QuickSwitchDialog), findsOneWidget);
      await shot(tester, root, 'command-palette');
      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        '已知主机',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.tap(find.byKey(const Key('library-nav-hosts')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('host-overview-search')),
        'ssh -p 2200 deploy@new.example',
      );
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-editor-name')), findsOneWidget);
      expect(workbench.tabs, isEmpty);
      expect(repo.hosts.length, 5);
      await shot(tester, root, 'ssh-command-draft');
    } finally {
      await recording?.stop();
    }
    // Leave the unsaved draft mounted while entering and returning from SFTP.
    workbench.chooseFilesHost();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<QuickSwitchDialog>(find.byType(QuickSwitchDialog))
          .items
          .where((item) => item.title == '桌面工作站'),
      isEmpty,
    );
    await shot(tester, root, 'sftp-picker');
    await tester.enterText(
      find.byKey(const Key('quick-switch-search')),
      '127.0.0.1',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until(
      tester,
      () =>
          workbench.tabs.isNotEmpty &&
          workbench.tabs.first.files.directoryReady as bool,
    );
    final files = workbench.tabs.first.files as SftpSession;
    await files.local.open(local.path);
    await files.goTo(remote.path);
    await tester.pumpAndSettle();
    expect(find.byType(SftpView), findsOneWidget);
    await tester.tap(find.byKey(const Key('sftp-local-pane-header')));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey('sftp-local-entry-${source.path}'));
    await tester.tap(find.descendant(of: row, matching: find.byType(Checkbox)));
    // The row's double-click recognizer defers the single-click selection.
    await until(tester, () => files.local.selected.contains(source.path));
    expect(files.local.selected, contains(source.path));
    expect(files.directoryReady, isTrue);
    expect(utf8.decode(files.path), remote.path);
    await tester.tap(find.byTooltip('上传所选'));
    try {
      await until(
        tester,
        () =>
            files.jobs.isNotEmpty &&
            files.jobs.every((job) => job.state == TransferState.complete),
      );
    } finally {
      debugPrint(
        'SFTP_UPLOAD_STATE ${files.jobs.map((job) => '${job.name}: ${job.state} ${job.errorText ?? ''}').join(', ')}',
      );
      await shot(tester, root, 'sftp-upload');
    }
    expect(
      await File('${remote.path}/release-notes.txt').readAsString(),
      'SALP_SFTP_WORKFLOW_OK\n',
    );
    await tester.pumpAndSettle();
    workbench.chooseFilesHost();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick-switch-result-0')));
    await tester.pumpAndSettle();
    expect(workbench.tabs.length, 1);
    expect(workbench.tabs.first.files, same(files));
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-editor-name')), findsOneWidget);
    await tester.tap(find.byKey(const Key('host-editor-save')));
    await until(tester, () => repo.hosts.length == 6);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-detail-back')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('host-overview-search')), '');
    for (final language in ['zh', 'en']) {
      await repo.update((draft) {
        draft.appearance.value = draft.appearance.value.copyWith(
          language: language,
        );
      });
      for (final width in [1280.0, 390.0]) {
        tester.view.physicalSize = Size(width, 844);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await shot(tester, root, 'hosts-$language-${width.toInt()}');
      }
    }
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-card-loopback')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-detail')), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-detail-connect')));
    await until(
      tester,
      () =>
          workbench.tabs.length == 2 &&
          workbench.tabs.last.terminal.connected as bool,
    );
    final session = workbench.tabs.last.terminal;
    await session.send("printf 'TERMIUS_%s\\n' 'SSH_OK'\n");
    await until(
      tester,
      () =>
          session.terminal.buffer.getText().contains('TERMIUS_SSH_OK') as bool,
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'ssh-connected');
    expect(tester.takeException(), isNull);
    for (final tab in workbench.tabs.toList()) {
      await tab.close();
    }
    await tester.pumpWidget(const SizedBox());
    debugPrint(
      'TERMIUS_WORKFLOW_OK grid list inspector palette SSH-draft SFTP-picker real-upload existing-session-reuse zh-en-390-1280 real-SSH',
    );
  }, skip: fixture == null);
}
