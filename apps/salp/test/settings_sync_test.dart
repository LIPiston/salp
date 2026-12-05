import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/sync.dart';

import 'settings_workspace_test.dart' show setup, HeldSettingsRepository;
import 'webdav_fixture.dart';

Future<void> openSync(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('settings-open-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings-section-sync')));
  await tester.pumpAndSettle();
}

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  await tester.runAsync(() async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
  expect(finder, findsWidgets);
}

void main() {
  setUp(() => HttpOverrides.global = null);

  testWidgets(
    'embedded sync retains drafts and close discards without saving',
    (tester) async {
      final repo = await setup(tester);
      await openSync(tester);
      expect(find.byType(Dialog), findsNothing);
      await tester.enterText(
        find.byKey(const Key('sync-url')),
        'https://invalid.example.test/never-contact',
      );
      await tester.tap(find.byKey(const Key('settings-section-appearance')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-sync')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('sync-url')))
            .controller!
            .text,
        contains('never-contact'),
      );
      await tester.tap(find.byKey(const Key('settings-tab-close')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sync-url')), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-tab-close')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('放弃修改'));
      await tester.pumpAndSettle();
      expect(repo.webDav, isEmpty);
      expect(find.byKey(const Key('settings-tab')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'embedded preview survives navigation and commits chosen conflict',
    (tester) async {
      final repo = await setup(tester);
      late HttpServer server;
      late WebDavClient client;
      await tester.runAsync(() async {
        server = await startWebDavFixture();
        final uri = Uri.parse('http://127.0.0.1:${server.port}/vault');
        client = WebDavClient(uri, 'u', 'p');
        final vault = await SyncVault.create({
          'snippet:shared': 'remote',
        }, 'master-password');
        await client.put(vault.bytes, etag: null);
        repo.masterPassword = await MasterPassword.create('master-password');
        repo.webDav = {'url': uri.toString(), 'username': 'u', 'password': 'p'};
        repo.snippets['shared'] = 'local';
      });
      try {
        await openSync(tester);
        await tester.enterText(
          find.byKey(const Key('sync-master')),
          'master-password',
        );
        await tester.ensureVisible(find.text('保存连接并预览'));
        await tester.runAsync(() => tester.tap(find.text('保存连接并预览')));
        await waitFor(tester, find.text('同步已确认的版本'));
        expect(find.textContaining('1 项冲突'), findsOneWidget);
        await tester.tap(find.byKey(const Key('settings-section-appearance')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings-section-sync')));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 项冲突'), findsOneWidget);
        await tester.ensureVisible(find.byType(DropdownButton<SyncChoice>));
        await tester.tap(find.byType(DropdownButton<SyncChoice>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('保留远端').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('同步已确认的版本'));
        await tester.runAsync(() => tester.tap(find.text('同步已确认的版本')));
        await waitFor(tester, find.textContaining('同步完成；'));
        expect(repo.snippets['shared'], 'remote');
        expect(repo.syncBackup['local'], {'snippet:shared': 'local'});
        await tester.runAsync(() async {
          final remote = await SyncVault.open(
            (await client.fetch())!.bytes,
            'master-password',
          );
          expect(remote.entries['snippet:shared'], 'remote');
        });
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        client.close();
        await tester.runAsync(() => server.close(force: true));
      }
    },
  );

  testWidgets('lock invalidates a pending sync configuration write', (
    tester,
  ) async {
    final repo = await setup(
      tester,
      create: (dir) => HeldSettingsRepository(dir, Uint8List(32)),
    ) as HeldSettingsRepository;
    await tester.runAsync(() async {
      repo.masterPassword = await MasterPassword.create('master-password');
    });
    await openSync(tester);
    await tester.enterText(
      find.byKey(const Key('sync-url')),
      'https://invalid.example.test/never-contact',
    );
    await tester.enterText(
      find.byKey(const Key('sync-master')),
      'master-password',
    );
    await tester.ensureVisible(find.text('保存连接并预览'));
    await tester.runAsync(() async {
      await tester.tap(find.text('保存连接并预览'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'dev.salp/session-lock',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('lock')),
      (_) {},
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      repo.release.complete();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(repo.webDav, isEmpty);
    expect(find.byKey(const Key('settings-tab')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
