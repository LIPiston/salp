import 'workspace_navigation.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/server_metrics.dart';
import 'package:salp/ui/workbench.dart';

Future<void> useSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Repository seededRepository() {
  final repo = Repository(Directory.systemTemp, Uint8List(32));
  repo.hosts.add(
    Host(
      id: 'probe',
      name: 'Probe host',
      address: 'probe.example',
      username: 'deploy',
    ),
  );
  repo.snippets['ops/health'] = 'uptime';
  return repo;
}

Finder inRail(Finder matching) => find.descendant(
  of: find.byKey(const Key('workbench-rail')),
  matching: matching,
);

Finder inBottomNav(Finder matching) => find.descendant(
  of: find.byKey(const Key('workbench-bottom-nav')),
  matching: matching,
);

void main() {
  testWidgets(
    'wide workbench uses one expandable rail and a permanent home tab',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.selectedIndex, 0);
      expect(rail.destinations, hasLength(4));
      expect(rail.minWidth, 80);
      expect(tester.getSize(find.byKey(const Key('workbench-rail'))).width, 80);
      expect(find.byKey(const Key('host-tree')), findsNothing);
      await navigate(tester, '主机');
      expect(find.byKey(const Key('host-tree')), findsNothing);
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      expect(find.byKey(const Key('session-tab-strip')), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('status-bar'))).height, 32);

      await navigate(tester, '密钥');
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        2,
      );
      expect(find.text('密钥管理'), findsOneWidget);

      await navigate(tester, '脚本');
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        3,
      );
      expect(find.text('脚本管理'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'desktop rail owns each global tool once and the tree footer is gone',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final repo = seededRepository();
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations, hasLength(4));
      expect(rail.scrollable, isTrue);
      for (final tooltip in ['本地终端', '串口终端', '设置', '未设置主密码，无法锁定']) {
        expect(
          inRail(find.byTooltip(tooltip)),
          findsOneWidget,
          reason: '$tooltip must appear exactly once in the rail',
        );
      }
      expect(
        find.descendant(
          of: find.byKey(const Key('host-tree')),
          matching: find.byTooltip('新建主机'),
        ),
        findsNothing,
      );
      for (final label in ['本地终端', '串口终端', '设置', '未设置主密码，无法锁定']) {
        expect(
          find.descendant(
            of: find.byKey(const Key('host-tree')),
            matching: find.text(label),
          ),
          findsNothing,
          reason: '$label belongs to the desktop rail, not the tree footer',
        );
      }
      expect(
        find.widgetWithText(ListTile, '已保存主机与活动会话分开呈现\n凭据由系统安全存储保护'),
        findsNothing,
      );
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'short desktop keeps four destinations and scrolls the rail tools',
    (tester) async {
      await useSurface(tester, const Size(800, 480));
      final repo = seededRepository();
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations, hasLength(4));
      expect(rail.scrollable, isTrue);
      expect(tester.getSize(find.byKey(const Key('workbench-rail'))).width, 80);
      expect(inRail(find.byTooltip('设置')).hitTestable(), findsOneWidget);
      expect(
        inRail(find.byTooltip('未设置主密码，无法锁定')).hitTestable(),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.shield_outlined), findsNothing);

      await tester.ensureVisible(inRail(find.byTooltip('本地终端')));
      await tester.pumpAndSettle();
      expect(inRail(find.byTooltip('本地终端')).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'active session tab uses a tonal container and primary indicator',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.ensureVisible(inRail(find.byTooltip('本地终端')));
      await tester.tap(inRail(find.byTooltip('本地终端')));
      await tester.pump(const Duration(milliseconds: 100));

      final tab = find.byKey(const Key('session-tab-0'));
      expect(tab, findsOneWidget);
      final colors = Theme.of(tester.element(tab)).colorScheme;
      final decoration =
          tester
                  .widget<Container>(
                    find
                        .ancestor(of: tab, matching: find.byType(Container))
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect(decoration.color, colors.surfaceContainerHigh);
      final indicator = tester.widget<Container>(
        find.byKey(const Key('session-tab-indicator-0')),
      );
      expect((indicator.decoration! as BoxDecoration).color, colors.primary);
      expect(
        tester.getSize(find.byKey(const Key('session-tab-strip'))).height,
        56,
      );
      expect(find.byTooltip('关闭会话'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'navigation logo toggles labels without leaving the current page',
    (tester) async {
      await useSurface(tester, const Size(1024, 768));
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byKey(const Key('host-tree')), findsNothing);
      expect(inRail(find.text('主机')), findsOneWidget);

      await tester.tap(inRail(find.text('s_')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('workbench-rail'))).width,
        208,
      );
      expect(inRail(find.text('主机')).hitTestable(), findsOneWidget);
      await navigate(tester, '主机');
      await tester.tap(inRail(find.text('s_')));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const Key('workbench-rail'))).width, 80);
      for (final label in ['主页', '主机', '密钥', '脚本']) {
        expect(inRail(find.text(label)).hitTestable(), findsNothing);
      }
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      expect(find.byKey(const Key('host-tree')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('390 uses one drawer and keeps live tabs across sections', (
    tester,
  ) async {
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);
    await useSurface(tester, const Size(390, 844));
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    await navigate(tester, '密钥');
    expect(find.text('密钥管理'), findsOneWidget);
    await navigate(tester, '脚本');
    expect(find.text('脚本管理'), findsOneWidget);
    await tester.tap(find.byTooltip('导航菜单'));
    await tester.pumpAndSettle();
    for (final action in ['本地终端', '串口终端', '设置', '未设置主密码，无法锁定']) {
      expect(find.widgetWithText(ListTile, action), findsOneWidget);
    }
    expect(find.widgetWithText(ListTile, '新建主机'), findsNothing);
    await navigate(tester, '本地终端');
    expect(find.byKey(const Key('session-tab-0')), findsOneWidget);
    await navigate(tester, '脚本');
    expect(find.text('脚本管理'), findsOneWidget);
    expect(find.byKey(const Key('session-entry')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('session-tab-0')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('session-tab-0')), findsOneWidget);
    expect(find.text('脚本管理'), findsNothing);
    expect(find.byKey(const Key('session-entry')), findsOneWidget);
    await tester.tap(find.byTooltip('导航菜单'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ListTile, '未设置主密码，无法锁定'));
    await tester.tap(find.widgetWithText(ListTile, '未设置主密码，无法锁定'));
    await tester.pumpAndSettle();
    expect(repo.locked, false);
    expect(repo.masterPassword, isNull);
    expect(find.byKey(const Key('system-auth-required')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets(
      'status bar keeps connection and resources at ${size.width.toInt()} wide',
      (tester) async {
        await useSurface(tester, size);
        final repo = Repository(Directory.systemTemp, Uint8List(32));
        final host = Host(
          id: 'probe',
          name: 'Long session name that must yield',
          address: '127.0.0.1',
          port: 1,
          probe: const HostProbeSettings(enabled: true, intervalSeconds: 15),
        );
        repo.hosts.add(host);
        await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
        await tester.pumpAndSettle();

        final dynamic workbench = tester.state(find.byType(Workbench));
        workbench.files(host);
        await tester.pumpAndSettle();
        final dynamic tab = workbench.currentTab;
        tab.files.status = '已连接';
        tab.files.notifyListeners();
        final probe = workbench.probes[host.id];
        probe.metrics = ServerMetrics(
          40,
          2 * 1024 * 1024 * 1024,
          8 * 1024 * 1024 * 1024,
          128,
          256,
          DateTime.utc(2026),
        );
        probe.running = true;
        probe.status = '已更新';
        probe.notifyListeners();
        await tester.pump();

        final status = find.byKey(const Key('status-bar'));
        expect(
          find.descendant(of: status, matching: find.textContaining('CPU 40%')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: status,
            matching: find.textContaining('内存 2.0/8.0 GiB'),
          ),
          findsOneWidget,
        );
        if (size.width < 760) {
          expect(
            find.descendant(of: status, matching: find.text('SFTP · 已连接')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: status,
              matching: find.textContaining('Long session name'),
            ),
            findsNothing,
          );
        } else {
          expect(
            find.descendant(
              of: status,
              matching: find.text(
                'SFTP · Long session name that must yield · SFTP · 已连接',
              ),
            ),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'scripts panel keeps MD3E cards and the newline execution warning',
    (tester) async {
      await useSurface(tester, const Size(800, 600));
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.snippets['ops/health'] = 'uptime\ndf -h';
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();
      await navigate(tester, '脚本');

      expect(find.byKey(const Key('script-editor-card')), findsOneWidget);
      expect(find.byKey(const Key('script-target-card')), findsOneWidget);
      expect(find.textContaining('远端可能立即执行'), findsOneWidget);
      await tester.tap(find.widgetWithText(ActionChip, 'ops/health'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-body')))
            .controller!
            .text,
        'uptime\ndf -h',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final size in const [
    Size(1440, 900),
    Size(1024, 768),
    Size(800, 600),
    Size(390, 844),
  ]) {
    testWidgets(
      'MD3E shell fits ${size.width.toInt()}x${size.height.toInt()} at text scale 1.3',
      (tester) async {
        await useSurface(tester, size);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final repo = seededRepository();
        await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await navigate(tester, '脚本');
        expect(find.text('脚本管理'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await navigate(tester, '主机');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
