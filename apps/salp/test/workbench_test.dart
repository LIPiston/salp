import 'support/localized_app.dart';
import 'workspace_navigation.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/master_password.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/workbench.dart';
import 'package:salp/ui/sync_dialog.dart';

Future<void> osNotification(WidgetTester tester, String method) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'dev.salp/session-lock',
    const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('short desktop window keeps rail tools reachable by scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-general')));
    await tester.pumpAndSettle();
    expect(find.text('第三方许可证'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'failed connection overlay opens the matching host in the vault editor',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      final host = Host(
        id: 'failed-host',
        name: '连接失败主机',
        address: 'failed.test',
        username: 'deploy',
      );
      repo.hosts.add(host);
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await tester.pumpAndSettle();

      final dynamic state = tester.state(find.byType(Workbench));
      state.openSessionForTesting(terminal: host);
      await tester.pump();
      final dynamic session = state.tabs.first.terminal;
      session.setPhaseForTesting(TerminalConnectionPhase.failed);
      await tester.pump();

      final edit = find.byKey(const Key('connection-overlay-edit-host'));
      expect(edit, findsOneWidget);
      await tester.tap(edit);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('host-editor')), findsOneWidget);
      expect(find.widgetWithText(TextField, '地址'), findsOneWidget);
      expect(find.text('连接失败主机'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('closing a disconnected SSH session cancels auto reconnect', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.appearance.value = repo.appearance.value.copyWith(autoReconnect: true);
    final host = Host(
      id: 'auto-reconnect-host',
      name: '自动重连测试',
      address: 'auto-reconnect.test',
    );
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    final dynamic state = tester.state(find.byType(Workbench));
    state.openSessionForTesting(terminal: host);
    await tester.pump();
    final dynamic session = state.tabs.first.terminal;
    session.connected = true;
    session.setPhaseForTesting(TerminalConnectionPhase.connected);
    session.connected = false;
    session.setPhaseForTesting(TerminalConnectionPhase.disconnected);
    await tester.pump();
    expect(state.autoReconnectTimerCountForTesting, 1);

    await state.close(0);
    await tester.pumpAndSettle();
    expect(state.autoReconnectTimerCountForTesting, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(state.tabs, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'OS lock gates the app even with no master password and only OS unlock restores it',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      final before = repo.epoch;
      await osNotification(tester, 'lock');
      expect(repo.locked, true);
      expect(repo.epoch, greaterThan(before));
      expect(find.byKey(const Key('host-overview')), findsNothing);
      expect(find.text('等待系统解锁'), findsOneWidget);
      final lockedEpoch = repo.epoch;
      await osNotification(tester, 'unlock');
      expect(repo.locked, false);
      expect(repo.epoch, greaterThan(lockedEpoch));
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'OS unlock cannot bypass an existing application master password',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.masterPassword = await tester.runAsync(
        () => MasterPassword.create('test-master-password'),
      );
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await osNotification(tester, 'lock');
      expect(repo.locked, true);
      await osNotification(tester, 'unlock');
      expect(repo.locked, true);
      expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'manual lock without a master password leaves the active session and epoch alone',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await openLocal(tester);
      final before = repo.epoch;
      final dynamic state = tester.state(find.byType(Workbench));
      state.lock();
      await tester.pumpAndSettle();
      expect(repo.locked, false);
      expect(repo.epoch, before);
      expect(find.byKey(const Key('session-tab-0')), findsOneWidget);
      expect(find.byKey(const Key('system-auth-required')), findsNothing);
      // The lock control sits in the top-right toolbar, which stays visible
      // while the session view is open.
      await navigate(tester, '主机');
      expect(find.byTooltip('未设置主密码，无法锁定'), findsOneWidget);
      await tester.tap(find.byKey(const Key('session-tab-0')));
      await tester.pumpAndSettle();
      await osNotification(tester, 'lock');
      expect(repo.locked, true);
      expect(find.text('等待系统解锁'), findsOneWidget);
      await osNotification(tester, 'unlock');
      expect(repo.locked, false);
      expect(find.byKey(const Key('session-tab-0')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'OS lock/unlock cycle cannot bypass a manual lock with an existing master password',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.masterPassword = await tester.runAsync(
        () => MasterPassword.create('existing-master-password'),
      );
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await tester.ensureVisible(find.byKey(const Key('lock-open-button')));
      await tester.tap(find.byKey(const Key('lock-open-button')));
      await tester.pumpAndSettle();
      expect(repo.locked, true);
      await osNotification(tester, 'lock');
      await osNotification(tester, 'unlock');
      expect(repo.locked, true);
      expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'manual lock with an existing password requires the current password',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.masterPassword = await tester.runAsync(
        () => MasterPassword.create('existing-master-password'),
      );
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await tester.ensureVisible(find.byKey(const Key('lock-open-button')));
      await tester.tap(find.byKey(const Key('lock-open-button')));
      await tester.pumpAndSettle();
      expect(repo.locked, true);
      expect(find.text('设置主密码并解锁'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, '主密码'),
        'wrong-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)),
      );
      await tester.pumpAndSettle();
      expect(repo.locked, true);
      expect(find.text('主密码不正确或验证失败'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, '主密码'),
        'existing-master-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)),
      );
      await tester.pumpAndSettle();
      expect(repo.locked, false);
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'navigation opens host, SFTP and local terminal panes from the compact rail and tree',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.hosts.add(
        Host(id: 'probe', name: 'Local probe', address: '127.0.0.1', port: 1),
      );
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await navigate(tester, '主机');
      await tester.tap(find.byKey(const Key('host-card-probe')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Local probe'), findsWidgets);
      await navigate(tester, '主机');
      final hostActions = find.descendant(
        of: find.byKey(const Key('host-card-probe')),
        matching: find.byTooltip('主机操作'),
      );
      expect(hostActions, findsOneWidget);
      await tester.tap(hostActions);
      await tester.pumpAndSettle();
      expect(find.text('打开文件传输'), findsOneWidget);
      await tester.tap(find.text('打开文件传输'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Local probe · SFTP'), findsOneWidget);
      await tester.pump(const Duration(seconds: 16));
      await openLocal(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(localSessionTitle('本地终端', 1)), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'key inventory shows only metadata and never private key material',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.hosts.add(
        Host(
          id: 'keyed',
          name: 'Key host',
          address: 'key.example',
          username: 'deploy',
        ),
      );
      repo.credentials['keyed'] = const Credential(
        privateKey: 'test-private-key-value',
        passphrase: 'test-passphrase-value',
      );
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await navigate(tester, '密钥');
      await tester.tap(find.byKey(const Key('key-library-legacy')));
      await tester.pumpAndSettle();
      expect(find.text('Key host'), findsWidgets);
      expect(find.textContaining('deploy@key.example'), findsWidgets);
      expect(find.textContaining('私钥'), findsWidgets);
      expect(find.textContaining('test-private-key-value'), findsNothing);
      expect(find.textContaining('test-passphrase-value'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'script management is data-backed and requires an explicit connected target',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.snippets['ops/health'] = 'uptime';
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await navigate(tester, '脚本');
      expect(find.text('ops/health'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('script-card-ops/health')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-body')))
            .controller!
            .text,
        'uptime',
      );
      await tester.ensureVisible(find.widgetWithText(FilledButton, '粘贴到所选会话'));
      await tester.tap(find.widgetWithText(FilledButton, '粘贴到所选会话'));
      await tester.pumpAndSettle();
      expect(find.text('请选择已连接的终端会话'), findsOneWidget);
      expect(find.text('已粘贴当前预览内容，不会自动追加回车'), findsNothing);
      await tester.enterText(find.byKey(const Key('script-body')), 'unsaved');
      final dynamic workbench = tester.state(find.byType(Workbench));
      final Future<void> back = workbench.navigateBack();
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的脚本？'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      await back;
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-body')))
            .controller!
            .text,
        'unsaved',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('medium desktop collapses and expands the library navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      localizedTestApp(
        home: Workbench(
          repository: Repository(Directory.systemTemp, Uint8List(32)),
        ),
      ),
    );
    await navigate(tester, '主机');
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(find.byKey(const Key('library-nav')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('library-nav'))).width, 48);
    await tester.tap(find.byKey(const Key('library-nav-toggle')));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('library-nav'))).width, 168);
    await tester.tap(find.byKey(const Key('library-nav-toggle')));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('library-nav'))).width, 48);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('collapsed rail centers nav icons and expanded keeps the label', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      localizedTestApp(
        home: Workbench(
          repository: Repository(Directory.systemTemp, Uint8List(32)),
        ),
      ),
    );
    await navigate(tester, '主机');
    final nav = find.byKey(const Key('library-nav'));
    final hosts = find.byKey(const Key('library-nav-hosts'));
    final icon = find.descendant(of: hosts, matching: find.byType(Icon));
    expect(tester.getSize(nav).width, 48);
    expect(tester.getCenter(icon).dx, closeTo(tester.getCenter(nav).dx, 1));
    expect(
      find.descendant(of: hosts, matching: find.byType(Text)),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('library-nav-toggle')));
    await tester.pumpAndSettle();
    expect(tester.getSize(nav).width, 168);
    expect(
      find.descendant(of: hosts, matching: find.byType(Text)),
      findsOneWidget,
    );
    expect(tester.getCenter(icon).dx, lessThan(tester.getCenter(nav).dx));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('compact drawer navigates key inventory and scripts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.snippets['ops/health'] = 'uptime';
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    await tester.tap(find.byKey(const Key('library-nav-button')));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    expect(find.byIcon(Icons.shield_outlined), findsNothing);
    await tester.tap(find.byKey(const Key('library-nav-keys')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('key-new')), findsOneWidget);
    expect(find.byKey(const Key('home-page')), findsNothing);
    await tester.tap(find.byKey(const Key('library-nav-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-nav-scripts')));
    await tester.pumpAndSettle();
    expect(find.text('脚本管理'), findsOneWidget);
    expect(find.text('ops/health'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in [
    const Size(1440, 900),
    const Size(1024, 768),
    const Size(800, 600),
    const Size(390, 844),
  ]) {
    testWidgets(
      'workbench sections fit ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = Repository(Directory.systemTemp, Uint8List(32));
        repo.hosts.add(
          Host(
            id: 'keyed',
            name: 'Key host',
            address: 'key.example',
            username: 'deploy',
          ),
        );
        repo.credentials['keyed'] = const Credential(
          privateKey: 'test-private-key-value',
        );
        repo.snippets['ops/health'] = 'uptime';
        await tester.pumpWidget(
          localizedTestApp(home: Workbench(repository: repo)),
        );
        await navigate(tester, '主机');
        expect(find.text('Key host'), findsWidgets);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final width in [1280.0, 390.0]) {
    testWidgets(
      'sync form fits width $width with no hidden password migration field',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = Repository(Directory.systemTemp, Uint8List(32));
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(body: SyncDialog(repository: repo)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'HTTPS 文件地址'), findsOneWidget);
        expect(find.widgetWithText(TextField, '远端新主密码（通常留空）'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
    testWidgets('workbench opens and host editor fits width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await navigate(tester, '主机');
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '新建主机').first);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '地址'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    });
  }
}
