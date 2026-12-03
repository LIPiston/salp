import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/desktop_tray.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'support/localized_app.dart';

Future<void> writeVault(
  Directory directory,
  Uint8List key,
  Map<String, dynamic> data,
) async {
  final bytes = VaultCipher().seal(
    Uint8List.fromList(utf8.encode(jsonEncode(data))),
    key,
  );
  await File('${directory.path}/vault.salp').writeAsBytes(bytes, flush: true);
}

Future<void> openGeneralSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.tap(find.byKey(const Key('settings-open-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings-section-general')));
  await tester.pumpAndSettle();
}

void main() {
  test('close to tray defaults off and old vaults restore it as off', () async {
    final directory = await Directory.systemTemp.createTemp('salp-tray-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      expect(repository.closeToTray, isFalse);

      await writeVault(directory, key, {
        'hosts': <Object>[],
        'credentials': <String, Object>{},
        'knownHosts': <String, String>{},
      });
      await repository.load();
      expect(
        repository.closeToTray,
        isFalse,
        reason: 'a vault without the field must keep the old close behavior',
      );
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'close to tray persists locally and never enters sync entries',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-tray-');
      final key = Uint8List(32);
      try {
        final repository = Repository(directory, key)..snippets['keep'] = 'ok';
        final syncBefore = jsonEncode(repository.syncEntries());
        await repository.update((draft) => draft.closeToTray = true);

        expect(repository.closeToTray, isTrue);
        expect(jsonEncode(repository.syncEntries()), syncBefore);

        final reopened = Repository(directory, key);
        await reopened.load();
        expect(reopened.closeToTray, isTrue);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('close requests only hide when the setting and tray are ready', () {
    expect(
      decideWindowClose(enabled: false, trayReady: true, quitting: false),
      WindowCloseAction.allowClose,
    );
    expect(
      decideWindowClose(enabled: true, trayReady: false, quitting: false),
      WindowCloseAction.allowClose,
    );
    expect(
      decideWindowClose(enabled: true, trayReady: true, quitting: false),
      WindowCloseAction.hide,
    );
    expect(
      decideWindowClose(enabled: true, trayReady: true, quitting: true),
      WindowCloseAction.allowClose,
    );
    expect(closeToTraySupported(isAndroid: true), isFalse);
    expect(closeToTraySupported(isAndroid: false), isTrue);
  });

  testWidgets('desktop settings toggle persists close to tray', (tester) async {
    final directory = Directory.systemTemp.createTempSync(
      'salp-tray-settings-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();
    await openGeneralSettings(tester);

    final toggle = find.byKey(const Key('settings-close-to-tray'));
    expect(toggle, findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse);

    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (var i = 0; i < 200 && !repository.closeToTray; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(repository.closeToTray, isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed close to tray save rolls the toggle back', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-tray-failure-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    Directory('${directory.path}/vault.salp').createSync();
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();
    await openGeneralSettings(tester);

    final toggle = find.byKey(const Key('settings-close-to-tray'));
    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (
        var i = 0;
        i < 200 && find.textContaining('未保存').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(repository.closeToTray, isFalse);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.textContaining('未保存'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('workbench shutdown runs once and every caller awaits it', () async {
    final shutdown = WorkbenchShutdown();
    final release = Completer<void>();
    var calls = 0;
    shutdown.attach(() async {
      calls++;
      await release.future;
    });

    final first = shutdown.shutdown();
    final second = shutdown.shutdown();
    expect(identical(first, second), isTrue);
    expect(calls, 1);

    var completed = false;
    final waiter = first.then((_) => completed = true);
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    release.complete();
    await waiter;
    expect(completed, isTrue);

    await shutdown.shutdown();
    expect(calls, 1);
  });

  test('MCP close shares one completion future for every caller', () async {
    final directory = await Directory.systemTemp.createTemp('salp-mcp-close-');
    final repository = Repository(directory, Uint8List(32));
    final server = McpServer(
      repository,
      approve: (_) async => false,
      openSession: (_, _, _) async => throw UnsupportedError('unused'),
    );
    try {
      await server.start(port: 0);
      final first = server.close();
      final second = server.close();
      expect(identical(first, second), isTrue);
      expect(server.running, isFalse);
      await first;
      await server.closed;
      expect(server.running, isFalse);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  testWidgets(
    'tray quit awaits MCP close before a frame unmounts the workbench',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync('salp-tray-quit-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final repository = Repository(directory, Uint8List(32));
      final desktop = DesktopTrayRuntime(repository);
      addTearDown(desktop.dispose);

      await tester.pumpWidget(
        SalpRepositoryApp(repository: repository, desktop: desktop),
      );
      await tester.pumpAndSettle();
      expect(desktop.onQuit, isNotNull);

      final state = tester.state<State<Workbench>>(find.byType(Workbench));
      final mcp = (state as dynamic).mcpServer as McpServer;
      await tester.runAsync(() => mcp.start(port: 0));
      var closes = 0;
      mcp.addListener(() {
        if (!mcp.running) closes++;
      });

      final quitting = desktop.quitApp;
      // The hidden-window path still produces no frame: shutdown must not wait
      // for dispose or a rebuild. Real resource I/O starts inside runAsync.
      await tester.runAsync(quitting);

      expect(mcp.running, isFalse);
      expect(closes, 1, reason: 'MCP must close exactly once');
      expect(find.byType(Workbench), findsOneWidget);

      await tester.pump();
      expect(find.byType(Workbench), findsNothing);
      expect(closes, 1, reason: 'dispose must not close MCP a second time');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'workbench dispose still closes MCP without a tray shutdown handle',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'salp-workbench-dispose-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repository = Repository(directory, Uint8List(32));
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repository)),
      );

      final state = tester.state<State<Workbench>>(find.byType(Workbench));
      final mcp = (state as dynamic).mcpServer as McpServer;
      await tester.runAsync(() => mcp.start(port: 0));
      expect(mcp.running, isTrue);
      var closed = false;
      mcp.addListener(() {
        if (!mcp.running) closed = true;
      });

      await tester.pumpWidget(const SizedBox());
      expect(mcp.running, isFalse);
      // Dispose starts close inside the fake test zone. `mcp.closed` therefore
      // completes through that zone's microtasks, so awaiting it inside
      // runAsync would wait on a fake-zone future from the real zone and
      // deadlock. Instead yield to real I/O and pump the fake zone until the
      // close notification confirms the audit/session handles are released.
      for (var i = 0; i < 200 && !closed; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
      expect(closed, isTrue);
      // Already complete: this also verifies the shared close future itself.
      await mcp.closed;
    },
  );
}
