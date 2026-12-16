import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_probe.dart';
import 'package:salp/ui/server_status_panel.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'session_probe_fixture.dart';
import 'support/localized_app.dart';

TerminalSession sshSession() =>
    TerminalSession(
        'fixture',
        host: Host(id: 'h', name: 'fixture', address: '127.0.0.1'),
      )
      ..setPhaseForTesting(TerminalConnectionPhase.connected)
      ..connected = true
      ..status = '已连接';

Future<void> useSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> pumpPanel(
  WidgetTester tester, {
  required TerminalSession session,
  required SessionProbeController probe,
  bool enabled = true,
}) async {
  await useSurface(tester);
  await tester.pumpWidget(
    localizedTestApp(
      home: Scaffold(
        body: Row(
          children: [
            const Expanded(child: SizedBox()),
            ServerStatusPanel(
              session: session,
              enabled: enabled,
              authorize: () {},
              probe: probe,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  testWidgets('panel defaults collapsed and samples only CPU/memory', (
    tester,
  ) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    final session = sshSession();
    addTearDown(controller.dispose);
    addTearDown(session.close);
    await pumpPanel(tester, session: session, probe: controller);

    expect(find.byKey(const Key('session-panel')), findsOneWidget);
    expect(find.byKey(const Key('session-panel-cpu')), findsOneWidget);
    expect(find.byKey(const Key('session-panel-memory')), findsOneWidget);
    final processes = tester.widget<ExpansionTile>(
      find.byKey(const Key('session-panel-processes')),
    );
    final docker = tester.widget<ExpansionTile>(
      find.byKey(const Key('session-panel-docker')),
    );
    expect(processes.initiallyExpanded, isFalse);
    expect(docker.initiallyExpanded, isFalse);
    expect(runner.count(kProbeMetricsCommand), 1);
    expect(runner.count(kProbeProcessCommand), 0);
    expect(
      runner.count("id -u && docker ps -a --no-trunc --format '{{json .}}'"),
      0,
    );
    expect(find.text('—'), findsNWidgets(2));

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(runner.count(kProbeMetricsCommand), 2);
    expect(find.text('50%'), findsOneWidget);
    expect(find.textContaining('6.0 / 8.0 GiB'), findsOneWidget);
    expect(find.byKey(const Key('session-panel-history')), findsOneWidget);
    expect(find.textContaining('磁盘:'), findsOneWidget);
    expect(find.textContaining('GPU: 42%'), findsOneWidget);
    expect(find.textContaining('55.5°C'), findsOneWidget);
    final alerts = find.byKey(const Key('session-panel-alerts'));
    await tester.ensureVisible(alerts);
    await tester.tap(alerts);
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNWidgets(3));
    expect(runner.count(kProbeProcessCommand), 0);
    expect(
      runner.count("id -u && docker ps -a --no-trunc --format '{{json .}}'"),
      0,
    );
  });

  testWidgets('expanding processes and Docker collects each list once', (
    tester,
  ) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    final session = sshSession();
    addTearDown(controller.dispose);
    addTearDown(session.close);
    await pumpPanel(tester, session: session, probe: controller);

    final processes = find.byKey(const Key('session-panel-processes'));
    await tester.ensureVisible(processes);
    await tester.tap(processes);
    await tester.pumpAndSettle();
    expect(runner.count(kProbeProcessCommand), 1);
    expect(find.textContaining('/usr/bin/dart run'), findsOneWidget);

    await tester.tap(processes);
    await tester.pumpAndSettle();
    await tester.tap(processes);
    await tester.pumpAndSettle();
    expect(runner.count(kProbeProcessCommand), 1);

    final docker = find.byKey(const Key('session-panel-docker'));
    await tester.ensureVisible(docker);
    await tester.tap(docker);
    await tester.pumpAndSettle();
    expect(
      runner.count("id -u && docker ps -a --no-trunc --format '{{json .}}'"),
      1,
    );
    expect(find.textContaining('nginx:latest'), findsOneWidget);
  });

  testWidgets('non-zero Docker explains unavailability and offers retry', (
    tester,
  ) async {
    final runner = FakeRunner()
      ..dockerResult = const ProbeCommandResult(
        stdout: '',
        stderr:
            'permission denied while trying to connect to the Docker daemon',
        exitCode: 126,
      );
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    final session = sshSession();
    addTearDown(controller.dispose);
    addTearDown(session.close);
    await pumpPanel(tester, session: session, probe: controller);

    final docker = find.byKey(const Key('session-panel-docker'));
    await tester.ensureVisible(docker);
    await tester.tap(docker);
    await tester.pumpAndSettle();
    expect(
      runner.count("id -u && docker ps -a --no-trunc --format '{{json .}}'"),
      1,
    );
    expect(find.textContaining('permission denied'), findsWidgets);
    expect(find.byTooltip('刷新'), findsOneWidget);

    await tester.tap(find.byTooltip('刷新'));
    await tester.pumpAndSettle();
    expect(
      runner.count("id -u && docker ps -a --no-trunc --format '{{json .}}'"),
      2,
    );
  });

  testWidgets('non-SSH sessions show unsupported and run no commands', (
    tester,
  ) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    final session = TerminalSession('local')..connected = true;
    addTearDown(controller.dispose);
    addTearDown(session.close);
    await pumpPanel(tester, session: session, probe: controller);

    expect(find.textContaining('不支持服务器状态'), findsWidgets);
    expect(runner.commands, isEmpty);
    final processes = tester.widget<ExpansionTile>(
      find.byKey(const Key('session-panel-processes')),
    );
    expect(processes.enabled, isFalse);
    expect(controller.running, isFalse);
  });

  testWidgets('disconnecting stops the refresh timer', (tester) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    final session = sshSession();
    addTearDown(controller.dispose);
    addTearDown(session.close);
    await pumpPanel(tester, session: session, probe: controller);
    expect(runner.count(kProbeMetricsCommand), 1);

    session.connected = false;
    session.setPhaseForTesting(TerminalConnectionPhase.disconnected);
    session.notifyListeners();
    await tester.pump();
    expect(controller.running, isFalse);
    expect(find.textContaining('连接已断开'), findsWidgets);

    await tester.pump(const Duration(seconds: 30));
    expect(runner.count(kProbeMetricsCommand), 1);
  });

  testWidgets('disabling and removing the panel stop the refresh timer', (
    tester,
  ) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    final session = sshSession();
    addTearDown(controller.dispose);
    addTearDown(session.close);
    var enabled = true;
    late StateSetter setHarness;
    await useSurface(tester);
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setHarness = setState;
              return Row(
                children: [
                  const Expanded(child: SizedBox()),
                  ServerStatusPanel(
                    session: session,
                    enabled: enabled,
                    authorize: () {},
                    probe: controller,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(runner.count(kProbeMetricsCommand), 1);

    setHarness(() => enabled = false);
    await tester.pump();
    await tester.pump();
    expect(controller.running, isFalse);
    await tester.pump(const Duration(seconds: 30));
    expect(runner.count(kProbeMetricsCommand), 1);

    setHarness(() => enabled = true);
    await tester.pump();
    await tester.pump();
    expect(controller.running, isTrue);
    final beforeRemove = runner.count(kProbeMetricsCommand);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    expect(runner.count(kProbeMetricsCommand), beforeRemove);
  });

  testWidgets('workbench shows the panel only for a wide single terminal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-connection-local')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('session-panel')), findsNothing);
    await tester.tap(find.byKey(const Key('session-server-panel-toggle')));
    await tester.pumpAndSettle();
    final panel = find.byKey(const Key('session-panel'));
    expect(panel, findsOneWidget);
    expect(tester.getSize(panel).width, kServerStatusPanelWidth);
    expect(find.byType(TerminalView), findsOneWidget);
    // Local terminals cannot run server probes, but the panel explains it.
    expect(find.textContaining('不支持服务器状态'), findsWidgets);

    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-connection-local')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换分屏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SimpleDialogOption).first);
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsNWidgets(2));
    expect(find.byKey(const Key('session-panel')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('workbench narrow terminals omit the panel', (tester) async {
    tester.view.physicalSize = const Size(700, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-connection-local')));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsOneWidget);
    expect(find.byKey(const Key('session-panel')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
