import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/workspace.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/split_pane.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_ux_test.dart' show setup;

void main() {
  test(
    'recursive split pruning preserves siblings, ratios, focus and zoom',
    () {
      final a = Object(), b = Object(), c = Object(), d = Object();
      final group = SessionWorkspace('layout', a)..attach(b);
      (group.root as WorkspaceSplit).ratio = .65;
      group.focus(b);
      group.attach(c, axis: Axis.vertical);
      group.focus(c);
      group.attach(d);
      group.toggleZoom();
      expect(group.panes, [a, b, c, d]);
      expect(group.zoomed, c);
      group.remove(b);
      expect(group.panes, [a, c, d]);
      expect(group.focused, c);
      expect((group.root as WorkspaceSplit).ratio, .65);
      final replacement = Object();
      group.replace(c, replacement);
      expect(group.zoomed, replacement);
      group.remove(replacement);
      expect(group.panes, [a, d]);
      expect(group.zoomed, isNull);
      group.remove(a);
      expect(group.first, d);
      expect(group.divided, isFalse);
      expect(() => group.remove(d), throwsStateError);
    },
  );

  test(
    'layout JSON round trip preserves structure and rejects invalid ratios',
    () {
      final group = SessionWorkspace('saved', 'a')..attach('b');
      group.focus('b');
      group.attach('c', axis: Axis.vertical);
      group.ratio = .7;
      group.toggleZoom();
      final data = jsonDecode(
        jsonEncode(group.toJson((p) => {'id': p})),
      ) as Map<String, dynamic>;
      final restored = SessionWorkspace.fromJson<String>(
        data,
        (p) => p['id'] as String,
      );
      expect(restored.panes, ['a', 'b', 'c']);
      expect(restored.focused, 'b');
      expect(restored.zoomed, 'b');
      expect(restored.axis, Axis.vertical);
      expect(restored.ratio, .7);
      (data['root'] as Map)['ratio'] = -1;
      expect(
        () => SessionWorkspace.fromJson<String>(data, (p) => p['id'] as String),
        throwsFormatException,
      );
    },
  );

  testWidgets('recursive workbench splits zoom, narrow navigation and close', (
    tester,
  ) async {
    final repo = await setup(tester);
    final dynamic state = tester.state(find.byType(Workbench));
    for (var i = 0; i < 4; i++) {
      state.openSessionForTesting(terminal: repo.hosts[i % 2]);
    }
    final panes = List<dynamic>.of(state.tabs);
    state.mergeWorkspace(panes[0]);
    state.mergeWorkspace(panes[1]);
    state.focusPane(panes[1]);
    state.mergeWorkspace(panes[2]);
    await tester.pumpAndSettle();
    expect(find.byType(SplitPane), findsNWidgets(3));
    expect(find.byType(TerminalView), findsNWidgets(4));
    // Exercise the real toolbar entry, including focused nested panes.
    await tester.tap(find.byTooltip('会话工具').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('最大化窗格'));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsOneWidget);
    state.togglePaneZoom(state.currentTab);
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsNWidgets(4));
    tester.view.physicalSize = const Size(600, 700);
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsOneWidget);
    state.selectTab(panes[2]);
    await tester.pumpAndSettle();
    expect(state.currentTab, same(panes[2]));
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    await state.close(state.tabs.indexOf(panes[1]));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsNWidgets(3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'saved layouts survive reload and restore only disconnected panes',
    (tester) async {
      final repo = await setup(tester);
      dynamic state = tester.state(find.byType(Workbench));
      state.openSessionForTesting(terminal: repo.hosts.first);
      state.openSessionForTesting(files: repo.hosts.last);
      state.mergeWorkspace(state.tabs.first);
      state.togglePaneZoom(state.tabs.first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workspace-layout-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存当前布局'));
      await tester.pumpAndSettle();
      // Disk operations complete outside the widget test's fake clock.
      for (var i = 0; i < 100 && repo.workspaceLayouts.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(repo.workspaceLayouts, hasLength(1));
      expect(repo.syncEntries().containsKey('workspaceLayouts'), isFalse);
      await tester.pumpWidget(const SizedBox());
      final reloaded = Repository(repo.directory, repo.key);
      await tester.runAsync(reloaded.load);
      expect(reloaded.workspaceLayouts, hasLength(1));
      await tester.pumpWidget(SalpRepositoryApp(repository: reloaded));
      await tester.pumpAndSettle();
      state = tester.state(find.byType(Workbench));
      expect(state.tabs, isEmpty);
      await tester.tap(find.byKey(const Key('workspace-layout-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复已保存布局'));
      await tester.pumpAndSettle();
      expect(state.tabs.length, 2);
      expect(state.workspaces.length, 1);
      expect(state.workspaces.single.zoomed, isNotNull);
      expect(find.text('布局已恢复 · 未连接'), findsOneWidget);
      for (final dynamic tab in state.tabs) {
        expect(tab.connected, isFalse);
        expect(tab.restoredPane, isNotNull);
      }
      expect(state.autoReconnectTimerCountForTesting, 0);
      state.togglePaneZoom(state.currentTab);
      await tester.pumpAndSettle();
      expect(find.text('布局已恢复 · 未连接'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final mode in AppearanceThemeMode.values.where(
    (m) => m != AppearanceThemeMode.system,
  )) {
    testWidgets(
      'disconnected layouts handle long labels and missing hosts in $mode',
      (tester) async {
        final repo = await setup(tester);
        repo.appearance.value = repo.appearance.value.copyWith(themeMode: mode);
        final title = List.filled(20, 'Long label 很长的窗格名称').join();
        repo.workspaceLayouts = [
          SessionWorkspace('missing', title).toJson(
            (p) => {'kind': 'terminal', 'host': 'deleted-host', 'title': p},
          ),
        ];
        tester.view.physicalSize = const Size(390, 844);
        final dynamic state = tester.state(find.byType(Workbench));
        state.restoreWorkspaceLayouts();
        await tester.pumpAndSettle();
        expect(find.text('布局已恢复 · 未连接'), findsOneWidget);
        final connect = tester.widget<TextButton>(
          find.widgetWithText(TextButton, '新建连接').last,
        );
        expect(connect.onPressed, isNull);
        expect(state.autoReconnectTimerCountForTesting, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'invalid saved layout restores atomically without losing open sessions',
    (tester) async {
      final repo = await setup(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      state.openSessionForTesting(terminal: repo.hosts.first);
      final existing = state.tabs.single;
      final valid = SessionWorkspace(
        'valid',
        'fixture',
      ).toJson((p) => {'kind': 'local', 'title': p});
      repo.workspaceLayouts = [
        valid,
        {'id': 'broken', 'root': {}},
      ];
      state.restoreWorkspaceLayouts();
      await tester.pumpAndSettle();
      expect(state.tabs.single, same(existing));
      expect(state.workspaces.length, 1);
      expect(find.text('无法保存或恢复工作区布局'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
