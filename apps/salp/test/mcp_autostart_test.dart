import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
  void checkAuthority(int captured) {
    super.checkAuthority(captured);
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
