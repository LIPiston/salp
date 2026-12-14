import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/mcp_dialog.dart';

class FailingStartupRepository extends Repository {
  FailingStartupRepository(super.directory, super.key);

  @override
  Future<void> setMcpStartup(
    bool enabled,
    Map<String, dynamic> listen,
    int authority,
  ) async {
    throw StateError('模拟保存失败');
  }
}

Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  int rounds = 300,
}) async {
  for (var i = 0; i < rounds && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<McpServer> pumpDialog(
  WidgetTester tester,
  Repository repository, {
  bool embedded = false,
  McpServer? server,
}) async {
  server ??= McpServer(
    repository,
    approve: (_) async => false,
    openSession: (h, t, authorize) async => TerminalSession(t, host: h),
  );
  await tester.pumpWidget(
    _app(McpDialog(repository: repository, server: server, embedded: embedded)),
  );
  await tester.pumpAndSettle();
  return server;
}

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
    final server = await pumpDialog(tester, repo);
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
    await pumpDialog(tester, repo, embedded: true);
    expect(find.text('关闭'), findsNothing);
    expect(find.byTooltip('返回'), findsNothing);
    expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('system lock preference needs authorization in both directions', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-lock-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    repo.masterPassword = await tester.runAsync(
      () => MasterPassword.create('lock-password'),
    );
    final server = await pumpDialog(tester, repo);
    final toggle = find.byKey(const Key('mcp-keep-on-system-lock'));
    expect(find.text('系统锁屏时保持 MCP 可用'), findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse);

    for (final enabled in [true, false]) {
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('配置 MCP 前验证主密码'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.mcpKeepOnSystemLock, !enabled);

      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.widgetWithText(TextField, '当前主密码'),
        'lock-password',
      );
      await tester.tap(find.text('确定'));
      await pumpUntil(tester, () => repo.mcpKeepOnSystemLock == enabled);
      expect(tester.widget<Switch>(toggle).value, enabled);
      final restored = Repository(directory, repo.key);
      await tester.runAsync(restored.load);
      expect(restored.mcpKeepOnSystemLock, enabled);
      expect(restored.syncEntries(), isEmpty);
      expect(server.running, isFalse);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('declining nonloopback warning leaves MCP stopped', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync(
      'salp-mcp-nonloopback-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    final server = await pumpDialog(tester, repo);
    final address = find.widgetWithText(TextField, '监听 IP');
    expect(address, findsOneWidget);
    await tester.enterText(address, '0.0.0.0');
    await tester.enterText(
      find.widgetWithText(TextField, appStrings.mcpAllowedHostsLabel),
      '127.0.0.1',
    );
    await tester.ensureVisible(find.byKey(const Key('mcp-service-switch')));
    await tester.tap(find.byKey(const Key('mcp-service-switch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('允许非回环明文监听？'), findsOneWidget);
    expect(server.running, false);
    final confirmation = find.byType(AlertDialog).last;
    await tester.tap(
      find.descendant(of: confirmation, matching: find.byType(TextButton)),
    );
    await tester.pumpAndSettle();
    expect(find.text(appStrings.mcpNonLoopbackTitle), findsNothing);
    expect(server.running, false);
    expect(repo.mcpAutoStart, false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('switch saves the enabled intent and config before starting', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-switch-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    final server = await pumpDialog(tester, repo);
    await tester.enterText(
      find.widgetWithText(TextField, '端口（0 表示系统分配）'),
      '0',
    );
    final toggle = find.byKey(const Key('mcp-service-switch'));
    expect(tester.widget<Switch>(toggle).value, isFalse);

    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (
        var i = 0;
        i < 300 &&
            !(repo.mcpAutoStart &&
                server.running &&
                tester.widget<Switch>(toggle).onChanged != null);
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(repo.mcpAutoStart, isTrue);
    expect(repo.mcpListen['address'], '127.0.0.1');
    expect(repo.mcpListen.containsKey('confirmedNonLoopback'), isFalse);
    expect(server.running, isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(find.textContaining('运行中'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.widgetWithText(TextField, '监听 IP')).enabled,
      isFalse,
    );
    expect(find.textContaining('重启后端口可能变化'), findsOneWidget);

    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (
        var i = 0;
        i < 300 &&
            (repo.mcpAutoStart ||
                server.running ||
                tester.widget<Switch>(toggle).onChanged == null);
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(repo.mcpAutoStart, isFalse);
    expect(server.running, isFalse);
    expect(tester.widget<Switch>(toggle).value, isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('enabling MCP requires the configured sensitive authorization', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-auth-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    repo.masterPassword = await tester.runAsync(
      () => MasterPassword.create('mcp-auth-password'),
    );
    final server = await pumpDialog(tester, repo);
    final toggle = find.byKey(const Key('mcp-service-switch'));

    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('配置 MCP 前验证主密码'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(repo.mcpAutoStart, isFalse);
    expect(server.running, isFalse);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'disabling MCP requires sensitive authorization before stopping',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'salp-mcp-offauth-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repo = Repository(directory, Uint8List(32))
        ..mcpAutoStart = true
        ..mcpListen = <String, dynamic>{
          'address': '127.0.0.1',
          'port': 0,
          'allowedHosts': <String>[],
          'allowedOrigins': <String>[],
        };
      repo.masterPassword = await tester.runAsync(
        () => MasterPassword.create('mcp-disable-password'),
      );
      final server = McpServer(
        repo,
        approve: (_) async => false,
        openSession: (h, t, authorize) async => TerminalSession(t, host: h),
      );
      await tester.runAsync(() => server.start(port: 0));
      await pumpDialog(tester, repo, server: server);
      final toggle = find.byKey(const Key('mcp-service-switch'));
      expect(tester.widget<Switch>(toggle).value, isTrue);
      expect(server.running, isTrue);

      // Cancel leaves the persisted intent and the running service untouched.
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('配置 MCP 前验证主密码'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.mcpAutoStart, isTrue);
      expect(server.running, isTrue);
      expect(tester.widget<Switch>(toggle).value, isTrue);

      // A wrong password also leaves everything untouched.
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.widgetWithText(TextField, '当前主密码'),
        'wrong-password',
      );
      await tester.tap(find.text('确定'));
      await tester.runAsync(() async {
        for (
          var i = 0;
          i < 300 && tester.widget<Switch>(toggle).onChanged == null;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(repo.mcpAutoStart, isTrue);
      expect(server.running, isTrue);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      expect(find.text('主密码不正确或授权已失效，请重试'), findsOneWidget);

      // The correct password commits the off intent and stops the service.
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.widgetWithText(TextField, '当前主密码'),
        'mcp-disable-password',
      );
      await tester.tap(find.text('确定'));
      await tester.runAsync(() async {
        for (
          var i = 0;
          i < 500 &&
              (repo.mcpAutoStart ||
                  server.running ||
                  tester.widget<Switch>(toggle).onChanged == null);
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(repo.mcpAutoStart, isFalse);
      expect(server.running, isFalse);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('retrying MCP requires sensitive authorization', (tester) async {
    final directory = Directory.systemTemp.createTempSync(
      'salp-mcp-retryauth-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32))
      ..mcpAutoStart = true
      ..mcpListen = <String, dynamic>{
        'address': '127.0.0.1',
        'port': 0,
        'allowedHosts': <String>[],
        'allowedOrigins': <String>[],
      };
    repo.masterPassword = await tester.runAsync(
      () => MasterPassword.create('mcp-retry-password'),
    );
    final server = await pumpDialog(tester, repo);
    final toggle = find.byKey(const Key('mcp-service-switch'));
    final retry = find.byKey(const Key('mcp-service-retry'));

    await tester.tap(retry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('配置 MCP 前验证主密码'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(server.running, isFalse);
    expect(repo.mcpAutoStart, isTrue);

    await tester.tap(retry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, '当前主密码'),
      'mcp-retry-password',
    );
    await tester.tap(find.text('确定'));
    await tester.runAsync(() async {
      for (
        var i = 0;
        i < 500 &&
            (!server.running ||
                tester.widget<Switch>(toggle).onChanged == null);
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(server.running, isTrue);
    expect(repo.mcpAutoStart, isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    await tester.runAsync(() => server.close());
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('non-loopback retry still confirms every attempt', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-retrynet-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32))
      ..mcpAutoStart = true
      ..mcpListen = <String, dynamic>{
        'address': '0.0.0.0',
        'port': 0,
        'allowedHosts': <String>['127.0.0.1'],
        'allowedOrigins': <String>[],
      };
    final server = await pumpDialog(tester, repo);
    final retry = find.byKey(const Key('mcp-service-retry'));

    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(retry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('允许非回环明文监听？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(server.running, isFalse);
      expect(repo.mcpAutoStart, isTrue);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('enabled but stopped switch clears intent without starting', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-intent-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32))
      ..mcpAutoStart = true
      ..mcpListen = <String, dynamic>{
        'address': '127.0.0.1',
        'port': 0,
        'allowedHosts': <String>[],
        'allowedOrigins': <String>[],
      };
    final server = await pumpDialog(tester, repo);
    final toggle = find.byKey(const Key('mcp-service-switch'));
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(find.textContaining('未运行'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (var i = 0; i < 300 && repo.mcpAutoStart; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(repo.mcpAutoStart, isFalse);
    expect(server.running, isFalse);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('save failure does not start MCP and stays honestly off', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-fail-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = FailingStartupRepository(directory, Uint8List(32));
    final server = await pumpDialog(tester, repo);
    final toggle = find.byKey(const Key('mcp-service-switch'));

    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (
        var i = 0;
        i < 300 &&
            find.byKey(const Key('mcp-service-message')).evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(server.running, isFalse);
    expect(repo.mcpAutoStart, isFalse);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.textContaining('未启动 MCP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'disable save failure does not pretend the service was disarmed',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'salp-mcp-offfail-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repo = FailingStartupRepository(directory, Uint8List(32))
        ..mcpAutoStart = true
        ..mcpListen = <String, dynamic>{
          'address': '127.0.0.1',
          'port': 0,
          'allowedHosts': <String>[],
          'allowedOrigins': <String>[],
        };
      final server = McpServer(
        repo,
        approve: (_) async => false,
        openSession: (h, t, authorize) async => TerminalSession(t, host: h),
      );
      await tester.runAsync(() => server.start(port: 0));
      await pumpDialog(tester, repo, server: server);
      final toggle = find.byKey(const Key('mcp-service-switch'));
      expect(server.running, isTrue);
      expect(tester.widget<Switch>(toggle).value, isTrue);

      await tester.runAsync(() async {
        await tester.tap(toggle);
        for (
          var i = 0;
          i < 300 && tester.widget<Switch>(toggle).onChanged == null;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();

      expect(server.running, isTrue);
      expect(repo.mcpAutoStart, isTrue);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      expect(find.textContaining('关闭自启失败'), findsOneWidget);
      await tester.runAsync(() => server.close());
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('start failure keeps the intent and offers a retry', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-bindfail-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final blocker = await tester.runAsync(
      () => ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(() => blocker!.close());
    final repo = Repository(directory, Uint8List(32));
    final server = await pumpDialog(tester, repo);
    await tester.enterText(
      find.widgetWithText(TextField, '监听 IP'),
      '127.0.0.1',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '端口（0 表示系统分配）'),
      '${blocker!.port}',
    );
    final toggle = find.byKey(const Key('mcp-service-switch'));

    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (
        var i = 0;
        i < 1000 &&
            !(repo.mcpAutoStart &&
                !server.running &&
                find
                    .byKey(const Key('mcp-service-message'))
                    .evaluate()
                    .isNotEmpty);
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(repo.mcpAutoStart, isTrue);
    expect(server.running, isFalse);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(find.textContaining('启动失败'), findsOneWidget);
    expect(find.byKey(const Key('mcp-service-retry')), findsOneWidget);

    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(toggle);
      for (var i = 0; i < 300 && repo.mcpAutoStart; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(repo.mcpAutoStart, isFalse);
    expect(server.running, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('agent details stay hidden until on-page management unlock', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-agents-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32))
      ..mcpAgents.add(McpAgent.create('private-agent', []).toJson());
    await pumpDialog(tester, repo, embedded: true);
    expect(find.text('private-agent'), findsNothing);
    expect(find.textContaining('Bearer'), findsNothing);
    final unlock = find.byKey(const Key('mcp-unlock-clients'));
    expect(unlock, findsOneWidget);
    await tester.ensureVisible(unlock);
    await tester.pumpAndSettle();
    await tester.tap(unlock);
    await tester.pumpAndSettle();
    expect(find.text('private-agent'), findsOneWidget);
    expect(find.byKey(const Key('mcp-unlock-clients')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
