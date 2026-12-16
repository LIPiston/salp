import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'settings_workspace_test.dart' show setup;

void main() {
  testWidgets(
    'settings discovers shortcuts and searches action, keys and scope',
    (tester) async {
      await setup(tester);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('settings-search')), '快捷键');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-result-shortcuts')));
      await tester.pumpAndSettle();
      final search = find.byKey(const Key('shortcuts-search'));
      await tester.enterText(search, 'ctrl+shift+c');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-terminal-copy')), findsOneWidget);
      expect(find.byKey(const Key('shortcut-terminal-paste')), findsNothing);
      await tester.enterText(search, 'cmd+c');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-terminal-copy')), findsOneWidget);
      await tester.enterText(search, 'cmd+shift+c');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-terminal-copy')), findsOneWidget);
      expect(find.byKey(const Key('shortcut-terminal-paste')), findsNothing);
      await tester.enterText(search, '文件 刷新');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-files-refresh')), findsOneWidget);
      expect(find.byKey(const Key('shortcut-files-filter')), findsNothing);
      await tester.enterText(search, '不存在的操作');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcuts-empty')), findsOneWidget);
      await tester.tap(find.byKey(const Key('shortcuts-clear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-terminal-copy')), findsOneWidget);
      expect(find.byKey(const Key('shortcut-files-refresh')), findsOneWidget);
      await tester.enterText(search, 'cmd+shift+c');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-terminal-copy')), findsOneWidget);
      expect(find.byKey(const Key('shortcut-terminal-paste')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'platform and scope filters retain their search across categories and resize',
    (tester) async {
      final repo = await setup(tester);
      final appearance = repo.appearance.value;
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-shortcuts')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shortcuts-platform')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('macOS / iOS').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('shortcuts-search')),
        'cmd+shift+c',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-terminal-copy')), findsOneWidget);
      await tester.tap(find.byKey(const Key('shortcuts-scope')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('文件页').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcuts-empty')), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-section-terminal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-shortcuts')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('shortcuts-search')))
            .controller!
            .text,
        'cmd+shift+c',
      );
      await tester.enterText(find.byKey(const Key('shortcuts-search')), 'F5');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-files-refresh')), findsOneWidget);
      expect(find.byKey(const Key('shortcut-terminal-copy')), findsNothing);
      expect(repo.appearance.value, same(appearance));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
