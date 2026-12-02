import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/ui/dialogs.dart';

import 'settings_workspace_test.dart' show setup;

void main() {
  testWidgets('settings search locates MCP inside settings', (tester) async {
    await setup(tester);
    await tester.tap(find.byKey(const Key('settings-open-button')));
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
  testWidgets('host editing occupies a page and preserves draft across tabs', (
    tester,
  ) async {
    await setup(tester);
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-overview-create')));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byTooltip('返回主机'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsNothing);
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
