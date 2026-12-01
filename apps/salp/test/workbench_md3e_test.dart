import 'workspace_navigation.dart';

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/server_metrics.dart';
import 'package:salp/ui/serial_dialog.dart';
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
    'wide workbench uses one expandable rail and a permanent host tab',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.selectedIndex, 0);
      expect(rail.destinations, hasLength(3));
      expect(rail.minWidth, 80);
      expect(tester.getSize(find.byKey(const Key('workbench-rail'))).width, 80);
      expect(find.byKey(const Key('host-tree')), findsNothing);
      expect(find.byKey(const Key('home-tab')), findsNothing);
      expect(find.byKey(const Key('home-page')), findsNothing);
      expect(find.byKey(const Key('page-tab-hosts')), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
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
        1,
      );
      expect(find.text('密钥管理'), findsOneWidget);

      await navigate(tester, '脚本');
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        2,
      );
      expect(find.text('脚本管理'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'desktop rail owns each global tool once and top-right hosts settings and lock',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final repo = seededRepository();
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations, hasLength(3));
      expect(rail.scrollable, isTrue);
      final strip = find.byKey(const Key('session-tab-strip'));
      for (final tooltip in ['设置', '未设置主密码，无法锁定']) {
        expect(
          find.descendant(of: strip, matching: find.byTooltip(tooltip)),
          findsOneWidget,
          reason: '$tooltip must appear exactly once at the workspace top-right',
        );
        expect(
          inRail(find.byTooltip(tooltip)),
          findsNothing,
          reason: '$tooltip moved out of the desktop rail',
        );
      }
      final status = find.byKey(const Key('status-bar'));
      for (final tooltip in ['本地终端', '串口终端']) {
        expect(
          find.descendant(of: status, matching: find.byTooltip(tooltip)),
          findsOneWidget,
          reason: '$tooltip must appear exactly once in the status bar',
        );
        expect(
          inRail(find.byTooltip(tooltip)),
          findsNothing,
          reason: '$tooltip moved out of the desktop rail',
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
    'short desktop keeps three destinations and top-right tools reachable',
    (tester) async {
      await useSurface(tester, const Size(800, 480));
      final repo = seededRepository();
      await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
      await tester.pumpAndSettle();

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations, hasLength(3));
      expect(rail.scrollable, isTrue);
      expect(tester.getSize(find.byKey(const Key('workbench-rail'))).width, 80);
      final strip = find.byKey(const Key('session-tab-strip'));
      expect(
        find
            .descendant(of: strip, matching: find.byTooltip('设置'))
            .hitTestable(),
        findsOneWidget,
      );
      expect(
        find
            .descendant(
              of: strip,
              matching: find.byTooltip('未设置主密码，无法锁定'),
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.shield_outlined), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('status-bar-local')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('status-bar-local')).hitTestable(),
        findsOneWidget,
      );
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
      await tester.tap(find.byKey(const Key('status-bar-local')));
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
        44,
      );
      expect(tester.getSize(tab).height, lessThanOrEqualTo(40));
      expect(find.byTooltip('关闭会话'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('rail divider and icon anchors stay fixed while expanding', (
    tester,
  ) async {
    await useSurface(tester, const Size(1440, 900));
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
    await tester.pumpAndSettle();

    final rail = find.byKey(const Key('workbench-rail'));
    BoxBorder? border() {
      final decoration =
          tester.widget<DecoratedBox>(rail).decoration as BoxDecoration?;
      return decoration?.border;
    }

    expect((border() as Border).right.width, 1);
    final leading = find.byTooltip('展开导航');
    final mcpIcon = find.byTooltip('MCP 代理');
    final leadingX = tester.getCenter(leading).dx;
    final settingsX = tester.getCenter(mcpIcon).dx;
    await tester.tap(leading);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final midWidth = tester.getSize(rail).width;
    expect(midWidth, greaterThan(80));
    expect(midWidth, lessThan(208));
    expect(
      tester.getCenter(find.byTooltip('收起导航')).dx,
      closeTo(leadingX, 0.01),
    );
    expect(tester.getCenter(mcpIcon).dx, closeTo(settingsX, 0.01));
    expect((border() as Border).right.width, 1);

    await tester.pumpAndSettle();
    expect(tester.getSize(rail).width, 208);
    expect(
      tester.getCenter(find.byTooltip('收起导航')).dx,
      closeTo(leadingX, 0.01),
    );
    expect(tester.getCenter(mcpIcon).dx, closeTo(settingsX, 0.01));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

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
      for (final label in ['主机', '密钥', '脚本']) {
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
    for (final action in ['本地终端', '串口终端']) {
      expect(find.widgetWithText(ListTile, action), findsOneWidget);
    }
    for (final action in ['设置', '未设置主密码，无法锁定']) {
      expect(find.widgetWithText(ListTile, action), findsNothing);
    }
    final strip = find.byKey(const Key('session-tab-strip'));
    expect(
      find.descendant(of: strip, matching: find.byTooltip('设置')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: strip,
        matching: find.byTooltip('未设置主密码，无法锁定'),
      ),
      findsOneWidget,
    );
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
    tester.state<ScaffoldState>(find.byType(Scaffold)).closeDrawer();
    await tester.pumpAndSettle();
    final lockButton = tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(const Key('session-tab-strip')),
        matching: find.widgetWithIcon(IconButton, Icons.lock_outline),
      ),
    );
    expect(lockButton.onPressed, isNull);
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
        repo.appearance.value = const AppearanceSettings(
          showStatusBarHints: true,
        );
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

  testWidgets('status bar entries sit on the right and hints gate detail', (
    tester,
  ) async {
    await useSurface(tester, const Size(1440, 900));
    final repo = seededRepository();
    await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
    await tester.pumpAndSettle();

    final status = find.byKey(const Key('status-bar'));
    expect(
      find.descendant(
        of: status,
        matching: find.byKey(const Key('status-bar-local')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: status,
        matching: find.byKey(const Key('status-bar-serial')),
      ),
      findsOneWidget,
    );
    expect(
      tester.getCenter(find.byKey(const Key('status-bar-serial'))).dx,
      greaterThan(tester.getRect(status).center.dx),
    );
    // Default is quiet: no entry labels and no host/script counts.
    expect(
      find.descendant(of: status, matching: find.text('本地终端')),
      findsNothing,
    );
    expect(
      find.descendant(of: status, matching: find.text('串口终端')),
      findsNothing,
    );
    expect(
      find.descendant(of: status, matching: find.textContaining('主机')),
      findsNothing,
    );
    expect(
      find.descendant(of: status, matching: find.text('就绪')),
      findsOneWidget,
    );

    // Enabling hints restores labels and the detailed counts.
    repo.appearance.value = const AppearanceSettings(showStatusBarHints: true);
    await tester.pumpWidget(MaterialApp(home: Workbench(repository: repo)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('status-bar-local-label')), findsOneWidget);
    expect(find.byKey(const Key('status-bar-serial-label')), findsOneWidget);
    expect(
      find.descendant(of: status, matching: find.text('本地终端')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: status, matching: find.text('串口终端')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: status,
        matching: find.textContaining('1 主机 · 1 脚本'),
      ),
      findsOneWidget,
    );

    // Entries reuse the existing actions: serial opens the dialog.
    await tester.tap(find.byKey(const Key('status-bar-serial')));
    await tester.pumpAndSettle();
    expect(find.byType(SerialDialog), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // Local opens the same terminal session as the rail/drawer entry.
    await tester.tap(find.byKey(const Key('status-bar-local')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('本地终端 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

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
