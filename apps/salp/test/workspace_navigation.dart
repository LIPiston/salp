import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _sections = {
  '主机': 'hosts',
  '密钥': 'keys',
  '端口转发': 'tunnels',
  '脚本': 'scripts',
  '已知主机': 'known-hosts',
  '日志': 'logs',
};

Future<void> openLocal(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('home-tab')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('home-local-terminal')));
  await tester.pumpAndSettle();
}

Future<void> _openLibrary(WidgetTester tester) async {
  final tab = find.byKey(const Key('library-tab'));
  expect(tab, findsOneWidget);
  await tester.tap(tab);
  await tester.pumpAndSettle();
}

Future<void> navigate(WidgetTester tester, String label) async {
  if (label == '主页') {
    await tester.tap(find.byKey(const Key('home-tab')));
    await tester.pumpAndSettle();
    return;
  }
  final section = _sections[label];
  if (section == null) throw ArgumentError.value(label, 'label');
  await _openLibrary(tester);
  if (find.byKey(Key('library-nav-$section')).evaluate().isEmpty) {
    await tester.tap(find.byKey(const Key('library-nav-button')));
    await tester.pumpAndSettle();
  }
  final target = find.byKey(Key('library-nav-$section'));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  if (find.byType(Drawer).evaluate().isNotEmpty) {
    await tester.pumpAndSettle();
  }
}
