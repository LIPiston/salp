import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'sftp_browser_widget_test.dart' show mount;
import 'sftp_continuity_test.dart' show openFiles;
import 'daily_ssh_ux_test.dart' show chord;

void main() {
  testWidgets(
    'closing keyboard help keeps file shortcuts available after resizing',
    (tester) async {
      await openFiles(tester);
      await chord(tester, LogicalKeyboardKey.keyF, shift: false);
      await tester.tap(find.byTooltip('浏览选项'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, '键盘快捷键'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 300);
      await tester.pumpAndSettle();
      await chord(tester, LogicalKeyboardKey.keyF, shift: false);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Ctrl+F focuses and selects the current filter; Escape clears it',
    (tester) async {
      await mount(tester);
      await tester.enterText(find.byKey(const Key('sftp-filter')), 'alpha');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await chord(tester, LogicalKeyboardKey.keyF, shift: false);
      final input = tester.widget<TextField>(
        find.byKey(const Key('sftp-filter')),
      );
      expect(input.focusNode?.hasFocus, isTrue);
      expect(
        input.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 5),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(input.controller!.text, isEmpty);
      expect(find.text('beta.txt'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Ctrl+A in filter edits text and does not select files', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(find.byKey(const Key('sftp-filter')), '.txt');
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.keyA, shift: false);
    final input = tester.widget<TextField>(
      find.byKey(const Key('sftp-filter')),
    );
    expect(
      input.controller!.selection,
      const TextSelection(baseOffset: 0, extentOffset: 4),
    );
    expect(
      tester.widgetList<Checkbox>(find.byType(Checkbox)).any((c) => c.value!),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a filter dialog opened before lock cannot restore the old query',
    (tester) async {
      final files = await mount(tester);
      tester.view.physicalSize = const Size(390, 300);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await chord(tester, LogicalKeyboardKey.keyF, shift: false);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'beta',
      );
      files.setLocked(true);
      files.setLocked(false);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('alpha.txt'), findsOneWidget);
      expect(files.browser.query, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'short window filter shortcut opens one dialog and cannot run behind it',
    (tester) async {
      await mount(tester);
      tester.view.physicalSize = const Size(390, 300);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await chord(tester, LogicalKeyboardKey.keyF, shift: false);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'beta',
      );
      await chord(tester, LogicalKeyboardKey.keyF, shift: false);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('beta.txt'), findsOneWidget);
      expect(find.text('alpha.txt'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
