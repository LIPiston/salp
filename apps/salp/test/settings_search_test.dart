import 'workspace_navigation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/ui/dialogs.dart';
import 'package:salp/ui/workbench.dart';

import 'settings_workspace_test.dart' show setup;

void main() {
  testWidgets('settings search locates MCP inside settings', (tester) async {
    await setup(tester);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-search')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('settings-search')), 'MCP');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-result-mcp')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
    expect(find.text('启用 MCP 服务'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sidebar MCP opens the MCP settings section directly', (
    tester,
  ) async {
    await setup(tester);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('导航菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCP 代理'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-panel')), findsOneWidget);
    expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
    expect(find.text('管理 MCP 服务与客户端'), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('MCP section can be retargeted while settings is open', (
    tester,
  ) async {
    final repo = await setup(tester);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-general')));
    await tester.pumpAndSettle();
    expect(find.text('第三方许可证'), findsOneWidget);
    final dynamic state = tester.state(find.byType(Workbench));
    state.mcpSettings();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
    expect(find.byKey(const Key('settings-panel')), findsOneWidget);
    expect(repo.mcpAutoStart, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('host editing occupies a page and preserves draft across tabs', (
    tester,
  ) async {
    await setup(tester);
    await tester.tap(find.text('新建主机').first);
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byTooltip('返回主机'), findsOneWidget);
    await navigate(tester, '密钥');
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsNothing);
    await tester.tap(find.byKey(const Key('page-tab-hosts')));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
