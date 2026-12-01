import 'support/localized_app.dart';
import 'workspace_navigation.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/server_metrics.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/host_overview.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

Future<Repository> showWorkbench(
  WidgetTester tester, {
  Size size = const Size(1280, 844),
  bool reduceMotion = false,
  List<Host> hosts = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repo = Repository(Directory.systemTemp, Uint8List(32));
  repo.hosts.addAll([
    Host(id: 'docs', name: '文档服务器', address: 'docs.example', group: '文档'),
    Host(id: 'build', name: '构建服务器', address: 'build.example', group: '构建'),
    ...hosts,
  ]);
  await tester.pumpWidget(
    localizedTestApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: Workbench(repository: repo),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('host page filters saved hosts by name, endpoint and group', (
    tester,
  ) async {
    await showWorkbench(tester);
    await navigate(tester, '主机');
    expect(find.text('连接到你的工作现场'), findsNothing);
    expect(find.byKey(const Key('host-card-docs')), findsOneWidget);
    expect(find.byKey(const Key('host-card-build')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('host-overview-search')),
      'build.example',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-card-docs')), findsNothing);
    expect(find.byKey(const Key('host-card-build')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('host-overview-search')), '文档');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-card-docs')), findsOneWidget);
    expect(find.byKey(const Key('host-card-build')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [800.0, 1280.0]) {
    testWidgets('host navigation uses main content at width $width', (
      tester,
    ) async {
      await showWorkbench(tester, size: Size(width, 800));
      expect(find.byKey(const Key('host-tree')), findsNothing);
      expect(find.byIcon(Icons.menu), findsNothing);
      await navigate(tester, '主机');
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      expect(find.byKey(const Key('host-tree')), findsNothing);
      await navigate(tester, '主机');
      expect(find.byKey(const Key('host-tree')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('fixed tabs never open pages and host tap selects detail', (
    tester,
  ) async {
    await showWorkbench(tester);
    expect(find.byKey(const Key('library-tab')), findsOneWidget);
    expect(find.byKey(const Key('home-tab')), findsOneWidget);
    expect(find.byKey(const Key('page-tab-hosts')), findsNothing);
    await tester.tap(find.byKey(const Key('home-tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-card-docs')));
    await tester.pumpAndSettle();
    final dynamic state = tester.state(find.byType(Workbench));
    expect(state.tabs, isEmpty);
    expect(find.byKey(const Key('host-detail')), findsOneWidget);
    expect(find.byKey(const Key('host-selected-docs')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'library navigation keeps settings and unavailable lock at bottom',
    (tester) async {
      final repo = await showWorkbench(tester);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(find.byKey(const Key('library-nav')), findsOneWidget);
      expect(find.byKey(const Key('library-nav-settings')), findsOneWidget);
      expect(find.byTooltip('未设置主密码，无法锁定'), findsOneWidget);
      final epoch = repo.epoch;
      final dynamic state = tester.state(find.byType(Workbench));
      state.lock();
      await tester.pump();
      expect(repo.locked, false);
      expect(repo.epoch, epoch);
      expect(find.byKey(const Key('library-tab')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final reduced in [false, true]) {
    testWidgets(
      'terminal enters linearly and the host tab retains the session, reduced=$reduced',
      (tester) async {
        await showWorkbench(tester, reduceMotion: reduced);
        await tester.tap(find.byKey(const Key('home-tab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home-local-terminal')));
        await tester.pump();
        final transition = find.byKey(const Key('session-entry'));
        Offset offset() =>
            tester.widget<SlideTransition>(transition).position.value;
        expect(offset().dx, reduced ? 0 : 1);
        if (!reduced) {
          await tester.pump(const Duration(milliseconds: 120));
          expect(offset().dx, closeTo(0.5, 0.01));
          await tester.pump(const Duration(milliseconds: 120));
        }
        expect(offset(), Offset.zero);
        final terminal = tester
            .widget<TerminalView>(find.byType(TerminalView))
            .terminal;
        await tester.tap(find.byKey(const Key('home-tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('home-page')), findsOneWidget);
        await tester.tap(find.byKey(const Key('session-tab-0')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
          same(terminal),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('host card shows CPU, memory and uptime from probe metrics', (
    tester,
  ) async {
    final host = Host(
      id: 'health',
      name: '健康检查',
      address: 'health.example',
      probe: const HostProbeSettings(enabled: true, intervalSeconds: 15),
    );
    await showWorkbench(tester, hosts: [host]);
    await navigate(tester, '主机');
    final dynamic state = tester.state(find.byType(Workbench));
    final dynamic probe = state.probes['health'];
    probe.metrics = ServerMetrics(
      40,
      2 * 1024 * 1024 * 1024,
      8 * 1024 * 1024 * 1024,
      128,
      256,
      DateTime.utc(2026),
      uptimeSeconds: 90061,
    );
    probe.running = true;
    probe.status = '已更新';
    probe.notifyListeners();
    await tester.pump();

    final card = find.byKey(const Key('host-card-health'));
    final summary = appStrings.transportMetricsSummary('40', '2.0', '8.0');
    expect(
      find.descendant(of: card, matching: find.textContaining(summary)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining(appStrings.transportUptimeDays(1, 1)),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    probe.metrics = ServerMetrics(
      40,
      2 * 1024 * 1024 * 1024,
      8 * 1024 * 1024 * 1024,
      128,
      256,
      DateTime.utc(2026),
    );
    probe.notifyListeners();
    await tester.pump();
    expect(
      find.descendant(of: card, matching: find.text('运行 —')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'host card selects on tap and opens once on double click or Enter',
    (tester) async {
      var selects = 0;
      var opens = 0;
      final host = Host(
        id: 'solo',
        name: 'Solo',
        address: 'solo.example',
        username: 'deploy',
      );
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: HostOverview(
              hosts: [host],
              selectedId: null,
              onSelect: (_) => selects++,
              onOpen: (_) => opens++,
              onCreate: () {},
              onImport: () {},
              menuBuilder: (_) => const SizedBox(width: 36),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byKey(const Key('host-card-solo'));

      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(selects, 1);
      expect(opens, 0);

      opens = 0;
      await tester.tap(card);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(card);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        opens,
        1,
        reason: 'a double click must open exactly one connection',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(opens, 2, reason: 'Enter on the focused card opens once');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
