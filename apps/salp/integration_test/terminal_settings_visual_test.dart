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

import 'daily_ssh_visual_test.dart' show until, chord, shot, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('terminal settings and history completion work in Linux', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-terminal-settings-ui-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    final result = File('${directory.path}/completion.txt');
    final command = "printf '%s' 'TERMIUS_AUTOCOMPLETE_OK' > '${result.path}'";
    const prefix = "printf '%s' 'TERMIUS_AUTOCOMPLETE_";
    repo.appearance.value = AppearanceSettings(
      preset: AppearancePreset.termiusBlueGray,
      language: 'zh',
      importShellHistory: true,
      autocompleteMode: TerminalAutocomplete.shellHistory,
      shellHistory: [command],
    );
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
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-terminal')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('terminal-autoreconnect')));
    expect(find.byKey(const Key('terminal-import-history')), findsOneWidget);
    expect(
      find.byKey(const Key('terminal-autocomplete-shellHistory')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('terminal-autoreconnect')));
    await tester.pumpAndSettle();
    expect(repo.appearance.value.autoReconnect, isTrue);
    await tester.ensureVisible(
      find.byKey(const Key('terminal-autocomplete-shellHistory')),
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'terminal-settings-desktop');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('terminal-autoreconnect')));
    await tester.pumpAndSettle();
    await shot(tester, root, 'terminal-settings-390');
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();

    final dynamic workbench = tester.state(find.byType(Workbench));
    workbench.local();
    await tester.pumpAndSettle();
    final session = workbench.tabs.first.terminal;
    await until(tester, () => session.connected as bool);
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    view.focusNode!.requestFocus();
    await session.send(prefix);
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    UiRecording? recording;
    if (evidence != null) {
      recording = await UiRecording.start(
        root,
        '$evidence/terminal-history.mp4',
      );
      addTearDown(() async => recording?.stop());
    }
    await chord(tester, LogicalKeyboardKey.space, shift: false);
    expect(
      find.byKey(const Key('terminal-history-suggestion-search')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('terminal-history-suggestion-search')),
      prefix,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(command));
    await tester.pumpAndSettle();
    await shot(tester, root, 'terminal-history-suggestions');
    await tester.tap(
      find.byKey(const Key('terminal-history-suggestion-insert')),
    );
    await tester.pumpAndSettle();
    expect(await result.exists(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until(tester, result.existsSync);
    expect(await result.readAsString(), 'TERMIUS_AUTOCOMPLETE_OK');
    debugPrint(
      'TERMINAL_SETTINGS_OK real-Linux settings-history-autocomplete no-auto-execution explicit-Enter-file-verified',
    );
    await recording?.stop();
    await tester.pumpWidget(const SizedBox());
  });
}
