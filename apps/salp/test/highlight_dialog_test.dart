import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/highlight_dialog.dart';

import 'support/localized_app.dart';

void main() {
  testWidgets(
    'host highlight inheritance can be disabled without disabling the toggle',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: HighlightDialog(repository: repo, hostId: 'fixture'),
          ),
        ),
      );
      final toggle = find.widgetWithText(SwitchListTile, '继承全局规则');
      expect(tester.widget<SwitchListTile>(toggle).value, true);
      final pattern = find.widgetWithText(TextField, '匹配内容或正则');
      expect(tester.widget<TextField>(pattern).enabled, false);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(pattern).enabled, true);
      await tester.enterText(pattern, 'CUSTOM');
      await tester.ensureVisible(find.text('添加并预览'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加并预览'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'CUSTOM'), findsOneWidget);
      expect(tester.widget<TextField>(pattern).controller!.text, isEmpty);
      expect(
        repo.hostHighlight,
        isEmpty,
        reason: 'preview edits remain uncommitted',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'built-in catalog toggles generic and structured categories',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final directory = Directory.systemTemp.createTempSync(
        'salp-highlight-builtin-dialog-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(body: HighlightDialog(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('highlight-builtin-section')), findsOneWidget);
      final structuredRow = find.byKey(
        const Key('highlight-builtin-row-builtin-command'),
      );
      expect(structuredRow, findsOneWidget);
      expect(
        find.descendant(of: structuredRow, matching: find.byType(Switch)),
        findsOneWidget,
      );
      final structuredToggle = find.byKey(
        const Key('highlight-builtin-builtin-command'),
      );
      await tester.ensureVisible(structuredToggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(structuredToggle).value, isTrue);
      await tester.tap(structuredToggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(structuredToggle).value, isFalse);

      final toggle = find.byKey(
        const Key('highlight-builtin-builtin-error'),
      );
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isFalse);

      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, '保存规则'));
        for (var i = 0; i < 200 && repo.builtinHighlight.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(repo.builtinHighlight['builtin-command'], isFalse);
      expect(repo.builtinHighlight['builtin-error'], isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
