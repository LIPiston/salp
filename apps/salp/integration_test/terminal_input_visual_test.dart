import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_visual_test.dart' show shot, until, chord, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('shell keys remain available in a native terminal', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('salp-input-ui-');
    addTearDown(() => directory.delete(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    tester.view.physicalSize = const Size(1280, 900);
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
    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-connection-local')));
    await tester.pumpAndSettle();
    final dynamic workbench = tester.state(find.byType(Workbench));
    final session = workbench.tabs.first.terminal;
    await until(tester, () => session.connected as bool);
    await session.send("printf '%s\\n' 'TERMINAL INPUT CHECK'\n");
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    await until(
      tester,
      () => view.terminal.buffer.getText().contains('TERMINAL INPUT CHECK'),
    );
    await tester.tap(find.byType(TerminalView));
    await chord(tester, LogicalKeyboardKey.keyA, shift: false);
    await shot(tester, root, 'shell-control-a');
    expect(view.controller!.selection, isNull);
    await session.send("printf 'TAIL%s\\n' '_OK'");
    await tester.pump(const Duration(milliseconds: 200));
    await chord(tester, LogicalKeyboardKey.keyA, shift: false);
    await session.send("printf 'HEAD%s\\n' '_OK'; \n");
    await until(
      tester,
      () =>
          view.terminal.buffer.getText().contains('HEAD_OK') &&
          view.terminal.buffer.getText().contains('TAIL_OK'),
    );
    await shot(tester, root, 'shell-line-edit');
    debugPrint('TERMINAL_CONTROL_UI_OK Ctrl+A remains shell input');
    UiRecording? recording;
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    if (evidence != null) {
      recording = await UiRecording.start(root, '$evidence/clipboard-flow.mp4');
      addTearDown(() async => recording?.stop());
      await recording.capture();
    }
    await chord(tester, LogicalKeyboardKey.keyA);
    await chord(tester, LogicalKeyboardKey.keyC);
    final copied = await Clipboard.getData(Clipboard.kTextPlain);
    expect(copied?.text, contains('HEAD_OK'));
    expect(find.text('已复制所选内容'), findsOneWidget);
    await shot(tester, root, 'copied-output');
    for (final preset in AppearancePreset.values) {
      repo.appearance.value = repo.appearance.value.copyWith(preset: preset);
      await tester.pumpAndSettle();
      await shot(tester, root, 'selection-${preset.id}');
    }
    repo.appearance.value = const AppearanceSettings();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byTooltip('会话工具'));
    await tester.pumpAndSettle();
    expect(find.text('粘贴（Ctrl+Shift+V）'), findsOneWidget);
    await shot(tester, root, 'desktop-session-tools');
    await tester.tap(find.text('复制所选（Ctrl+Shift+C）'));
    await tester.pumpAndSettle();
    expect(view.focusNode!.hasFocus, isTrue);
    await tester.tap(find.byType(TerminalView), buttons: 2);
    await tester.pumpAndSettle();
    await shot(tester, root, 'context-menu');
    await tester.tap(find.text('复制所选'));
    await tester.pumpAndSettle();
    expect(view.focusNode!.hasFocus, isTrue);
    await Clipboard.setData(
      const ClipboardData(text: "printf 'PASTE%s\\n' '_OK'\n"),
    );
    await tester.tap(find.byTooltip('粘贴（Ctrl+Shift+V）'));
    await tester.pumpAndSettle();
    // Bash bracketed paste inserts a draft; it does not execute its newline.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until(
      tester,
      () => view.terminal.buffer.getText().contains('PASTE_OK'),
    );
    expect(view.focusNode!.hasFocus, isTrue);
    await shot(tester, root, 'toolbar-paste');
    await recording?.capture();
    await recording?.stop();
    recording = null;
    debugPrint(
      'TERMINAL_CLIPBOARD_UI_OK real-clipboard scrollback-copy context-menu toolbar-paste focus-restored real-PTY-output',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('compact split tools paste into their own terminal', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-split-input-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    tester.view.physicalSize = const Size(900, 700);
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
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const Key('new-connection-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new-connection-local')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('切换分屏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SimpleDialogOption).first);
    await tester.pumpAndSettle();
    final views = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .toList();
    expect(views, hasLength(2));
    await tester.tap(find.byType(TerminalView).first);
    await tester.pump(const Duration(milliseconds: 350));
    await Clipboard.setData(
      const ClipboardData(text: "printf 'SECOND%s\\n' '_PANE'\n"),
    );
    await tester.tap(find.byTooltip('会话工具').last);
    await tester.pumpAndSettle();
    await shot(tester, root, 'compact-session-tools');
    await tester.tap(find.text('粘贴（Ctrl+Shift+V）'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until(
      tester,
      () => views.last.terminal.buffer.getText().contains('SECOND_PANE'),
    );
    expect(
      views.first.terminal.buffer.getText(),
      isNot(contains('SECOND_PANE')),
    );
    expect(views.last.focusNode!.hasFocus, isTrue);
    await shot(tester, root, 'split-paste-target');
    await tester.tap(find.byType(TerminalView).last, buttons: 2);
    await tester.pumpAndSettle();
    await shot(tester, root, 'split-context-menu');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(views.last.focusNode!.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(390, 300);
    repo.appearance.value = const AppearanceSettings(uiFontSize: 18);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TerminalView), buttons: 2);
    await tester.pumpAndSettle();
    expect(find.text('复制所选'), findsOneWidget);
    expect(find.text('Ctrl+Shift+V'), findsOneWidget);
    await shot(tester, root, 'short-context-menu');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    debugPrint(
      'TERMINAL_SPLIT_UI_OK compact-tools correct-pane real-PTY-output focus-after-menu-dismiss',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
