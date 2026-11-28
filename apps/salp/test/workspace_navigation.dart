import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> navigate(WidgetTester tester, String label) async {
  if (find.byType(NavigationRail).evaluate().isNotEmpty) {
    final icons = switch (label) {
      '主页' => [Icons.home_outlined, Icons.home],
      '主机' => [Icons.dns_outlined, Icons.dns],
      '密钥' => [Icons.vpn_key_outlined, Icons.vpn_key],
      '脚本' => [Icons.code],
      _ => throw ArgumentError.value(label, 'label'),
    };
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byWidgetPredicate(
          (widget) => widget is Icon && icons.contains(widget.icon),
        ),
      ),
    );
  } else {
    if (find.byType(Drawer).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('导航菜单'));
      await tester.pumpAndSettle();
    }
    final target = find.widgetWithText(ListTile, label);
    await tester.ensureVisible(target);
    await tester.tap(target);
  }
  await tester.pumpAndSettle();
}
