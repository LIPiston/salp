// Real Linux UI with isolated repositories, local PTYs and a loopback SSH fixture.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

Future<void> shot(WidgetTester tester, GlobalKey root, String name) async {
  await tester.pump();
  final path = Platform.environment['SALP_UI_EVIDENCE'];
  if (path == null) return;
  final boundary =
      root.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await Directory(path).create(recursive: true);
    await File('$path/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}

Future<void> until(WidgetTester tester, bool Function() ready) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!ready() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(ready(), isTrue);
}

Future<void> chord(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = true,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

// Capture the actual Flutter render target. The integration runner overrides
// logical viewports; Xvfb desktop recording would show its placeholder window.
class UiRecording {
  UiRecording(this.root, this.encoder);
  final GlobalKey root;
  final Process encoder;
  Timer? timer;
  Future<void>? frame;

  static Future<UiRecording> start(GlobalKey root, String path) async {
    final encoder = await Process.start('ffmpeg', [
      '-y',
      '-loglevel',
      'error',
      '-f',
      'image2pipe',
      '-framerate',
      '4',
      '-i',
      'pipe:0',
      '-an',
      '-c:v',
      'libx264',
      '-preset',
      'ultrafast',
      '-crf',
      '24',
      '-pix_fmt',
      'yuv420p',
      path,
    ]);
    unawaited(encoder.stdout.drain<void>());
    unawaited(encoder.stderr.drain<void>());
    final recording = UiRecording(root, encoder);
    recording.timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (recording.frame != null) return;
      recording.frame = recording.capture().whenComplete(
        () => recording.frame = null,
      );
    });
    return recording;
  }

  Future<void> capture() async {
    final boundary =
        root.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || boundary.debugNeedsPaint) return;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes != null) encoder.stdin.add(bytes.buffer.asUint8List());
  }

  Future<void> stop() async {
    timer?.cancel();
    await frame;
    await encoder.stdin.close();
    expect(await encoder.exitCode.timeout(const Duration(seconds: 20)), 0);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('daily SSH workflow in a native Linux window', (tester) async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-daily-visual-',
    );
    addTearDown(() => directory.delete(recursive: true));
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(directory, Uint8List(32));
    repo.hosts.addAll([
      Host(
        id: 'api',
        name: 'API 生产环境',
        address: 'api.example.test',
        username: 'deploy',
        group: '生产',
      ),
      Host(
        id: 'build',
        name: '持续集成',
        address: 'build.example.test',
        username: 'runner',
        group: '开发',
      ),
      Host(
        id: 'docs',
        name: '团队文档',
        address: 'docs.example.test',
        username: 'operator',
        group: '开发',
      ),
      Host(
        id: 'jump',
        name: '访问跳板',
        address: 'jump.example.test',
        username: 'operator',
        group: '生产',
      ),
    ]);
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'overview');
    final dynamic state = tester.state(find.byType(Workbench));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('home-tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-local-terminal')));
      await tester.pumpAndSettle();
      state.tabs.last.terminal.terminal.write(
        '\r\nSESSION ${i + 1} · 窗口验收\r\n',
      );
    }
    await tester.tap(find.byKey(const Key('session-tab-1')));
    await tester.pumpAndSettle();
    final selected = tester
        .widget<TerminalView>(find.byType(TerminalView))
        .terminal;
    await shot(tester, root, 'selected-session');
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('session-tab-0')),
        matching: find.byTooltip('关闭会话'),
      ),
    );
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (state.tabs.length != 2 && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.tabs.length, 2);
    await tester.pumpAndSettle();
    await shot(tester, root, 'closed-earlier-tab');
    final retained = identical(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      selected,
    );
    expect(retained, isTrue);
    await state.tabs[state.active].terminal.send(
      "printf '%s%s%s\\n' '服务' '运行中' ' · service ready' '服务' '运行中' ' · worker ready'\n",
    );
    await until(
      tester,
      () => RegExp('服务运行中').allMatches(selected.buffer.getText()).length == 2,
    );
    await chord(tester, LogicalKeyboardKey.keyF);
    await tester.enterText(
      find.byKey(const Key('terminal-search-input')),
      '服务运行中',
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'terminal-search-wide');
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await chord(tester, LogicalKeyboardKey.keyK);
    expect(find.byKey(const Key('quick-switch-search')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('quick-switch-search')), '生产');
    await tester.pumpAndSettle();
    await shot(tester, root, 'quick-switch-wide');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('host-group-开发')));
    await tester.pumpAndSettle();
    await shot(tester, root, 'overview-filtered');
    await tester.tap(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.keyF);
    await tester.enterText(
      find.byKey(const Key('terminal-search-input')),
      '服务运行中',
    );
    await tester.pumpAndSettle();
    for (final size in [const Size(800, 600), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await shot(tester, root, 'terminal-search-${size.width.toInt()}');
      await chord(tester, LogicalKeyboardKey.keyK);
      await shot(tester, root, 'quick-switch-${size.width.toInt()}');
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      if (size.width == 800) {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('主机'),
          ),
        );
        await tester.tap(find.byTooltip('切换分屏'));
        await tester.pumpAndSettle();
        await shot(tester, root, 'terminal-search-split-sidebar');
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('切换分屏'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('主机'),
          ),
        );
      }
    }
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await repo.update((draft) {
      draft.appearance.value = draft.appearance.value.copyWith(uiFontSize: 18);
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await shot(tester, root, 'terminal-search-large-text');
    await chord(tester, LogicalKeyboardKey.keyK);
    expect(tester.takeException(), isNull);
    await shot(tester, root, 'quick-switch-large-text');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    for (final tab in state.tabs.toList()) {
      await tab.close();
    }
    await tester.pumpWidget(const SizedBox());
    expect(
      retained,
      isTrue,
      reason: 'Closing an earlier tab must preserve the selected session.',
    );
  });

  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets('real SSH reconnect keeps one tab and rejects old input', (
    tester,
  ) async {
    final config =
        jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
    final directory = await Directory.systemTemp.createTemp(
      'salp-reconnect-ui-',
    );
    addTearDown(() => directory.delete(recursive: true));
    tester.view.physicalSize = const Size(1280, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(directory, Uint8List(32));
    final host = Host(
      id: 'loopback',
      name: '隔离 SSH 验收',
      address: '127.0.0.1',
      port: config['port'] as int,
      username: config['username'] as String,
      group: '本机测试',
    );
    repo.hosts.add(host);
    repo.credentials[host.id] = Credential(
      privateKey: await File('$fixture/client_key').readAsString(),
    );
    repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-card-loopback')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-detail-connect')));
    final dynamic state = tester.state(find.byType(Workbench));
    await until(tester, () => state.tabs.first.terminal.connected as bool);
    final videoRoot = Platform.environment['SALP_UI_EVIDENCE'];
    if (videoRoot != null) {
      final recording = await UiRecording.start(
        root,
        '$videoRoot/ssh-reconnect.mp4',
      );
      addTearDown(recording.stop);
    }
    for (var round = 0; round < 3; round++) {
      final session = state.tabs.first.terminal;
      await session.send("printf 'SALP_%s\\n' 'ROUND_$round'\n");
      await until(
        tester,
        () =>
            session.terminal.buffer.getText().contains('SALP_ROUND_$round')
                as bool,
      );
      final inputGeneration = session.input.generation;
      await session.send('exit\n');
      await until(tester, () => !session.connected);
      await tester.pumpAndSettle();
      expect(find.text('重新连接'), findsOneWidget);
      await shot(tester, root, 'ssh-disconnected');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('重新连接'));
      await until(
        tester,
        () =>
            state.tabs.first.terminal != session &&
            state.tabs.first.terminal.connected as bool,
      );
      expect(state.tabs.length, 1);
      expect(session.closed, isTrue);
      expect(
        state.tabs.first.terminal.terminal.buffer.getText(),
        contains('SALP_ROUND_$round'),
      );
      await expectLater(
        session.input.send(Uint8List.fromList([120]), inputGeneration),
        throwsStateError,
      );
      debugPrint(
        'SSH_UI_RECONNECT ${round + 1}/3: one tab, new transport, retained transcript, old input rejected',
      );
      await tester.pump(const Duration(milliseconds: 500));
    }
    final session = state.tabs.first.terminal;
    final outputs = <String>[];
    final onOutput = session.terminal.onOutput;
    session.terminal.onOutput = (String value) {
      outputs.add(value);
      onOutput?.call(value);
    };
    await chord(tester, LogicalKeyboardKey.keyF);
    await tester.enterText(
      find.byKey(const Key('terminal-search-input')),
      'SALP_ROUND',
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    await shot(tester, root, 'ssh-reconnected-search');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      outputs,
      isEmpty,
      reason: 'Search and navigation must never send bytes to SSH',
    );
    session.terminal.onOutput = onOutput;
    await session.send("printf 'SALP_%s\\n' 'FOCUS_RESTORED'\n");
    await until(
      tester,
      () =>
          session.terminal.buffer.getText().contains('SALP_FOCUS_RESTORED')
              as bool,
    );
    await session.close();
    await tester.pumpWidget(const SizedBox());
  }, skip: fixture == null);
}
