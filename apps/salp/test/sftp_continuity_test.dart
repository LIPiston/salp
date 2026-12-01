import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/ui/host_library.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_ux_test.dart' show setup;
import 'sftp_browser_widget_test.dart' show entry;

void seedEmptyLocal(SftpSession files) {
  files.local
    ..setLocked(true)
    ..setLocked(false)
    ..initialized = true
    ..path = null
    ..entries = []
    ..error = null
    ..loading = false
    ..selectionPath = null;
  files.local
    ..selected.clear()
    ..focused = null
    ..revision = files.local.revision + 1;
}

Future<SftpSession> openFiles(WidgetTester tester) async {
  final repo = await setup(tester);
  repo.credentials[repo.hosts.first.id] = const Credential(
    privateKey: 'invalid fixture key',
  );
  final dynamic workbench = tester.state(find.byType(Workbench));
  workbench.files(repo.hosts.first);
  await tester.pumpAndSettle();
  final files = workbench.tabs.first.files as SftpSession;
  seedEmptyLocal(files);
  files.entries = [
    entry('alpha.txt', size: 10),
    entry('beta.txt', size: 100),
    entry('.hidden.txt', size: 1),
  ];
  files.setLocked(false);
  await tester.pumpAndSettle();
  return files;
}

Future<void> option(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('浏览选项'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'hidden file page retains queue preference and drops removed selections',
    (tester) async {
      final files = await openFiles(tester);
      files.jobs.add(
        TransferJob('done.txt', false, (_) async {})
          ..state = TransferState.complete,
      );
      files.setLocked(false);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.tap(find.byTooltip('收起传输队列'));
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      workbench.openLibrary(LibrarySection.hosts);
      await tester.pumpAndSettle();
      files.entries = [entry('new.txt')];
      files.setLocked(false);
      await tester.tap(find.byKey(const Key('session-tab-0')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('展开传输队列'), findsOneWidget);
      expect(find.byKey(const Key('sftp-transfer-list')), findsNothing);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('two file sessions retain independent browsing preferences', (
    tester,
  ) async {
    final first = await openFiles(tester);
    await tester.enterText(find.byKey(const Key('sftp-filter')), 'beta');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    final dynamic workbench = tester.state(find.byType(Workbench));
    workbench.files(first.host);
    await tester.pumpAndSettle();
    final second = workbench.tabs.last.files as SftpSession;
    seedEmptyLocal(second);
    second.entries = [entry('second.txt')];
    second.setLocked(false);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('sftp-filter')))
          .controller!
          .text,
      isEmpty,
    );
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    await tester.tap(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    expect(find.text('beta.txt'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'lock clears a still-mounted file page without restoring stale state',
    (tester) async {
      final files = await openFiles(tester);
      await tester.enterText(find.byKey(const Key('sftp-filter')), 'beta');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      files.setLocked(true);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('sftp-filter')))
            .controller!
            .text,
        isEmpty,
      );
      files.setLocked(false);
      await tester.pumpAndSettle();
      expect(
        tester.widgetList<Checkbox>(find.byType(Checkbox)).any((c) => c.value!),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final destination in ['overview', 'settings', 'terminal']) {
    testWidgets('$destination preserves file filter, sort and selection', (
      tester,
    ) async {
      await openFiles(tester);
      await option(tester, '按大小排序');
      await option(tester, '降序排列');
      await option(tester, '显示隐藏文件');
      await tester.enterText(find.byKey(const Key('sftp-filter')), '.txt');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      switch (destination) {
        case 'overview':
          workbench.openLibrary(LibrarySection.hosts);
        case 'settings':
          workbench.settings();
        case 'terminal':
          workbench.local();
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session-tab-0')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('sftp-filter')))
            .controller!
            .text,
        '.txt',
      );
      expect(find.text('.hidden.txt'), findsNothing);
      expect(
        tester.getTopLeft(find.text('beta.txt')).dy,
        lessThan(tester.getTopLeft(find.text('alpha.txt')).dy),
      );
      expect(
        tester.widget<Checkbox>(find.byType(Checkbox).first).value,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('switching tabs restores file list scroll position', (
    tester,
  ) async {
    final files = await openFiles(tester);
    files.entries = [
      for (var i = 0; i < 100; i++)
        entry('file-${i.toString().padLeft(3, '0')}.txt'),
    ];
    files.setLocked(false);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('sftp-file-list')),
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    final scroll = find.descendant(
      of: find.byKey(const Key('sftp-file-list')),
      matching: find.byType(Scrollable),
    );
    final previous = tester.state<ScrollableState>(scroll).position.pixels;
    expect(previous, greaterThan(500));
    final dynamic workbench = tester.state(find.byType(Workbench));
    workbench.openLibrary(LibrarySection.hosts);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('session-tab-0')));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scroll).position.pixels,
      closeTo(previous, 1),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'lock clears filter and selection even while file page is hidden',
    (tester) async {
      final files = await openFiles(tester);
      await tester.enterText(find.byKey(const Key('sftp-filter')), 'beta');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      final dynamic workbench = tester.state(find.byType(Workbench));
      workbench.openLibrary(LibrarySection.hosts);
      await tester.pumpAndSettle();
      files.setLocked(true);
      files.setLocked(false);
      await tester.tap(find.byKey(const Key('session-tab-0')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('sftp-filter')))
            .controller!
            .text,
        isEmpty,
      );
      expect(
        tester.widgetList<Checkbox>(find.byType(Checkbox)).any((c) => c.value!),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
