import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/settings_components.dart';

Future<void> openSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.localesTestValue = const [
    Locale('zh'),
    Locale('en'),
  ];
  addTearDown(() {
    tester.platformDispatcher.localesTestValue = const [
      Locale('zh'),
      Locale('en'),
    ];
  });
  final directory = Directory.systemTemp.createTempSync(
    'salp-settings-layout-',
  );
  addTearDown(() => directory.deleteSync(recursive: true));
  await tester.pumpWidget(
    SalpRepositoryApp(repository: Repository(directory, Uint8List(32))),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings-open-button')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('general is the first category and keeps About reachable', (
    tester,
  ) async {
    await openSettings(tester);
    final general = find.byKey(const Key('settings-section-general'));
    final appearance = find.byKey(const Key('settings-section-appearance'));
    expect(general, findsOneWidget);
    expect(find.text('常规'), findsOneWidget);
    expect(
      tester.getTopLeft(general).dy,
      lessThan(tester.getTopLeft(appearance).dy),
    );

    await tester.tap(general);
    await tester.pumpAndSettle();
    expect(find.text('关闭窗口'), findsOneWidget);
    expect(find.text('关于 salp'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('appearance stays a single column on a wide desktop', (
    tester,
  ) async {
    await openSettings(tester);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.tap(find.byKey(const Key('settings-section-appearance')));
    await tester.pumpAndSettle();

    final preset = find.byKey(const Key('appearance-preset-graphiteTeal'));
    // Compare the preset group with the background group, not the chip that
    // sits inside the group's padded card.
    final presetGroup = find.ancestor(
      of: preset,
      matching: find.byType(SettingsGroup),
    );
    final background = find.byKey(const Key('background-settings'));
    await tester.ensureVisible(background);
    await tester.pumpAndSettle();
    final presetTopLeft = tester.getTopLeft(presetGroup);
    final backgroundTopLeft = tester.getTopLeft(background);
    expect(backgroundTopLeft.dx, closeTo(presetTopLeft.dx, 1));
    expect(
      backgroundTopLeft.dy,
      greaterThan(presetTopLeft.dy + 100),
      reason: 'the background group follows the appearance groups vertically',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
