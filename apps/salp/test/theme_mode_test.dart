import 'workspace_navigation.dart' show openWorkbenchSettings;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

void main() {
  test('theme modes round-trip and legacy or invalid values stay dark', () {
    for (final mode in ['light', 'dark', 'system']) {
      final settings = AppearanceSettings.fromJson({'themeMode': mode});
      expect(settings.toJson()['themeMode'], mode);
      expect(settings.copyWith(uiFontSize: 16).toJson()['themeMode'], mode);
    }
    for (final value in [null, 'unknown', 42]) {
      expect(
        AppearanceSettings.fromJson({'themeMode': value}).toJson()['themeMode'],
        'dark',
      );
    }
    expect(const AppearanceSettings().toJson()['themeMode'], 'dark');
  });

  for (final size in [const Size(1280, 800), const Size(390, 844)]) {
    testWidgets('theme switches, follows system and reloads at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final directory = Directory.systemTemp.createTempSync('salp-theme-mode-');
      addTearDown(() => directory.deleteSync(recursive: true));
      late Repository repo;
      await tester.runAsync(() async {
        repo = Repository(directory, Uint8List(32));
      });
      await tester.pumpWidget(SalpRepositoryApp(repository: repo));
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(Workbench));
      Brightness brightness() =>
          Theme.of(tester.element(find.byType(Workbench))).brightness;
      expect(brightness(), Brightness.dark, reason: 'legacy stays dark');
      await openWorkbenchSettings(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-appearance')));
      await tester.pumpAndSettle();
      Future<void> select(String mode) async {
        final choice = find.byKey(Key('theme-mode-$mode'));
        expect(choice, findsOneWidget);
        await tester.ensureVisible(choice);
        await tester.runAsync(() async {
          await tester.tap(choice);
          for (var i = 0; i < 100; i++) {
            if (repo.appearance.value.toJson()['themeMode'] == mode) break;
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();
        expect(repo.appearance.value.toJson()['themeMode'], mode);
        expect(tester.state(find.byType(Workbench)), same(state));
        expect(tester.takeException(), isNull);
      }

      await select('light');
      expect(brightness(), Brightness.light);
      if (size.width > 600) {
        final label = find.descendant(
          of: find.byKey(const Key('settings-section-general')),
          matching: find.byType(Text),
        );
        final element = tester.element(label);
        final text = tester.widget<Text>(label);
        final color =
            text.style?.color ?? DefaultTextStyle.of(element).style.color;
        expect(
          color,
          Theme.of(element).colorScheme.onSurface,
          reason:
              'unselected settings labels use the current surface text color',
        );
      }
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light, reason: 'explicit light wins');
      await select('dark');
      expect(brightness(), Brightness.dark);
      await select('system');
      expect(brightness(), Brightness.dark);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light, reason: 'system updates live');

      late Repository reopened;
      await tester.runAsync(() async {
        reopened = Repository(directory, repo.key);
        await reopened.load();
      });
      expect(reopened.appearance.value.toJson()['themeMode'], 'system');
      expect(reopened.syncEntries(), repo.syncEntries());
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(SalpRepositoryApp(repository: reopened));
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light, reason: 'reopened system mode');
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.dark);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
