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
  testWidgets('split focus follows real terminal input through resize', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('salp-pane-ui-');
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
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const Key('new-connection-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new-connection-local')));
      await tester.pumpAndSettle();
    }
    final dynamic state = tester.state(find.byType(Workbench));
    await until(
      tester,
      () => state.tabs.every((dynamic t) => t.connected as bool) as bool,
    );
    await state.tabs[1].terminal.send("printf 'LEFT%s\\n' '_SESSION'\n");
    await state.tabs[0].terminal.send("printf 'RIGHT%s\\n' '_SESSION'\n");
    final otherWorkspaceTitle = state.tabs[0].title as String;
    await tester.tap(find.byTooltip('切换分屏'));
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text(otherWorkspaceTitle),
      ),
    );
    await tester.pumpAndSettle();
    final pair = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .toList();
    UiRecording? recording;
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    if (evidence != null) {
      recording = await UiRecording.start(root, '$evidence/split-focus.mp4');
      addTearDown(() async => recording?.stop());
      await recording.capture();
      await tester.pump(const Duration(milliseconds: 900));
    }
    await tester.tap(find.byType(TerminalView).last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await Clipboard.setData(
      const ClipboardData(text: "printf 'RIGHT%s\\n' '_INPUT'\n"),
    );
    await chord(tester, LogicalKeyboardKey.keyV);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until(
      tester,
      () => pair.last.terminal.buffer.getText().contains('RIGHT_INPUT'),
    );
    await shot(tester, root, 'focused-right');
    await tester.pump(const Duration(milliseconds: 900));
    await recording?.capture();
    await recording?.stop();
    recording = null;
    final indicator = tester.widget<Container>(
      find.byKey(const Key('session-tab-indicator-0')),
    );
    final errors = <String>[];
    if ((indicator.decoration! as BoxDecoration).color !=
        Theme.of(tester.element(find.byType(Workbench))).colorScheme.primary) {
      errors.add('The right pane receives input but its tab is not selected');
    }
    tester.view.physicalSize = const Size(600, 700);
    await tester.pumpAndSettle();
    await shot(tester, root, 'focused-narrow');
    final narrow = tester.widget<TerminalView>(find.byType(TerminalView));
    if (!identical(narrow.terminal, pair.last.terminal)) {
      errors.add('Resizing hides the terminal that was receiving input');
    }
    debugPrint('SPLIT_OBSERVED ${errors.isEmpty ? 'OK' : errors.join('; ')}');
    expect(errors, isEmpty);
    expect(narrow.focusNode!.hasFocus, isTrue);
    expect(
      pair.first.terminal.buffer.getText(),
      isNot(contains('RIGHT_INPUT')),
    );
    expect(narrow.controller, same(pair.last.controller));
    await Clipboard.setData(
      const ClipboardData(text: "printf 'NARROW%s\\n' '_INPUT'\n"),
    );
    await chord(tester, LogicalKeyboardKey.keyV);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until(
      tester,
      () => narrow.terminal.buffer.getText().contains('NARROW_INPUT'),
    );
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    var current = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .toList();
    expect(current.map((v) => v.terminal), pair.map((v) => v.terminal));
    expect(current.last.focusNode!.hasFocus, isTrue);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭设置'));
    await tester.pumpAndSettle();
    await shot(tester, root, 'after-settings');
    current = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .toList();
    expect(current.map((v) => v.terminal), pair.map((v) => v.terminal));
    expect(current.last.focusNode!.hasFocus, isTrue);
    for (final preset in AppearancePreset.values) {
      repo.appearance.value = AppearanceSettings(preset: preset);
      await tester.pumpAndSettle();
      await shot(tester, root, 'split-${preset.id}');
    }
    repo.appearance.value = const AppearanceSettings();
    await tester.tap(find.byTooltip('会话工具').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('切换分屏方向'));
    await tester.pumpAndSettle();
    await shot(tester, root, 'focused-vertical');
    current = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .toList();
    expect(current.last.terminal, same(pair.last.terminal));
    expect(current.last.focusNode!.hasFocus, isTrue);
    await tester.tap(find.byTooltip('会话工具').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭当前窗格'));
    await tester.pumpAndSettle();
    await until(tester, () => state.tabs.length == 1);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      same(pair.last.terminal),
    );
    await shot(tester, root, 'remaining-session');
    tester.view.physicalSize = const Size(390, 300);
    repo.appearance.value = const AppearanceSettings(uiFontSize: 18);
    await tester.pumpAndSettle();
    await shot(tester, root, 'short-session');
    expect(tester.takeException(), isNull);
    debugPrint(
      'SPLIT_UI_OK real-PTY correct-pane stable-order resize-focus vertical-split close-neighbour three-themes short-window',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
