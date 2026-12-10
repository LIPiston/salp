import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/sftp_view.dart';
import 'package:salp/l10n/localization.dart';

SftpName entry(
  String name, {
  int size = 0,
  int mode = 0x8000,
  int modified = 0,
}) => SftpName(
  filename: name,
  longname: name,
  attr: SftpFileAttrs(
    size: size,
    mode: SftpFileMode.value(mode),
    modifyTime: modified,
  ),
);

Future<SftpSession> mount(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final files = SftpSession(
    Host(id: 'files', name: 'Files', address: 'example.test', username: 'user'),
    local: LocalBrowser()..initialized = true,
  );
  files.entries = [
    entry('logs', mode: 0x4000),
    entry('beta.txt', size: 4096),
    entry('alpha.txt', size: 1024),
    entry('.hidden', size: 1),
  ];
  addTearDown(files.dispose);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: salpLocalizationDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: salpTheme(),
      home: Scaffold(body: SftpView(session: files)),
    ),
  );
  return files;
}

void main() {
  setUpAll(() => LocaleController.synchronize('zh'));
  testWidgets(
    'remote checkbox selection is immediate before a listing refresh',
    (tester) async {
      final files = await mount(tester);
      final row = find.byKey(const ValueKey('sftp-entry-YWxwaGEudHh0'));
      await tester.tap(
        find.descendant(of: row, matching: find.byType(Checkbox)),
      );
      await tester.pump();
      expect(files.browser.selected, contains('YWxwaGEudHh0'));
      files.entries = [entry('alpha.txt', size: 200), entry('other.txt')];
      files.setLocked(false);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'sorting remains directory-first and hidden filtering clears hidden selection',
    (tester) async {
      await mount(tester);
      await tester.tap(find.byTooltip('浏览选项'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<String>, '按大小排序'),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('logs')).dy,
        lessThan(tester.getTopLeft(find.text('.hidden')).dy),
      );
      expect(
        tester.getTopLeft(find.text('alpha.txt')).dy,
        lessThan(tester.getTopLeft(find.text('beta.txt')).dy),
      );
      await tester.tap(find.byTooltip('浏览选项'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<String>, '降序排列'),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('logs')).dy,
        lessThan(tester.getTopLeft(find.text('beta.txt')).dy),
      );
      expect(
        tester.getTopLeft(find.text('beta.txt')).dy,
        lessThan(tester.getTopLeft(find.text('alpha.txt')).dy),
      );
      await tester.tap(find.byType(Checkbox).last);
      await tester.pump();
      await tester.tap(find.byTooltip('浏览选项'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<String>, '显示隐藏文件'),
      );
      await tester.pumpAndSettle();
      expect(find.text('.hidden'), findsNothing);
      expect(
        tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .any((c) => c.value == true),
        isFalse,
      );
    },
  );

  testWidgets(
    'refresh remaps selected bytes to current entries and drops vanished files',
    (tester) async {
      final files = await mount(tester);
      final row = find.byKey(const ValueKey('sftp-entry-YWxwaGEudHh0'));
      await tester.tap(
        find.descendant(of: row, matching: find.byType(Checkbox)),
      );
      await tester.pump();
      files.entries = [entry('alpha.txt', size: 200), entry('other.txt')];
      files.setLocked(false);
      await tester.pump();
      expect(
        tester
            .widget<Checkbox>(
              find.descendant(of: row, matching: find.byType(Checkbox)),
            )
            .value,
        isTrue,
      );
      files.entries = [entry('other.txt')];
      files.setLocked(false);
      await tester.pump();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      expect(find.textContaining('已选'), findsNothing);
    },
  );

  testWidgets(
    'filter narrows current directory and removes invisible selections',
    (tester) async {
      await mount(tester);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pump();
      expect(find.byKey(const Key('sftp-filter')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('sftp-filter')), 'ALPHA');
      await tester.pumpAndSettle();
      expect(find.text('alpha.txt'), findsOneWidget);
      expect(find.text('beta.txt'), findsNothing);
      expect(find.text('logs'), findsNothing);
      expect(
        tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .every((c) => c.value != true),
        isTrue,
      );
      await tester.tap(find.byTooltip('清空筛选'));
      await tester.pumpAndSettle();
      expect(find.text('beta.txt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('completed transfer cleanup keeps failed and running jobs', (
    tester,
  ) async {
    final files = await mount(tester);
    final completed = TransferJob('done.txt', true, (_) async {})
      ..state = TransferState.complete;
    final failed = TransferJob('retry.txt', false, (_) async {})
      ..state = TransferState.failed;
    final running = TransferJob('active.txt', false, (_) async {})
      ..state = TransferState.running;
    files.jobs.addAll([completed, failed, running]);
    files.setLocked(false);
    await tester.pump();
    expect(find.byTooltip('清除已完成记录'), findsOneWidget);
    await tester.tap(find.byTooltip('清除已完成记录'));
    await tester.pump();
    expect(files.jobs, [failed, running]);
    expect(running.cancelled, isFalse);
    expect(find.byTooltip('重试'), findsOneWidget);
    expect(find.byTooltip('取消'), findsOneWidget);
  });
}
