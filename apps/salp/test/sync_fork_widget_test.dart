import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sync.dart';
import 'package:salp/ui/sync_dialog.dart';
import 'package:salp/ui/sync_restore_dialog.dart';

import 'support/localized_app.dart';
import 'webdav_fixture.dart';

void main() {
  setUp(() {
    HttpOverrides.global = null;
  });
  testWidgets(
    'fork preview names both sides and requires every branch before publishing',
    (tester) async {
      late Directory directory;
      late HttpServer server;
      late Uri uri;
      late WebDavClient client;
      late HttpClient raw;
      late Repository repo;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('salp-sync-fork-ui-');
        server = await startWebDavFixture();
        uri = Uri.parse('http://127.0.0.1:${server.port}/vault');
        client = WebDavClient(uri, 'u', 'p');
        raw = HttpClient();
        final vault = await SyncVault.create({
          'snippet:shared': 'remote one',
        }, 'master-password');
        await client.put(vault.bytes, etag: null);
        final second = await vault.seal({
          'snippet:shared': 'remote two',
        }, 'master-password');
        final request = await raw.putUrl(uri);
        request.add(second.bytes);
        await (await request.close()).drain<void>();
        repo = Repository(directory, Uint8List(32));
        repo.masterPassword = await MasterPassword.create('master-password');
        repo.webDav = {'url': uri.toString(), 'username': 'u', 'password': 'p'};
        repo.snippets['shared'] = 'local value';
      });
      try {
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(body: SyncDialog(repository: repo)),
          ),
        );
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(3), 'master-password');
        await tester.runAsync(() async {
          await tester.tap(find.text('保存连接并预览'));
          for (
            var i = 0;
            i < 100 && find.text('确认并处理下一分支').evaluate().isEmpty;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();
        expect(find.textContaining('远端分支 1/2'), findsWidgets);
        expect(find.text('本地与已确认分支'), findsOneWidget);
        expect(find.text('同步已确认的版本'), findsNothing);
        expect(repo.snippets['shared'], 'local value');
        await tester.ensureVisible(find.byType(DropdownButton<SyncChoice>));
        await tester.tap(find.byType(DropdownButton<SyncChoice>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('保留当前合并结果').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('确认并处理下一分支'));
        await tester.pumpAndSettle();
        expect(find.textContaining('远端分支 2/2'), findsWidgets);
        expect(find.text('同步已确认的版本'), findsOneWidget);
        expect(repo.snippets['shared'], 'local value');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        client.close();
        raw.close(force: true);
        await tester.runAsync(() async {
          await server.close(force: true);
          await directory.delete(recursive: true);
        });
      }
    },
  );
  testWidgets('every retained remote branch can be selected and restored', (
    tester,
  ) async {
    late Directory directory;
    late Repository repo;
    late String pin;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp(
        'salp-sync-restore-fork-',
      );
      repo = Repository(directory, Uint8List(32));
      repo.masterPassword = await MasterPassword.create('master-password');
      repo.snippets['current'] = 'current secret';
      pin = (await SyncVault.create({}, 'master-password')).keyPin;
      repo.syncKeyPin = pin;
      repo.syncBackup = {
        'local': {'snippet:local': 'local secret'},
        'remote': {'snippet:first': 'first secret'},
        'remote:0': {'snippet:first': 'first secret'},
        'remote:1': {'snippet:second': 'second secret'},
      };
    });
    try {
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(body: SyncRestoreDialog(repository: repo)),
        ),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('同步前的远端分支 2').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('片段：second'), findsOneWidget);
      expect(find.textContaining('second secret'), findsNothing);
      await tester.enterText(find.byType(TextField), 'master-password');
      await tester.runAsync(() async {
        await tester.tap(find.text('替换本地记录'));
        for (var i = 0; i < 100 && !repo.snippets.containsKey('second'); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });
      expect(repo.snippets, {'second': 'second secret'});
      expect(repo.syncKeyPin, pin);
      expect(repo.syncBackup['undo'], {'snippet:current': 'current secret'});
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    } finally {
      await tester.runAsync(() => directory.delete(recursive: true));
    }
  });
  testWidgets(
    'full history migrates to a fresh address without deleting the original',
    (tester) async {
      late Directory directory;
      late Repository repo;
      late HttpServer server;
      late Uri uri;
      late WebDavClient oldClient;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('salp-sync-quota-');
        server = await startWebDavFixture(quota: true);
        uri = Uri.parse('http://127.0.0.1:${server.port}/vault');
        // Create the journal so the quota listing is visible on first prepare.
        final raw = HttpClient();
        await (await (await raw.openUrl(
          'MKCOL',
          uri.replace(path: '/vault.salp-revisions/'),
        )).close()).drain<void>();
        raw.close(force: true);
        oldClient = WebDavClient(uri, 'u', 'p');
        repo = Repository(directory, Uint8List(32));
        repo.masterPassword = await MasterPassword.create('master-password');
        repo.webDav = {'url': uri.toString(), 'username': 'u', 'password': 'p'};
        repo.snippets['kept'] = 'local data to migrate';
      });
      Future<void> waitFor(Finder finder) async {
        await tester.runAsync(() async {
          for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();
      }

      try {
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(body: SyncDialog(repository: repo)),
          ),
        );
        await tester.enterText(find.byType(TextField).at(3), 'master-password');
        await tester.runAsync(() => tester.tap(find.text('保存连接并预览')));
        await waitFor(find.text('迁移到新同步地址'));
        expect(find.text('迁移到新同步地址'), findsOneWidget);
        await tester.tap(find.text('迁移到新同步地址'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.textContaining('旧地址的全部历史继续保留'));
        await tester.pumpAndSettle();
        expect(find.textContaining('旧地址的全部历史继续保留'), findsOneWidget);
        await tester.enterText(find.byType(TextField).at(3), 'master-password');
        await tester.runAsync(() => tester.tap(find.text('保存连接并预览')));
        await waitFor(find.text('同步已确认的版本'));
        await tester.runAsync(() => tester.tap(find.text('同步已确认的版本')));
        await waitFor(find.text('同步完成；双方同步前版本已保存在本地加密备份中'));
        expect(repo.webDav['url'], contains('.next-'));
        expect(repo.snippets, {'kept': 'local data to migrate'});
        await tester.runAsync(() async {
          await expectLater(
            oldClient.fetch(),
            throwsA(isA<SyncQuotaExceeded>()),
          );
          final next = WebDavClient(Uri.parse(repo.webDav['url']!), 'u', 'p');
          try {
            final vault = await SyncVault.open(
              (await next.fetch())!.bytes,
              'master-password',
            );
            expect(vault.entries, {'snippet:kept': 'local data to migrate'});
            expect(repo.syncKeyPin, matches(RegExp(r'^[0-9a-f]{64}$')));
            expect(repo.syncKeyPin, vault.keyPin);
          } finally {
            next.close();
          }
        });
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        oldClient.close();
        await tester.runAsync(() async {
          await server.close(force: true);
          await directory.delete(recursive: true);
        });
      }
    },
  );
}
