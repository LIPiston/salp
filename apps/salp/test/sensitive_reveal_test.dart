import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sync.dart';
import 'package:salp/ui/sync_dialog.dart';

import 'webdav_fixture.dart';
import 'support/localized_app.dart';

void main() {
  setUp(() => HttpOverrides.global = null);
  for (final stale in [false, true]) {
    testWidgets(
      stale
          ? 'an old sync preview cannot reveal secrets after lock and unlock'
          : 'sync conflict secrets require separate reveal authentication',
      (tester) async {
        late Directory directory;
        late HttpServer server;
        late WebDavClient client;
        late Repository repository;
        await tester.runAsync(() async {
          directory = await Directory.systemTemp.createTemp('salp-reveal-');
          server = await startWebDavFixture();
          final uri = Uri.parse('http://127.0.0.1:${server.port}/vault');
          client = WebDavClient(uri, 'u', 'p');
          final vault = await SyncVault.create({
            'snippet:shared': 'remote-private-sentinel',
          }, 'current-password');
          await client.put(vault.bytes, etag: null);
          repository = Repository(directory, Uint8List(32));
          repository.masterPassword = await MasterPassword.create(
            'current-password',
          );
          repository.webDav = {'url': '$uri', 'username': 'u', 'password': 'p'};
          repository.snippets['shared'] = 'local-private-sentinel';
        });
        Finder secret(String value) => find.byWidgetPredicate(
          (widget) =>
              widget is SelectableText &&
              (widget.data?.contains(value) ?? false),
        );
        try {
          await tester.pumpWidget(
            localizedTestApp(
              home: Scaffold(body: SyncDialog(repository: repository)),
            ),
          );
          await tester.enterText(
            find.byType(TextField).at(3),
            'current-password',
          );
          await tester.runAsync(() async {
            await tester.tap(find.text('保存连接并预览'));
            for (
              var i = 0;
              i < 200 && find.text('显示详细内容（含密码、私钥）').evaluate().isEmpty;
              i++
            ) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
              await tester.pump();
            }
          });
          await tester.pumpAndSettle();
          expect(secret('local-private-sentinel'), findsNothing);
          if (stale) repository.epoch += 2;
          await tester.ensureVisible(
            find.widgetWithText(SwitchListTile, '显示详细内容（含密码、私钥）'),
          );
          await tester.tap(
            find.widgetWithText(SwitchListTile, '显示详细内容（含密码、私钥）'),
          );
          await tester.pumpAndSettle();
          if (stale) {
            expect(find.text('显示敏感内容前验证主密码'), findsNothing);
            expect(secret('local-private-sentinel'), findsNothing);
          } else {
            expect(find.text('显示敏感内容前验证主密码'), findsOneWidget);
            await tester.enterText(find.byType(TextField), 'wrong-password');
            await tester.runAsync(() async {
              await tester.tap(find.text('确定'));
              for (
                var i = 0;
                i < 200 && find.text('主密码不正确或授权已失效，请重试').evaluate().isEmpty;
                i++
              ) {
                await Future<void>.delayed(const Duration(milliseconds: 20));
                await tester.pump();
              }
            });
            await tester.pumpAndSettle();
            expect(secret('local-private-sentinel'), findsNothing);
            await tester.ensureVisible(
              find.widgetWithText(SwitchListTile, '显示详细内容（含密码、私钥）'),
            );
            await tester.tap(
              find.widgetWithText(SwitchListTile, '显示详细内容（含密码、私钥）'),
            );
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField), 'current-password');
            await tester.runAsync(() async {
              await tester.tap(find.text('确定'));
              for (
                var i = 0;
                i < 200 && secret('local-private-sentinel').evaluate().isEmpty;
                i++
              ) {
                await Future<void>.delayed(const Duration(milliseconds: 20));
                await tester.pump();
              }
            });
            await tester.pumpAndSettle();
            expect(secret('local-private-sentinel'), findsOneWidget);
            expect(secret('remote-private-sentinel'), findsOneWidget);
            await tester.ensureVisible(
              find.widgetWithText(SwitchListTile, '显示详细内容（含密码、私钥）'),
            );
            await tester.tap(
              find.widgetWithText(SwitchListTile, '显示详细内容（含密码、私钥）'),
            );
            await tester.pumpAndSettle();
            expect(secret('local-private-sentinel'), findsNothing);
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        } finally {
          client.close();
          await tester.runAsync(() async {
            await server.close(force: true);
            await directory.delete(recursive: true);
          });
        }
      },
    );
  }
}
