import 'workspace_navigation.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/quick_switch.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

Future<Repository> setup(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final directory = Directory.systemTemp.createTempSync('salp-daily-ux-');
  addTearDown(() => directory.deleteSync(recursive: true));
  final repo = Repository(directory, Uint8List(32));
  repo.hosts.addAll([
    Host(
      id: 'build',
      name: '构建服务器',
      address: 'build.test',
      username: 'deploy',
      group: '生产',
    ),
    Host(id: 'docs', name: '文档服务器', address: 'docs.test', group: '测试'),
  ]);
  await tester.pumpWidget(SalpRepositoryApp(repository: repo));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> chord(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = true,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('resizing keeps the current search result in view', (
    tester,
  ) async {
    await setup(tester);
    await openLocal(tester);
    var view = tester.widget<TerminalView>(find.byType(TerminalView));
    for (var i = 0; i < 150; i++) {
      view.terminal.write(
        '${i == 75 ? 'TARGET' : 'line $i'} ${'long output ' * 7}\r\n',
      );
    }
    await chord(tester, LogicalKeyboardKey.keyF);
    await tester.enterText(
      find.byKey(const Key('terminal-search-input')),
      'TARGET',
    );
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    view = tester.widget<TerminalView>(find.byType(TerminalView));
    final render = (view.key! as GlobalKey<TerminalViewState>)
        .currentState!
        .renderTerminal;
    final y = render.getOffset(view.controller!.selection!.begin).dy;
    expect(y, inInclusiveRange(0, render.size.height));
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'search and terminal tools fit a narrow split with the library hidden',
    (tester) async {
      final repo = await setup(tester);
      tester.view.physicalSize = const Size(760, 700);
      repo.credentials[repo.hosts.first.id] = const Credential(
        privateKey: 'invalid fixture key',
      );
      final dynamic state = tester.state(find.byType(Workbench));
      await state.terminal(repo.hosts.first);
      await state.terminal(repo.hosts.first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-nav')), findsNothing);
      await tester.tap(find.byTooltip('切换分屏'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SimpleDialogOption).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('查找终端（Ctrl+Shift+F）').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('workspace keys cycle tabs and do not operate behind a dialog', (
    tester,
  ) async {
    await setup(tester);
    for (var i = 0; i < 2; i++) {
      await openLocal(tester);
    }
    final dynamic state = tester.state(find.byType(Workbench));
    await chord(tester, LogicalKeyboardKey.pageUp, shift: false);
    expect(state.active, 0);
    await chord(tester, LogicalKeyboardKey.keyK);
    await chord(tester, LogicalKeyboardKey.pageDown, shift: false);
    expect(state.active, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-switch-search')), findsNothing);
    expect(state.active, 1);
    expect(state.tabs.length, 2);
    await tester.pumpWidget(const SizedBox());
  });

  for (final interrupt in ['lock', 'close']) {
    testWidgets('$interrupt during reconnect cannot open a replacement', (
      tester,
    ) async {
      final repo = await setup(tester);
      repo.credentials[repo.hosts.first.id] = const Credential(
        privateKey: 'invalid fixture key',
      );
      final dynamic state = tester.state(find.byType(Workbench));
      await state.terminal(repo.hosts.first);
      await tester.pumpAndSettle();
      final oldTab = state.tabs.first;
      final Future<void> reconnect = state.reconnect(oldTab);
      if (interrupt == 'lock') {
        state.lock(manual: false, osEvent: true);
      } else {
        await state.close(0);
      }
      await reconnect;
      await tester.pumpAndSettle();
      expect(oldTab.terminal.closed, isTrue);
      if (interrupt == 'lock') {
        expect(state.tabs.single, same(oldTab));
        expect(repo.locked, isTrue);
      } else {
        expect(state.tabs, isEmpty);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('closing a tab preserves the remaining split pair', (
    tester,
  ) async {
    await setup(tester);
    for (var i = 0; i < 3; i++) {
      await openLocal(tester);
    }
    final dynamic state = tester.state(find.byType(Workbench));
    await tester.tap(find.byKey(const Key('session-tab-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换分屏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SimpleDialogOption).at(1));
    await tester.pumpAndSettle();
    final before = tester
        .widgetList<TerminalView>(find.byType(TerminalView))
        .map((v) => v.terminal)
        .toList();
    await state.close(0);
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<TerminalView>(find.byType(TerminalView))
          .map((v) => v.terminal),
      before,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('search updates with output and preserves shell control keys', (
    tester,
  ) async {
    await setup(tester);
    await openLocal(tester);
    final terminal = tester
        .widget<TerminalView>(find.byType(TerminalView))
        .terminal;
    terminal.write('line needle\r\n');
    final output = <String>[];
    terminal.onOutput = output.add;
    await chord(tester, LogicalKeyboardKey.keyF);
    await tester.enterText(
      find.byKey(const Key('terminal-search-input')),
      'needle',
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
    terminal.write('next needle\r\n');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(output, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.keyC, shift: false);
    expect(output, ['\x03']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('footer follows connection status without changing tabs', (
    tester,
  ) async {
    await setup(tester);
    await openLocal(tester);
    final dynamic state = tester.state(find.byType(Workbench));
    state.tabs.first.terminal.status = '已断开';
    state.tabs.first.terminal.connected = false;
    state.tabs.first.terminal.notifyListeners();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('status-bar')),
        matching: find.textContaining('已断开'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('closing an earlier tab preserves the selected session', (
    tester,
  ) async {
    await setup(tester);
    for (var i = 0; i < 3; i++) {
      await openLocal(tester);
    }
    await tester.tap(find.byKey(const Key('session-tab-1')));
    await tester.pumpAndSettle();
    final selected = tester
        .widget<TerminalView>(find.byType(TerminalView))
        .terminal;
    await tester.tap(find.byTooltip('关闭会话').first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      same(selected),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('overview combines search words and offers group reset', (
    tester,
  ) async {
    await setup(tester);
    await navigate(tester, '主机');
    await tester.enterText(
      find.byKey(const Key('host-overview-search')),
      'SSH deploy 生产',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-card-build')), findsOneWidget);
    expect(find.byKey(const Key('host-card-docs')), findsNothing);
    await tester.tap(find.byTooltip('清除主机搜索'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('host-group-测试')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-card-build')), findsNothing);
    expect(find.byKey(const Key('host-card-docs')), findsOneWidget);
    await tester.tap(find.byKey(const Key('host-group-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-card-build')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'quick switch keyboard opens an existing session without duplicates',
    (tester) async {
      await setup(tester);
      await openLocal(tester);
      final dynamic workbench = tester.state(find.byType(Workbench));
      final session = workbench.tabs.first.terminal;
      final output = <String>[];
      session.terminal.onOutput = output.add;
      await chord(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const Key('quick-switch-search')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        '本地终端',
      );
      await tester.pumpAndSettle();
      // The existing local session must outrank the "new local session"
      // action, even when Windows titles it PowerShell.
      final firstResult = find.byKey(const Key('quick-switch-result-0'));
      expect(firstResult, findsOneWidget);
      expect(
        find.descendant(
          of: firstResult,
          matching: find.text(workbench.tabs.first.title),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quick-switch-search')), findsNothing);
      expect(workbench.tabs.length, 1);
      expect(workbench.tabs.first.terminal, same(session));
      expect(output, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'serial sessions are not matched by the local terminal quick-switch keyword',
    (tester) async {
      await setup(tester);
      final dynamic workbench = tester.state(find.byType(Workbench));
      await tester.tap(find.byKey(const Key('new-connection-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new-connection-serial')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '设备路径'),
        'salp-serial-fixture',
      );
      await tester.tap(find.text('打开串口'));
      await tester.pumpAndSettle();
      expect((workbench.tabs as List).length, 1);
      final serialTitle = workbench.tabs.first.title as String;

      await chord(tester, LogicalKeyboardKey.keyK);
      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        '本地终端',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(QuickSwitchDialog),
          matching: find.text(serialTitle),
        ),
        findsNothing,
        reason: 'a serial device is not a local shell and has no local alias',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'quick switch keeps host keywords scoped to plain terminal sessions',
    (tester) async {
      final repo = await setup(tester);
      repo.hosts.addAll([
        Host(
          id: 'files-fixture',
          name: 'Files host',
          address: '127.0.0.1',
          port: 1,
          username: 'files',
        ),
        Host(
          id: 'terminal-fixture',
          name: 'Terminal host',
          address: '127.0.0.2',
          port: 1,
          username: 'term',
        ),
      ]);
      final dynamic workbench = tester.state(find.byType(Workbench));
      // Keep the tab metadata real but do not dial the fixtures: a real SSH
      // connect would leave its timeout pending in the fake test zone.
      workbench.openSessionForTesting(
        files: repo.hosts[repo.hosts.length - 2],
        terminal: repo.hosts.last,
      );
      await tester.pump();
      expect((workbench.tabs as List).length, 2);
      final filesTitle = workbench.tabs.first.title as String;
      final terminalTitle = workbench.tabs.last.title as String;

      await chord(tester, LogicalKeyboardKey.keyK);
      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        '127.0.0.1',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(QuickSwitchDialog),
          matching: find.text(filesTitle),
        ),
        findsNothing,
        reason: 'the SFTP tab keeps its pre-existing empty keyword set',
      );

      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        '127.0.0.2',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(QuickSwitchDialog),
          matching: find.text(terminalTitle),
        ),
        findsNWidgets(2),
        reason: 'the host entry and the plain terminal tab both match by host',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('terminal search navigates output without sending input', (
    tester,
  ) async {
    await setup(tester);
    await openLocal(tester);
    final terminal = tester
        .widget<TerminalView>(find.byType(TerminalView))
        .terminal;
    terminal.write('first NEEDLE\r\nsecond needle\r\n');
    final output = <String>[];
    terminal.onOutput = output.add;
    await chord(tester, LogicalKeyboardKey.keyF);
    expect(find.byKey(const Key('terminal-search-input')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('terminal-search-input')),
      'needle',
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('terminal-search-input')), findsNothing);
    expect(output, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reconnect replaces the failed session in place', (tester) async {
    final repo = await setup(tester);
    repo.credentials[repo.hosts.first.id] = const Credential(
      privateKey: 'invalid fixture key',
    );
    final dynamic workbench = tester.state(find.byType(Workbench));
    await workbench.terminal(repo.hosts.first);
    await tester.pumpAndSettle();
    final previous = workbench.tabs.first.terminal;
    previous.terminal.write('keep this output\r\n');
    previous.terminal.write('\x1b[?2004h');
    await tester.pumpAndSettle();
    expect(previous.connected, isFalse);
    await tester.tap(find.text('重新连接').first);
    await tester.pumpAndSettle();
    expect(workbench.tabs.length, 1);
    expect(workbench.tabs.first.terminal, isNot(same(previous)));
    expect(previous.closed, isTrue);
    expect(
      workbench.tabs.first.terminal.terminal,
      isNot(same(previous.terminal)),
    );
    expect(workbench.tabs.first.terminal.terminal.bracketedPasteMode, isFalse);
    expect(
      workbench.tabs.first.terminal.terminal.buffer.getText(),
      contains('keep this output'),
    );
    expect(
      workbench.tabs.first.terminal.terminal.buffer.getText(),
      contains('keep this output\n── 重新连接'),
      reason: 'Unused rows at the bottom of the old screen are not history.',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
