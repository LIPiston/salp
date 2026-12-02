import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'support/localized_app.dart';

Future<Repository> pumpWorkbench(
  WidgetTester tester, {
  Size size = const Size(1280, 844),
  Repository? repository,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repo = repository ?? Repository(Directory.systemTemp, Uint8List(32));
  await tester.pumpWidget(
    localizedTestApp(home: Workbench(repository: repo)),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('host library is the root and home navigation is gone', (
    tester,
  ) async {
    await pumpWorkbench(tester);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(find.byKey(const Key('library-tab')), findsOneWidget);
    expect(find.byKey(const Key('home-tab')), findsNothing);
    expect(find.byKey(const Key('home-page')), findsNothing);
    expect(find.text('主页'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings and lock are adjacent icon-only toolbar controls', (
    tester,
  ) async {
    await pumpWorkbench(tester);
    final settings = find.byKey(const Key('settings-open-button'));
    final lock = find.byKey(const Key('lock-open-button'));
    expect(settings, findsOneWidget);
    expect(lock, findsOneWidget);
    expect(find.byTooltip('设置'), findsOneWidget);
    expect(find.byTooltip('未设置主密码，无法锁定'), findsOneWidget);
    expect(
      find.descendant(of: settings, matching: find.byType(Text)),
      findsNothing,
    );
    expect(find.descendant(of: lock, matching: find.byType(Text)), findsNothing);
    final settingsBox = tester.getRect(settings);
    final lockBox = tester.getRect(lock);
    expect(lockBox.center.dy, settingsBox.center.dy);
    expect(lockBox.left - settingsBox.right, lessThanOrEqualTo(8));
    expect(
      find.ancestor(
        of: settings,
        matching: find.byKey(const Key('session-tab-strip')),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('lock tooltip stays available when locking is unavailable', (
    tester,
  ) async {
    final repo = await pumpWorkbench(tester);
    expect(repo.masterPassword, isNull);
    expect(find.byTooltip('未设置主密码，无法锁定'), findsOneWidget);
    final epoch = repo.epoch;
    await tester.tap(find.byKey(const Key('lock-open-button')));
    await tester.pump();
    expect(repo.locked, false);
    expect(repo.epoch, epoch);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('lock toolbar control locks when a master password exists', (
    tester,
  ) async {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.masterPassword = (await tester.runAsync(
      () => MasterPassword.create('toolbar-password'),
    ))!;
    await pumpWorkbench(tester, repository: repo);
    expect(find.byTooltip('锁定'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lock-open-button')));
    await tester.pumpAndSettle();
    expect(repo.locked, true);
    expect(find.text('salp 已锁定'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('library rail no longer duplicates settings and lock', (
    tester,
  ) async {
    await pumpWorkbench(tester);
    expect(find.byKey(const Key('library-nav')), findsOneWidget);
    expect(find.byKey(const Key('library-nav-settings')), findsNothing);
    expect(find.byKey(const Key('library-nav-lock')), findsNothing);
    expect(find.byKey(const Key('settings-open-button')), findsOneWidget);
    expect(find.byKey(const Key('lock-open-button')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('new connection menu keeps local, serial and quick switch', (
    tester,
  ) async {
    await pumpWorkbench(tester);
    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-connection-target')), findsOneWidget);
    expect(find.byKey(const Key('new-connection-local')), findsOneWidget);
    expect(find.byKey(const Key('new-connection-serial')), findsOneWidget);
    expect(
      find.byKey(const Key('new-connection-quick-switch')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('new-connection-local')));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalView), findsOneWidget);
    expect(find.byKey(const Key('home-page')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('new connection target opens an unsaved draft, not a session', (
    tester,
  ) async {
    final repo = await pumpWorkbench(tester);
    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-connection-target')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('new-connection-target-field')),
      'deploy@example.com:2200',
    );
    await tester.tap(find.byKey(const Key('new-connection-target-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-editor-name')), findsOneWidget);
    expect(repo.hosts, isEmpty);
    final dynamic state = tester.state(find.byType(Workbench));
    expect(state.tabs, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ambiguous target text stays in the dialog', (tester) async {
    final repo = await pumpWorkbench(tester);
    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-connection-target')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('new-connection-target-field')),
      'ssh://example.com',
    );
    await tester.tap(find.byKey(const Key('new-connection-target-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-connection-target-error')), findsOneWidget);
    expect(find.byKey(const Key('host-editor-name')), findsNothing);
    expect(repo.hosts, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
