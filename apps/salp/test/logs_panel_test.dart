import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/logs_dialog.dart';

Widget panel(Repository repository, {bool audit = false}) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: LogsPanel(repository: repository, audit: audit),
  ),
);

void main() {
  testWidgets('embedded logs require logView authorization before listing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-logs-panel-'),
    ))!;
    addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
    final repo = Repository(dir, Uint8List(32));
    repo.masterPassword = await tester.runAsync(
      () => MasterPassword.create('correct-password'),
    );

    await tester.pumpWidget(panel(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('查看日志前验证主密码'), findsOneWidget);
    expect(find.text('没有本地日志'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.text('需要再验证'), findsOneWidget);
    expect(find.text('验证并查看'), findsOneWidget);
    expect(find.text('没有本地日志'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('unprotected embedded logs show the shared empty list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-logs-panel-open-'),
    ))!;
    addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
    final repo = Repository(dir, Uint8List(32));

    await tester.pumpWidget(panel(repo));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('本地加密日志'), findsOneWidget);
    expect(find.text('没有本地日志'), findsOneWidget);
    expect(find.text('日志设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
