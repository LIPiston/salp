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
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'nested groups browse descendants with tags and search at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var opens = 0;
        var selected = 0;
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(
              body: HostOverview(
                hosts: [
                  Host(
                    id: 'api',
                    name: 'API',
                    address: 'api.test',
                    group: '生产/Web/API',
                    tags: ['web'],
                  ),
                  Host(
                    id: 'db',
                    name: 'DB',
                    address: 'db.test',
                    group: '生产/数据库',
                    tags: ['database'],
                  ),
                  Host(
                    id: 'direct',
                    name: 'Direct',
                    address: 'direct.test',
                    group: '生产',
                  ),
                  Host(
                    id: 'other',
                    name: 'Other',
                    address: 'other.test',
                    group: '生产备份/Web',
                    tags: ['web'],
                  ),
                  Host(id: 'old', name: 'Old', address: 'old.test'),
                ],
                selectedId: null,
                onSelect: (_) => selected++,
                onOpen: (_) => opens++,
                onCreate: () {},
                onImport: () {},
                menuBuilder: (_) => const SizedBox(width: 36),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(String key) async {
          await tester.ensureVisible(find.byKey(Key(key)));
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
        }

        await tap('host-group-生产');
        expect(find.byKey(const Key('host-card-api')), findsOneWidget);
        expect(find.byKey(const Key('host-card-db')), findsOneWidget);
        expect(find.byKey(const Key('host-card-direct')), findsOneWidget);
        expect(find.byKey(const Key('host-card-other')), findsNothing);
        expect(find.byKey(const Key('host-card-old')), findsNothing);
        await tap('host-group-生产/Web');
        expect(find.byKey(const Key('host-group-生产/Web/API')), findsOneWidget);
        expect(find.byKey(const Key('host-card-api')), findsOneWidget);
        expect(find.byKey(const Key('host-card-db')), findsNothing);
        await tap('host-breadcrumb-生产');
        await tap('host-tag-web');
        expect(find.byKey(const Key('host-card-api')), findsOneWidget);
        expect(find.byKey(const Key('host-card-db')), findsNothing);
        await tester.enterText(
          find.byKey(const Key('host-overview-search')),
          'absent',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('host-card-api')), findsNothing);
        // Subgroup navigation remains available even when other filters have no match.
        await tap('host-group-生产/Web');
        await tap('host-clear-filters');
        expect(find.byKey(const Key('host-card-api')), findsOneWidget);
        expect(find.byKey(const Key('host-card-other')), findsNothing);
        await tap('host-group-all');
        await tap('host-group-');
        expect(find.byKey(const Key('host-card-old')), findsOneWidget);
        expect(find.byKey(const Key('host-card-api')), findsNothing);
        await tap('host-group-all');
        expect(find.byKey(const Key('host-card-api')), findsOneWidget);
        expect(opens, 0);
        expect(selected, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'tags combine across groups with search and clear without connecting',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Host tagged(String id, String group, List<String> tags) => Host.fromJson({
        'id': id,
        'name': id,
        'address': '$id.test',
        'port': 22,
        'username': 'deploy',
        'group': group,
        'tags': tags,
      });
      var opens = 0;
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: HostOverview(
              hosts: [
                tagged('api', 'East', ['Production', 'web']),
                tagged('db', 'West', ['production', 'database']),
                tagged('dev', 'East', ['web']),
              ],
              selectedId: null,
              onSelect: (_) {},
              onOpen: (_) => opens++,
              onCreate: () {},
              onImport: () {},
              menuBuilder: (_) => const SizedBox(width: 36),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-tag-production')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-db')), findsOneWidget);
      expect(find.byKey(const Key('host-card-dev')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('host-tag-web')));
      await tester.tap(find.byKey(const Key('host-tag-web')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-db')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('host-overview-search')),
        'missing',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-card-api')), findsNothing);
      await tester.tap(find.byKey(const Key('host-clear-filters')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-db')), findsOneWidget);
      expect(find.byKey(const Key('host-card-dev')), findsOneWidget);
      expect(opens, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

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

  testWidgets('fixed tabs never open pages and host tap opens inline details', (
    tester,
  ) async {
    await showWorkbench(tester);
    expect(find.byKey(const Key('library-tab')), findsOneWidget);
    expect(find.byKey(const Key('home-tab')), findsNothing);
    expect(find.byKey(const Key('page-tab-hosts')), findsNothing);
    expect(find.byKey(const Key('new-connection-button')), findsNothing);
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

  for (final width in [390.0, 1280.0]) {
    testWidgets('inline selection preserves overview width at $width', (
      tester,
    ) async {
      final repo = await showWorkbench(
        tester,
        size: Size(width, 1000),
        hosts: [
          for (var i = 0; i < 6; i++)
            Host(
              id: 'grid-$i',
              name: 'Grid $i',
              address: 'grid-$i.test',
              jumpIds: i == 0 ? ['docs'] : [],
              tags: ['production'],
            ),
        ],
      );
      repo.credentials['grid-0'] = const Credential(
        password: 'never-show-password',
        privateKey: 'never-show-key',
        passphrase: 'never-show-passphrase',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-view-grid')));
      await tester.pumpAndSettle();
      final cards = [
        for (var i = 0; i < 6; i++) find.byKey(Key('host-card-grid-$i')),
      ];
      final before = cards.map(tester.getRect).toList();
      final overview = find.byKey(const Key('host-overview'));
      final beforeOverview = tester.getRect(overview);
      await tester.tap(cards.first);
      await tester.pumpAndSettle();
      expect(tester.getRect(cards.first), before.first);
      expect(tester.getRect(overview), beforeOverview);
      expect(find.byKey(const Key('host-detail')), findsOneWidget);
      expect(find.byKey(const Key('host-selected-grid-0')), findsOneWidget);
      expect(find.textContaining('认证方式: 私钥 · 密码'), findsOneWidget);
      expect(find.textContaining('跳板主机: 文档服务器'), findsOneWidget);
      expect(find.textContaining('never-show-'), findsNothing);
      final rect = tester.getRect(find.byKey(const Key('host-detail')));
      expect(rect.left, before.first.left);
      expect(
        rect.right,
        closeTo(width < 760 ? before.first.right : before[1].right, 0.1),
      );
      expect(find.byKey(const Key('host-detail')), findsOneWidget);
      if (width >= 760) {
        final detailOverviewWidth = tester.getSize(overview).width;
        await tester.tap(cards[1]);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('host-detail')), findsOneWidget);
        expect(tester.getSize(overview).width, detailOverviewWidth);
        expect(find.byKey(const Key('host-selected-grid-1')), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('host-detail-back')));
      await tester.pumpAndSettle();
      expect(cards.map(tester.getRect).toList(), before);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('toolbar keeps settings and unavailable lock reachable', (
    tester,
  ) async {
    final repo = await showWorkbench(tester);
    expect(find.byIcon(Icons.shield_outlined), findsNothing);
    expect(find.byKey(const Key('library-nav')), findsOneWidget);
    expect(find.byKey(const Key('library-nav-settings')), findsNothing);
    expect(find.byKey(const Key('settings-open-button')), findsOneWidget);
    expect(find.byTooltip('未设置主密码，无法锁定'), findsOneWidget);
    final epoch = repo.epoch;
    final dynamic state = tester.state(find.byType(Workbench));
    state.lock();
    await tester.pump();
    expect(repo.locked, false);
    expect(repo.epoch, epoch);
    expect(find.byKey(const Key('library-tab')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'terminal enters with a fade and the host tab retains the session, reduced=$reduced',
      (tester) async {
        await showWorkbench(tester, reduceMotion: reduced);
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('host-local-terminal')));
        await tester.pump();
        final transition = find.byKey(const Key('session-entry'));
        double opacity() =>
            tester.widget<FadeTransition>(transition).opacity.value;
        expect(opacity(), reduced ? 1 : 0);
        if (!reduced) {
          await tester.pump(const Duration(milliseconds: 120));
          expect(opacity(), closeTo(0.5, 0.05));
          await tester.pump(const Duration(milliseconds: 120));
        }
        expect(opacity(), 1);
        final terminal = tester
            .widget<TerminalView>(find.byType(TerminalView))
            .terminal;
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('host-overview')), findsOneWidget);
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
