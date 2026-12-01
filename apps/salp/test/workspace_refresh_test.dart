import 'sftp_continuity_test.dart' show openFiles;
import 'workspace_navigation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/ui/host_library.dart';
import 'package:salp/ui/workbench.dart';
import 'package:salp/ui/home_page.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_ux_test.dart' show setup;

Finder get workspaceTabs => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('workspace-session-'),
);

Future<dynamic> pair(WidgetTester tester) async {
  await setup(tester);
  for (var i = 0; i < 2; i++) {
    await tester.tap(find.byTooltip('本地终端'));
    await tester.pumpAndSettle();
  }
  final dynamic state = tester.state(find.byType(Workbench));
  state.toggleSplit();
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('home orders open sessions by the last active workspace', (
    tester,
  ) async {
    await setup(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('本地终端'));
      await tester.pumpAndSettle();
    }
    final dynamic state = tester.state(find.byType(Workbench));
    state.selectTab(state.tabs.first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-tab')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomePage>(find.byType(HomePage)).entries.first.title,
      '本地终端 1',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('quick switch all hosts opens host management', (tester) async {
    await setup(tester);
    await tester.tap(find.byKey(const Key('home-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ctrl+Shift+K'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部主机'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('closing background hosts keeps the active terminal visible', (
    tester,
  ) async {
    await setup(tester);
    await navigate(tester, '主机');
    await tester.tap(find.byTooltip('本地终端'));
    await tester.pumpAndSettle();
    await openLocal(tester);
    final terminal = tester.widget<TerminalView>(find.byType(TerminalView));
    await tester.tap(find.byTooltip('关闭会话').first);
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsOneWidget);
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      same(terminal.terminal),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings stays a singleton and returns to its origin', (
    tester,
  ) async {
    await setup(tester);
    await navigate(tester, '密钥');
    expect(find.text('密钥管理'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-tab')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();
    expect(find.text('密钥管理'), findsOneWidget);
    expect(find.byKey(const Key('settings-tab')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('file sessions expose split controls in their toolbar', (
    tester,
  ) async {
    await openFiles(tester);
    expect(find.byTooltip('分屏与布局'), findsOneWidget);
    await tester.tap(find.byTooltip('分屏与布局'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择分屏会话'));
    await tester.pumpAndSettle();
    expect(find.text('从主机库新建会话'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('home remains a visible unclosable tab with no sessions', (
    tester,
  ) async {
    await setup(tester);
    final home = find.byKey(const Key('home-tab'));
    expect(home, findsOneWidget);
    expect(
      find.descendant(of: home, matching: find.byIcon(Icons.close)),
      findsNothing,
    );
    await tester.tap(home);
    await tester.pumpAndSettle();
    expect(find.text('最近连接'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('splitting keeps two terminals inside one workspace tab', (
    tester,
  ) async {
    await pair(tester);
    expect(find.byType(TerminalView), findsNWidgets(2));
    expect(workspaceTabs, findsOneWidget);
    final toolbar = find.ancestor(
      of: find.byTooltip('切换分屏').first,
      matching: find.byKey(const Key('session-toolbar')),
    );
    expect(toolbar, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('returning from home restores the grouped terminals', (
    tester,
  ) async {
    final dynamic state = await pair(tester);
    final before = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .map((view) => view.terminal)
        .toList();
    state.openLibrary(LibrarySection.hosts);
    await tester.pumpAndSettle();
    state.selectTab(state.tabs.last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<TerminalView>(find.byType(TerminalView))
          .map((view) => view.terminal),
      before,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('opening hosts uses the content area without a second sidebar', (
    tester,
  ) async {
    await setup(tester);
    await navigate(tester, '主机');
    expect(find.byKey(const Key('host-tree')), findsNothing);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('host-overview')),
        matching: find.text('导入配置'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('two split tabs retain separate members, focus and layout', (
    tester,
  ) async {
    final dynamic state = await pair(tester);
    final firstPair = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .map((view) => view.terminal)
        .toList();
    state.splitAxis = Axis.vertical;
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('本地终端'));
      await tester.pumpAndSettle();
    }
    state.toggleSplit();
    await tester.pumpAndSettle();
    expect(workspaceTabs, findsNWidgets(2));
    expect(state.splitAxis, Axis.horizontal);
    state.selectTab(state.tabs.first);
    await tester.pumpAndSettle();
    expect(state.splitAxis, Axis.vertical);
    expect(
      tester
          .widgetList<TerminalView>(find.byType(TerminalView))
          .map((view) => view.terminal),
      firstPair,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('split selection can start with only one open session', (
    tester,
  ) async {
    await setup(tester);
    await tester.tap(find.byTooltip('本地终端'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换分屏'));
    await tester.pumpAndSettle();
    expect(find.text('从主机库新建会话'), findsOneWidget);
    await tester.tap(find.text('从主机库新建会话'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(workspaceTabs, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
