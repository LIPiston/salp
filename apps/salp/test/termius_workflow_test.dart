import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/dialogs.dart';
import 'package:salp/ui/quick_switch.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'support/localized_app.dart';

Future<Repository> setup(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final directory = Directory.systemTemp.createTempSync('salp-termius-test-');
  addTearDown(() => directory.deleteSync(recursive: true));
  final repo = Repository(directory, Uint8List(32));
  repo.hosts.addAll([
    Host(id: 'z', name: 'Zulu', address: 'a.example', username: 'dev'),
    Host(id: 'a', name: 'Alpha', address: 'z.example', username: 'dev'),
    Host(
      id: 'rdp',
      name: 'Desktop',
      address: 'desktop.example',
      protocol: Protocol.rdp,
    ),
  ]);
  await tester.pumpWidget(SalpRepositoryApp(repository: repo));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('host inspector opens explicitly and can close', (tester) async {
    await setup(tester);
    final overview = find.byKey(const Key('host-overview'));
    final fullWidth = tester.getSize(overview).width;
    await tester.tap(find.byKey(const Key('host-card-a')));
    await tester.pumpAndSettle();
    expect(tester.getSize(overview).width, fullWidth);
    expect(find.byKey(const Key('host-detail')), findsOneWidget);
    final dynamic workbench = tester.state(find.byType(Workbench));
    expect(workbench.tabs, isEmpty);
    await tester.tap(find.byKey(const Key('host-detail-back')));
    await tester.pumpAndSettle();
    expect(tester.getSize(overview).width, fullWidth);
    expect(find.byKey(const Key('host-detail')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('list mode and sorting preserve the host filter across pages', (
    tester,
  ) async {
    await setup(tester);
    await tester.enterText(
      find.byKey(const Key('host-overview-search')),
      'dev',
    );
    await tester.tap(find.byKey(const Key('host-view-list')));
    await tester.pumpAndSettle();
    final alpha = find.byKey(const Key('host-card-a'));
    final zulu = find.byKey(const Key('host-card-z'));
    expect(tester.getTopLeft(alpha).dy, lessThan(tester.getTopLeft(zulu).dy));
    expect(find.byKey(const Key('host-card-rdp')), findsNothing);
    await tester.tap(find.byKey(const Key('host-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-sort-address')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(zulu).dy, lessThan(tester.getTopLeft(alpha).dy));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(zulu).dy, lessThan(tester.getTopLeft(alpha).dy));
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(zulu).dy, lessThan(tester.getTopLeft(alpha).dy));
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('host-overview-search')))
          .controller!
          .text,
      'dev',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('host search opens an SSH draft, never a connection on typing', (
    tester,
  ) async {
    final repo = await setup(tester);
    final search = find.byKey(const Key('host-overview-search'));
    await tester.enterText(search, 'ssh -p 2200 deploy@new.example');
    await tester.pumpAndSettle();
    final dynamic workbench = tester.state(find.byType(Workbench));
    expect(workbench.tabs, isEmpty);
    expect(repo.hosts.length, 3);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    for (final entry in {
      '地址': 'new.example',
      '用户名': 'deploy',
      '端口': '2200',
    }.entries) {
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, entry.key))
            .controller!
            .text,
        entry.value,
      );
    }
    expect(workbench.tabs, isEmpty);
    expect(repo.hosts.length, 3);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'grouped quick switch wraps and keeps the keyboard result visible',
    (tester) async {
      await tester.pumpWidget(
        localizedTestApp(
          home: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showDialog<QuickSwitchItem>(
                  context: context,
                  builder: (_) => QuickSwitchDialog(
                    items: [
                      for (var i = 0; i < 40; i++)
                        QuickSwitchItem(
                          title: 'Host $i',
                          subtitle: 'dev@host-$i',
                          group: 'Group ${i ~/ 5}',
                          icon: Icons.dns,
                          onActivate: () {},
                        ),
                    ],
                  ),
                ),
                child: const Text('Open'),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      final last = find.byKey(const Key('quick-switch-result-39'));
      expect(last.hitTestable(), findsOneWidget);
      final list = find.byType(ListView);
      expect(
        tester.getBottomLeft(last).dy,
        lessThanOrEqualTo(tester.getBottomLeft(list).dy),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('quick-switch-result-0')).hitTestable(),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        'host-39',
      );
      await tester.pumpAndSettle();
      expect(find.text('Group 7'), findsOneWidget);
      expect(find.text('Group 0'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'SFTP entry filters compatible hosts and cancellation opens nothing',
    (tester) async {
      await setup(tester);
      expect(find.byKey(const Key('sftp-open-button')), findsNothing);
      (tester.state(find.byType(Workbench)) as dynamic).chooseFilesHost();
      await tester.pumpAndSettle();
      final picker = tester.widget<QuickSwitchDialog>(
        find.byType(QuickSwitchDialog),
      );
      expect(
        picker.items.map((item) => item.title),
        containsAll(['Alpha', 'Zulu']),
      );
      expect(
        picker.items.map((item) => item.title),
        isNot(contains('Desktop')),
      );
      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        'z.example',
      );
      await tester.pumpAndSettle();
      expect(find.text('Alpha'), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(QuickSwitchDialog),
          matching: find.text('Zulu'),
        ),
        findsNothing,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      expect(workbench.tabs, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Ctrl K navigates resources but stays a shell key in a terminal',
    (tester) async {
      await setup(tester);
      await ctrl(tester, LogicalKeyboardKey.keyK);
      expect(find.byType(QuickSwitchDialog), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('quick-switch-search')),
        '已知主机',
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-overview')), findsNothing);
      final dynamic workbench = tester.state(find.byType(Workbench));
      workbench.local();
      await tester.pumpAndSettle();
      final view = tester.widget<TerminalView>(find.byType(TerminalView));
      final sent = <String>[];
      view.terminal.onOutput = sent.add;
      view.focusNode!.requestFocus();
      await tester.pump();
      await ctrl(tester, LogicalKeyboardKey.keyK);
      expect(find.byType(QuickSwitchDialog), findsNothing);
      expect(sent, contains('\x0b'));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
