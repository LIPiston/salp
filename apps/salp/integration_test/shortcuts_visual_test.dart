import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/quick_switch.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_visual_test.dart' show chord, shot;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('settings shortcuts in the real Linux application', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('salp-shortcuts-');
    addTearDown(() => directory.delete(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    repo.appearance.value = const AppearanceSettings(
      preset: AppearancePreset.termiusBlueGray,
      language: 'zh',
    );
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
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-shortcuts')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('shortcut-terminal-copy')));
    await tester.pumpAndSettle();
    await shot(tester, root, 'shortcuts-desktop');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('shortcuts-search')));
    await shot(tester, root, 'shortcuts-390');
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    final dynamic workbench = tester.state(find.byType(Workbench));
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();
    workbench.local();
    await tester.pumpAndSettle();
    final terminal = workbench.tabs.last.terminal;
    final sent = <String>[];
    terminal.terminal.onOutput = sent.add;
    tester
        .widget<TerminalView>(find.byType(TerminalView).last)
        .focusNode!
        .requestFocus();
    await tester.pump();
    await chord(tester, LogicalKeyboardKey.keyK, shift: false);
    expect(find.byType(QuickSwitchDialog), findsNothing);
    expect(sent, contains('\x0b'));
    stdout.writeln(
      'SHORTCUTS_OK real-Linux searchable-table desktop-390 terminal-input-priority',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
