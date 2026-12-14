import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';
import 'package:salp/ui/workbench.dart';

import 'support/localized_app.dart';

class CancellingRepository extends Repository {
  CancellingRepository(super.directory, super.key);

  int checks = 0;
  int cancelAfter = 3;

  @override
  void checkMcpAuthority(int captured) {
    super.checkMcpAuthority(captured);
    checks++;
    if (checks >= cancelAfter) throw StateError('授权上下文已失效');
  }
}

Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  int rounds = 300,
  Duration step = Duration.zero,
}) async {
  for (var i = 0; i < rounds && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(step);
  }
  await tester.pumpAndSettle();
}

Repository mcpRepository(Directory directory, {bool enabled = true}) =>
    Repository(directory, Uint8List(32))
      ..mcpAutoStart = enabled
      ..mcpListen = <String, dynamic>{
        'address': '127.0.0.1',
        'port': 0,
        'allowedHosts': <String>[],
        'allowedOrigins': <String>[],
      };

void main() {
  Future<void> screen(WidgetTester tester, String event) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'dev.salp/session-lock',
      const StandardMethodCodec().encodeMethodCall(MethodCall(event)),
      (_) {},
    );
    await tester.pump();
  }

  for (final keep in [false, true]) {
    testWidgets('screen lock during MCP startup with keep=$keep', (
      tester,
    ) async {
      final directory = Directory.systemTemp.createTempSync('salp-mcp-screen-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final repo = mcpRepository(directory)..highlightEnabled = false;
      if (keep) {
        await tester.runAsync(
          () => repo.setMcpKeepOnSystemLock(true, repo.epoch, authorize: () {}),
        );
      }
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      final dynamic state = tester.state(find.byType(Workbench));
      final server = state.mcpServer as McpServer;
      final host = Host(id: 'test', name: 'private', address: 'localhost');
      state.openSessionForTesting(terminal: host, files: host);
      final dynamic terminal = state.tabs.last.terminal;
      final dynamic files = state.tabs.first.files;
      await screen(tester, 'lock');
      await pumpUntil(
        tester,
        () => server.running || state.pendingMcpAutoStart == true,
      );
      expect(repo.locked, isTrue);
      expect(repo.mcpLocked, !keep);
      expect(server.running, keep);
      expect(state.pendingMcpAutoStart, !keep);
      expect(terminal.input.locked, isTrue);
      expect(files.locked, isTrue);
      expect(find.text('等待系统解锁'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      await screen(tester, 'unlock');
      await pumpUntil(tester, () => server.running);
      expect(server.running, isTrue);
      expect(repo.locked, isFalse);
      expect(terminal.input.locked, isFalse);
      expect(files.locked, isFalse);
      await tester.runAsync(server.close);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('OS unlock cannot skip a master password or manual lock', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-password-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = mcpRepository(directory)..startupAuthentication = true;
    await tester.runAsync(
      () => repo.setMcpKeepOnSystemLock(true, repo.epoch, authorize: () {}),
    );
    repo.masterPassword = await tester.runAsync(
      () => MasterPassword.create('password'),
    );
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    final dynamic state = tester.state(find.byType(Workbench));
    final server = state.mcpServer as McpServer;
    await screen(tester, 'lock');
    expect(state.pendingMcpAutoStart, isTrue);
    expect(repo.mcpLocked, isTrue);
    await screen(tester, 'unlock');
    expect(repo.mcpLocked, isTrue);
    state.resumeUnlocked();
    await pumpUntil(tester, () => server.running);
    await screen(tester, 'lock');
    expect(repo.mcpLocked, isFalse);
    await screen(tester, 'unlock');
    expect(repo.mcpLocked, isTrue);
    state.resumeUnlocked();
    state.lock();
    await screen(tester, 'lock');
    expect(repo.mcpLocked, isTrue);
    await screen(tester, 'unlock');
    expect(repo.mcpLocked, isTrue);
    expect(server.running, isTrue);
    await tester.runAsync(server.close);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('MCP auto-start starts a saved loopback config when unlocked', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-auto-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = mcpRepository(directory);
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    final dynamic state = tester.state(find.byType(Workbench));
    final server = state.mcpServer as McpServer;

    await pumpUntil(tester, () => server.running);

    expect(server.running, isTrue);
    expect(repo.mcpAutoStart, isTrue);
    expect(state.pendingMcpAutoStart, isFalse);
    expect(state.mcpAutoStartMessage, isNull);
    await tester.runAsync(() => server.close());
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'locked launch defers MCP auto-start to the first unlock and never retries',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync('salp-mcp-lock-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final repo = mcpRepository(directory);
      repo.masterPassword = await tester.runAsync(
        () => MasterPassword.create('mcp-password'),
      );
      repo.startupAuthentication = true;
      await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
      final dynamic state = tester.state(find.byType(Workbench));
      final server = state.mcpServer as McpServer;

      expect(repo.locked, isTrue);
      expect(state.pendingMcpAutoStart, isTrue);
      expect(server.running, isFalse);

      state.resumeUnlocked();
      await pumpUntil(tester, () => server.running);
      expect(server.running, isTrue);
      expect(state.pendingMcpAutoStart, isFalse);

      await tester.runAsync(() => server.close());
      await tester.pump();
      state.lock();
      await tester.pumpAndSettle();
      expect(repo.locked, isTrue);
      state.resumeUnlocked();
      await pumpUntil(
        tester,
        () => state.mcpAutoStartMessage != null,
        rounds: 20,
      );
      expect(server.running, isFalse);
      expect(state.pendingMcpAutoStart, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('saved non-loopback config is skipped and shown in the page', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-net-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = mcpRepository(directory)
      ..mcpListen = <String, dynamic>{
        'address': '0.0.0.0',
        'port': 0,
        'allowedHosts': <String>['127.0.0.1'],
        'allowedOrigins': <String>[],
      };
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    final dynamic state = tester.state(find.byType(Workbench));
    final server = state.mcpServer as McpServer;

    await pumpUntil(tester, () => state.mcpAutoStartMessage != null);
    expect(server.running, isFalse);
    expect(state.mcpAutoStartMessage, contains('已跳过自动启动'));
    expect(find.text('允许非回环明文监听？'), findsNothing);

    state.mcpSettings();
    await tester.pumpAndSettle();
    expect(find.textContaining('已跳过自动启动'), findsOneWidget);
    expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('auto-start failure is caught, intent stays and retry is shown', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-busy-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final blocker = await tester.runAsync(
      () => ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(() => blocker!.close());
    final repo = mcpRepository(directory)
      ..mcpListen = <String, dynamic>{
        'address': '127.0.0.1',
        'port': blocker!.port,
        'allowedHosts': <String>[],
        'allowedOrigins': <String>[],
      };
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    final dynamic state = tester.state(find.byType(Workbench));
    final server = state.mcpServer as McpServer;

    await pumpUntil(
      tester,
      () => state.mcpAutoStartMessage != null,
      step: const Duration(seconds: 1),
    );
    expect(server.running, isFalse);
    expect(repo.mcpAutoStart, isTrue);
    expect(state.mcpAutoStartMessage, contains('自动启动失败'));

    state.mcpSettings();
    await tester.pumpAndSettle();
    expect(find.textContaining('自动启动失败'), findsOneWidget);
    expect(find.byKey(const Key('mcp-service-retry')), findsOneWidget);
    expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final disable in [false, true]) {
    testWidgets(
      disable
          ? 'disabling saved intent cancels a background startup retry'
          : 'auto-start recovers when the occupied port becomes available',
      (tester) async {
        final directory = Directory.systemTemp.createTempSync('salp-mcp-retry-');
        addTearDown(() => directory.deleteSync(recursive: true));
        final blocker = (await tester.runAsync(
          () => ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
        ))!;
        addTearDown(() => blocker.close());
        final repo = mcpRepository(directory)..mcpListen['port'] = blocker.port;
        await tester.pumpWidget(
          localizedTestApp(home: Workbench(repository: repo)),
        );
        final dynamic state = tester.state(find.byType(Workbench));
        final server = state.mcpServer as McpServer;
        var finished = false;
        (state.mcpAutoStartTask as Future<void>).then((_) => finished = true);
        List<File> audits() {
          final logs = Directory('${directory.path}/mcp-audit');
          return logs.existsSync()
              ? logs.listSync().whereType<File>().toList()
              : [];
        }

        try {
          await pumpUntil(tester, () {
            final files = audits();
            return files.isNotEmpty &&
                files.every((file) => !SessionLog.isActive(file));
          });
          expect(audits(), hasLength(1));
          expect(finished, isFalse);
          expect(state.mcpAutoStartMessage, isNull);

          if (disable) {
            state.mcpSettings();
            await tester.pumpAndSettle();
            final toggle = find.byKey(const Key('mcp-service-switch'));
            await tester.ensureVisible(toggle);
            await tester.tap(toggle);
            await pumpUntil(
              tester,
              () => !repo.mcpAutoStart && finished,
              rounds: 30,
            );
            expect(repo.mcpAutoStart, isFalse);
            expect(
              finished,
              isTrue,
              reason: 'disabling must cancel pending retries',
            );
          }

          await tester.runAsync(() => blocker.close());
          await pumpUntil(
            tester,
            () => server.running,
            rounds: disable ? 5 : 300,
            step: const Duration(seconds: 1),
          );
          expect(server.running, !disable);
          expect(audits(), hasLength(disable ? 1 : 2));
          if (!disable) expect(state.mcpAutoStartMessage, isNull);
        } finally {
          await tester.runAsync(() => server.close());
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  }

  testWidgets('auto-start cancellation is caught without crashing', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-mcp-cancel-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = CancellingRepository(directory, Uint8List(32))
      ..mcpAutoStart = true
      ..mcpListen = <String, dynamic>{
        'address': '127.0.0.1',
        'port': 0,
        'allowedHosts': <String>[],
        'allowedOrigins': <String>[],
      };
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    final dynamic state = tester.state(find.byType(Workbench));
    final server = state.mcpServer as McpServer;

    await pumpUntil(tester, () => state.mcpAutoStartMessage != null);

    expect(server.running, isFalse);
    expect(state.mcpAutoStartMessage, contains('自动启动失败'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
