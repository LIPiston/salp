import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/mcp_dialog.dart';

Widget _app(Widget body) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: body),
);

void main() {
  setUp(() => LocaleController.synchronize(AppLanguage.zh.id));
  tearDown(() => LocaleController.synchronize(AppLanguage.zh.id));

  testWidgets('legacy MCP dialog keeps its close action', (tester) async {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (h, t, authorize) async => TerminalSession(t, host: h),
    );
    var closed = 0;
    await tester.pumpWidget(
      _app(
        McpDialog(
          repository: repo,
          server: server,
          onClose: () => closed++,
        ),
      ),
    );
    await tester.tap(find.text(appStrings.mcpClose));
    expect(closed, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('embedded MCP leaves back and close to its host shell', (
    tester,
  ) async {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (h, t, authorize) async => TerminalSession(t, host: h),
    );
    var closed = 0;
    await tester.pumpWidget(
      _app(
        McpDialog(
          repository: repo,
          server: server,
          embedded: true,
          onClose: () => closed++,
        ),
      ),
    );
    expect(find.text(appStrings.mcpClose), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(closed, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('declining nonloopback warning leaves MCP stopped', (
    tester,
  ) async {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final server = McpServer(
      repo,
      approve: (_) async => false,
      openSession: (h, t, authorize) async => TerminalSession(t, host: h),
    );
    await tester.pumpWidget(
      _app(McpDialog(repository: repo, server: server)),
    );
    final address = find.widgetWithText(
      TextField,
      appStrings.mcpListenIpLabel,
    );
    expect(address, findsOneWidget);
    await tester.enterText(address, '0.0.0.0');
    await tester.enterText(
      find.widgetWithText(TextField, appStrings.mcpAllowedHostsLabel),
      '127.0.0.1',
    );
    await tester.ensureVisible(find.text(appStrings.mcpStart));
    await tester.tap(find.text(appStrings.mcpStart));
    await tester.pumpAndSettle();
    expect(find.text(appStrings.mcpNonLoopbackTitle), findsOneWidget);
    expect(server.running, false);
    final confirmation = find.byType(AlertDialog).last;
    await tester.tap(
      find.descendant(of: confirmation, matching: find.byType(TextButton)),
    );
    await tester.pumpAndSettle();
    expect(find.text(appStrings.mcpNonLoopbackTitle), findsNothing);
    expect(server.running, false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
