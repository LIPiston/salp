import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'workspace_navigation.dart' show openLocal;
import 'daily_ssh_ux_test.dart' show setup;

Future<void> openPair(WidgetTester tester) async {
  await setup(tester);
  for (var i = 0; i < 2; i++) {
    await tester.tap(find.byTooltip('本地终端'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('切换分屏'));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(SimpleDialogOption).first);
  await tester.pumpAndSettle();
}

List<TerminalView> views(WidgetTester tester) =>
    tester.widgetList<TerminalView>(find.byType(TerminalView)).toList();

Future<void> focusSecond(WidgetTester tester) async {
  await tester.tap(find.byType(TerminalView).last);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('closing settings restores the previously focused split pane', (
    tester,
  ) async {
    await openPair(tester);
    await focusSecond(tester);
    final before = views(tester).map((v) => v.terminal).toList();
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();
    expect(views(tester).map((v) => v.terminal), before);
    expect(views(tester).last.focusNode!.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('clicking a pane header moves input focus to that pane', (
    tester,
  ) async {
    await openPair(tester);
    await tester.tap(find.byType(TerminalView).first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(views(tester).first.focusNode!.hasFocus, isTrue);
    await tester.tap(find.textContaining('本机 ·').last);
    await tester.pumpAndSettle();
    expect(views(tester).last.focusNode!.hasFocus, isTrue);
    expect(views(tester).first.focusNode!.hasFocus, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reconnecting the focused secondary keeps its tab selected', (
    tester,
  ) async {
    final repo = await setup(tester);
    repo.credentials[repo.hosts.first.id] = const Credential(
      privateKey: 'invalid fixture key',
    );
    final dynamic state = tester.state(find.byType(Workbench));
    await state.terminal(repo.hosts.first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('本地终端'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换分屏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SimpleDialogOption).first);
    await tester.pumpAndSettle();
    await focusSecond(tester);
    final old = state.tabs.first;
    await state.reconnect(old);
    await tester.pumpAndSettle();
    expect(state.tabs.first, isNot(same(old)));
    expect(views(tester), hasLength(2));
    final indicator = tester.widget<Container>(
      find.byKey(const Key('session-tab-indicator-0')),
    );
    expect(
      (indicator.decoration! as BoxDecoration).color,
      Theme.of(tester.element(find.byType(Workbench))).colorScheme.primary,
    );
    expect(views(tester).last.focusNode!.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pane focus updates tab selection and status without swapping', (
    tester,
  ) async {
    await openPair(tester);
    final dynamic state = tester.state(find.byType(Workbench));
    final before = views(tester).map((v) => v.terminal).toList();
    await focusSecond(tester);
    final indicator = tester.widget<Container>(
      find.byKey(const Key('session-tab-indicator-0')),
    );
    expect(
      (indicator.decoration! as BoxDecoration).color,
      Theme.of(tester.element(find.byType(Workbench))).colorScheme.primary,
    );
    final status = find.descendant(
      of: find.byKey(const Key('status-bar')),
      matching: find.text(
        '终端 · ${state.tabs.first.title} · ${state.tabs.first.status}',
      ),
    );
    expect(status, findsOneWidget);
    expect(views(tester).map((v) => v.terminal), before);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('selecting a visible tab keeps both pane positions and focus', (
    tester,
  ) async {
    await openPair(tester);
    final before = views(tester).map((v) => v.terminal).toList();
    await tester.tap(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    expect(views(tester).map((v) => v.terminal), before);
    expect(views(tester).last.focusNode!.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  for (final mode in ['resize', 'toggle']) {
    testWidgets('$mode retains the focused pane and its selection', (
      tester,
    ) async {
      await openPair(tester);
      final second = views(tester).last;
      second.terminal.write('SELECT ME\r\n');
      await focusSecond(tester);
      second.controller!.setSelection(
        second.terminal.buffer.createAnchor(0, 0),
        second.terminal.buffer.createAnchor(6, 0),
        mode: SelectionMode.line,
      );
      if (mode == 'resize') {
        tester.view.physicalSize = const Size(600, 700);
      } else {
        await tester.tap(find.byTooltip('切换分屏').last);
      }
      await tester.pumpAndSettle();
      expect(views(tester), hasLength(1));
      expect(views(tester).single.terminal, same(second.terminal));
      expect(views(tester).single.controller, same(second.controller));
      expect(views(tester).single.controller!.selection, isNotNull);
      expect(views(tester).single.focusNode!.hasFocus, isTrue);
      if (mode == 'resize') {
        tester.view.physicalSize = const Size(1440, 900);
        await tester.pumpAndSettle();
        expect(views(tester).last.terminal, same(second.terminal));
        expect(views(tester).last.focusNode!.hasFocus, isTrue);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'closing the primary split keeps the other pane over a third tab',
    (tester) async {
      await openPair(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      // The existing primary is tab 1; add a background candidate then restore it.
      await tester.tap(find.byTooltip('本地终端'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session-tab-1')));
      await tester.pumpAndSettle();
      final remaining = state.tabs.first.terminal.terminal;
      await state.close(1);
      await tester.pumpAndSettle();
      expect(views(tester), hasLength(1));
      expect(views(tester).single.terminal, same(remaining));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'local session labels remain unique after closing an earlier one',
    (tester) async {
      await openPair(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      expect(state.tabs.first.title, '本地终端 1');
      expect(state.tabs.last.title, '本地终端 2');
      await state.close(0);
      await tester.tap(find.byTooltip('本地终端'));
      await tester.pumpAndSettle();
      expect(state.tabs.first.title, '本地终端 2');
      expect(state.tabs.last.title, '本地终端 3');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
