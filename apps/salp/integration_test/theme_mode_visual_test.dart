import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_visual_test.dart' show until, shot, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('theme modes preserve a real Linux terminal and reload', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('salp-theme-ui-');
    addTearDown(() => directory.delete(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    repo.appearance.value = const AppearanceSettings(
      preset: AppearancePreset.termiusBlueGray,
      language: 'zh',
    );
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
    ]);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    final dynamic workbench = tester.state(find.byType(Workbench));
    workbench.local();
    await tester.pumpAndSettle();
    final session = workbench.tabs.first.terminal;
    await until(tester, () => session.connected as bool);
    final terminal = tester.widget<TerminalView>(find.byType(TerminalView));
    final marker = File('${directory.path}/theme-terminal.txt');
    await session.send("printf 'THEME_BEFORE_OK' > '${marker.path}'\n");
    await until(tester, marker.existsSync);
    expect(await marker.readAsString(), 'THEME_BEFORE_OK');
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-appearance')));
    await tester.pumpAndSettle();
    await shot(tester, root, 'theme-dark-desktop');
    UiRecording? recording;
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    if (evidence != null) {
      recording = await UiRecording.start(root, '$evidence/theme-switch.mp4');
      addTearDown(() async => recording?.stop());
    }
    Brightness brightness() =>
        Theme.of(tester.element(find.byType(Workbench))).brightness;
    Future<void> showThemeControls() async {
      tester.widget<SingleChildScrollView>(
        find.byKey(const Key('settings-content')),
      ).controller!.jumpTo(0);
      await tester.pumpAndSettle();
    }
    Future<void> select(AppearanceThemeMode mode) async {
      final choice = find.byKey(Key('theme-mode-${mode.name}'));
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await until(tester, () => repo.appearance.value.themeMode == mode);
      await tester.pumpAndSettle();
      await showThemeControls();
      expect(tester.state(find.byType(Workbench)), same(workbench));
      expect(workbench.tabs.first.terminal, same(session));
      expect(session.connected, isTrue);
    }

    expect(brightness(), Brightness.dark);
    await select(AppearanceThemeMode.light);
    expect(brightness(), Brightness.light);
    await shot(tester, root, 'theme-light-desktop');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    await select(AppearanceThemeMode.system);
    expect(brightness(), Brightness.dark);
    await shot(tester, root, 'theme-system-dark');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    await shot(tester, root, 'theme-system-light');
    await recording?.stop();
    recording = null;

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await showThemeControls();
    await shot(tester, root, 'theme-light-zh-390');
    await repo.update(
      (draft) => draft.appearance.value = draft.appearance.value.copyWith(
        language: 'en',
      ),
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'theme-light-en-390');
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();
    final retained = tester.widget<TerminalView>(find.byType(TerminalView));
    expect(retained.terminal, same(terminal.terminal));
    expect(retained.theme.background, terminal.theme.background);
    expect(retained.theme.red, terminal.theme.red);
    await session.send("printf 'THEME_AFTER_OK' >> '${marker.path}'\n");
    await until(
      tester,
      () => marker.readAsStringSync() == 'THEME_BEFORE_OKTHEME_AFTER_OK',
    );
    await shot(tester, root, 'theme-light-terminal');
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    await shot(tester, root, 'theme-light-hosts');
    final reopened = Repository(directory, repo.key);
    await reopened.load();
    expect(reopened.appearance.value.themeMode, AppearanceThemeMode.system);
    expect(reopened.syncEntries(), repo.syncEntries());
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(SalpRepositoryApp(repository: reopened));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(tester.takeException(), isNull);
    debugPrint(
      'THEME_MODE_OK real-Linux light-dark-system live-brightness encrypted-reload local-only zh-en-390 session-preserved ANSI-unchanged PTY-command-before-after',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
