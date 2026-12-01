import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, chord, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets('file browsing survives workspace changes', (tester) async {
    final config =
        jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
    final directory = await Directory('$fixture/continuity').create();
    await Directory('${directory.path}/child').create();
    await File('${directory.path}/alpha.txt').writeAsString('alpha');
    await File('${directory.path}/beta.txt').writeAsString('beta beta beta');
    await File('${directory.path}/.hidden.txt').writeAsString('hidden');
    final repo = Repository(
      Directory('$fixture/continuity-repo'),
      Uint8List(32),
    );
    await repo.directory.create();
    final host = Host(
      id: 'continuity',
      name: '文件工作区',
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
    await files.goTo(directory.path);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('sftp-filter')), 'beta');
    await tester.pumpAndSettle();
    final remoteCheckboxes = find.descendant(
      of: find.byKey(const Key('sftp-remote-pane')),
      matching: find.byType(Checkbox),
    );
    await tester.tap(remoteCheckboxes);
    await tester.pumpAndSettle();
    await shot(tester, root, 'before-leaving');
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    final recording = evidence == null
        ? null
        : await UiRecording.start(root, '$evidence/continuity-workflow.mp4');
    var recorded = false;
    addTearDown(() async {
      if (!recorded) await recording?.stop();
    });
    await tester.pump(const Duration(milliseconds: 750));
    await tester.tap(find.text('全部主机').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    await shot(tester, root, 'after-returning');
    await tester.pump(const Duration(milliseconds: 750));
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('sftp-filter')))
          .controller!
          .text,
      'beta',
    );
    expect(tester.widget<Checkbox>(remoteCheckboxes).value, isTrue);
    await chord(tester, LogicalKeyboardKey.keyF, shift: false);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('sftp-filter')))
          .focusNode!
          .hasFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.keyL, shift: false);
    expect(find.byType(AlertDialog), findsOneWidget);
    final beforeRefresh = files.entries.length;
    await File('${directory.path}/new.txt').writeAsString('new file');
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.pumpAndSettle();
    expect(
      files.entries.length,
      beforeRefresh,
      reason: 'Dialog owns keyboard focus',
    );
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'child',
    );
    await tester.tap(find.text('确定'));
    await until(
      tester,
      () => !files.loading && utf8.decode(files.path).endsWith('/child'),
    );
    await tester.pumpAndSettle();
    Future<void> alt(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      await until(tester, () => !files.loading);
    }

    await alt(LogicalKeyboardKey.arrowLeft);
    expect(utf8.decode(files.path), directory.path);
    await alt(LogicalKeyboardKey.arrowRight);
    expect(utf8.decode(files.path), '${directory.path}/child');
    await alt(LogicalKeyboardKey.arrowUp);
    expect(utf8.decode(files.path), directory.path);
    await File('${directory.path}/refresh.txt').writeAsString('refreshed');
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.pumpAndSettle();
    await until(tester, () => !files.loading);
    expect(files.entries.map((e) => e.filename), contains('refresh.txt'));
    await shot(tester, root, 'keyboard-navigation');
    await tester.tap(find.byTooltip('浏览选项'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '键盘快捷键'));
    await tester.pumpAndSettle();
    await shot(tester, root, 'keyboard-help');
    await tester.pump(const Duration(milliseconds: 750));
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await recording?.stop();
    recorded = true;
    tester.view.physicalSize = const Size(390, 300);
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.keyF, shift: false);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await shot(tester, root, 'short-filter');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    debugPrint(
      'SFTP_CONTINUITY_OK real-directory tab-return selected-file keyboard-path history refresh modal-guard short-window',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  }, skip: fixture == null);
}
