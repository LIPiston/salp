import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import '../test/support/sftp_fixture.dart';
import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets('SFTP outage and recovery keep the same workspace', (
    tester,
  ) async {
    final env = await SftpFixture.create(fixture!);
    addTearDown(env.close);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: env.repo),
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
    await files.goTo(env.remote);
    expect(utf8.decode(files.path), env.remote);
    await tester.pumpAndSettle();
    final previousClient = files.client;
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    UiRecording? recording;
    if (evidence != null) {
      await Directory(evidence).create(recursive: true);
      recording = await UiRecording.start(root, '$evidence/reconnect.mp4');
      addTearDown(() async {
        await recording?.stop();
        recording = null;
      });
    }
    env.gate.disconnect();
    await files.connection!.client.done;
    await tester.pumpAndSettle();
    await shot(tester, root, 'disconnected-desktop');
    expect(files.available, isFalse);
    expect(files.phase, SftpPhase.disconnected);
    env.gate.rejectConnections = true;
    await tester.tap(find.byTooltip('重新连接文件会话'));
    await until(
      tester,
      () => files.phase == SftpPhase.connectFailed && !files.connecting,
    );
    await tester.pumpAndSettle();
    expect(workbench.tabs.length, 1);
    expect(files.available, isFalse);
    await shot(tester, root, 'retry-failed');
    env.gate.rejectConnections = false;
    final forward = Completer<void>();
    env.gate.beforeForward = forward.future;
    await File('${env.remote}/new.txt').writeAsString('new after outage');
    await tester.tap(find.byTooltip('重新连接文件会话'));
    await until(tester, () => files.connecting);
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, root, 'reconnecting');
    forward.complete();
    env.gate.beforeForward = null;
    await until(
      tester,
      () =>
          files.available &&
          !files.loading &&
          files.entries.any((e) => e.filename == 'new.txt'),
    );
    await tester.pumpAndSettle();
    expect(workbench.tabs.length, 1);
    expect(workbench.tabs.single.files, same(files));
    expect(files.client, isNot(same(previousClient)));
    expect(utf8.decode(files.path), env.remote);
    await shot(tester, root, 'reconnected-desktop');
    await recording?.stop();
    recording = null;
    env.gate.disconnect();
    await files.connection!.client.done;
    tester.view.physicalSize = const Size(390, 300);
    await tester.pumpAndSettle();
    await shot(tester, root, 'disconnected-short');
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1280, 800);
    await Directory(env.remote).delete(recursive: true);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('重新连接文件会话'));
    await until(
      tester,
      () => files.available && !files.connecting && !files.loading,
    );
    await tester.pumpAndSettle();
    expect(files.directoryReady, isFalse);
    expect(files.error, isNotNull);
    expect(files.entries, hasLength(2));
    final menus = tester.widgetList<PopupMenuButton<String>>(
      find.byWidgetPredicate(
        (w) => w is PopupMenuButton<String> && w.tooltip == '文件操作',
      ),
    );
    expect(menus, isNotEmpty);
    expect(menus.every((menu) => !menu.enabled), isTrue);
    await shot(tester, root, 'directory-unavailable');
    await tester.tap(find.byTooltip('转到目录'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, env.root.path);
    await tester.tap(find.widgetWithText(FilledButton, '确定'));
    await until(tester, () => files.directoryReady && !files.loading);
    await tester.pumpAndSettle();
    expect(utf8.decode(files.path), env.root.path);
    expect(files.error, isNull);
    debugPrint(
      'SFTP_RECONNECT_UI_OK socket-outage stale-list-disabled failed-retry same-tab fresh-directory short-window missing-directory navigation-recovery',
    );
    await tester.pumpWidget(const SizedBox());
  }, skip: fixture == null);
}
