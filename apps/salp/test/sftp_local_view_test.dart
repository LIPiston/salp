import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/sftp_view.dart';
import 'package:salp/l10n/localization.dart';

SftpSession localSession() {
  final local = LocalBrowser(initialDirectory: '/local')..initialized = true;
  local
    ..path = '/local'
    ..selectionPath = '/local'
    ..entries = [
      const LocalEntry(
        path: '/local/folder',
        name: 'folder',
        kind: LocalEntryKind.directory,
      ),
      LocalEntry(
        path: '/local/alpha.txt',
        name: 'alpha.txt',
        kind: LocalEntryKind.file,
        size: 1024,
        modified: DateTime(2026, 1, 2, 3, 4),
      ),
      const LocalEntry(
        path: '/local/link',
        name: 'link',
        kind: LocalEntryKind.link,
      ),
    ];
  return SftpSession(
    Host(id: 'host', name: 'Host', address: 'example.test', username: 'deploy'),
    local: local,
  );
}

Widget app(SftpSession session) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: salpTheme(),
  home: Scaffold(body: SftpView(session: session)),
);

Future<void> surface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(() => LocaleController.synchronize('zh'));
  testWidgets(
    'checkbox selection is immediate and survives a directory refresh',
    (tester) async {
      await surface(tester, const Size(1280, 800));
      final files = localSession();
      addTearDown(files.dispose);
      await tester.pumpWidget(app(files));
      final row = find.byKey(
        const ValueKey('sftp-local-entry-/local/alpha.txt'),
      );
      await tester.tap(
        find.descendant(of: row, matching: find.byType(Checkbox)),
      );
      await tester.pump();
      expect(files.local.selected, contains('/local/alpha.txt'));
      files.local.entries = List.of(files.local.entries);
      files.local.notifyListeners();
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'wide desktop shows both panes and narrow mode preserves each pane state',
    (tester) async {
      // The remote pane starts in SftpPhase.connecting and renders an
      // indeterminate CircularProgressIndicator. pumpAndSettle can never
      // return while that pane is on screen, so wide-layout steps pump a
      // single frame; narrow steps that hide the remote pane still settle.
      await surface(tester, const Size(1280, 800));
      final files = localSession();
      addTearDown(files.dispose);
      await tester.pumpWidget(app(files));
      await tester.pump();

      expect(find.byKey(const Key('sftp-local-file-list')), findsOneWidget);
      expect(find.byKey(const Key('sftp-local-pane-header')), findsOneWidget);
      expect(find.byKey(const Key('sftp-remote-pane-header')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sftp-local-pane-header')));
      await tester.pump();
      expect(find.byTooltip('本地浏览选项'), findsOneWidget);
      expect(find.byTooltip('浏览选项'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('sftp-local-filter')),
        'alpha',
      );
      await tester.pump();
      expect(find.text('alpha.txt'), findsOneWidget);
      expect(find.text('folder'), findsNothing);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(files.local.selected, contains('/local/alpha.txt'));

      await tester.tap(find.byKey(const Key('sftp-remote-pane-header')));
      await tester.pump();
      expect(find.byTooltip('浏览选项'), findsOneWidget);
      expect(find.byTooltip('本地浏览选项'), findsNothing);
      expect(find.text('连接中'), findsOneWidget);

      tester.view.physicalSize = const Size(800, 600);
      await tester.pump();
      expect(find.byKey(const Key('sftp-pane-switch')), findsOneWidget);
      expect(find.byKey(const Key('sftp-local-pane-header')), findsNothing);
      // The active pane is still the remote pane; its empty state survives.
      expect(find.text('连接中'), findsOneWidget);
      expect(find.byKey(const Key('sftp-local-file-list')), findsNothing);

      await tester.tap(find.byKey(const Key('sftp-pane-local-tab')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sftp-local-file-list')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('sftp-local-filter')))
            .controller!
            .text,
        'alpha',
      );
      expect(find.text('alpha.txt'), findsOneWidget);
      expect(
        tester.widget<Checkbox>(find.byType(Checkbox)).value,
        isTrue,
        reason: 'pane switches must retain the local selection',
      );

      tester.view.physicalSize = const Size(1280, 800);
      await tester.pump();
      expect(find.byKey(const Key('sftp-local-file-list')), findsOneWidget);
      expect(find.byKey(const Key('sftp-remote-pane-header')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('local columns hide type then time then size before the name', (
    tester,
  ) async {
    await surface(tester, const Size(800, 600));
    final files = localSession();
    addTearDown(files.dispose);
    await tester.pumpWidget(app(files));
    await tester.pump();
    await tester.tap(find.byKey(const Key('sftp-pane-local-tab')));
    await tester.pumpAndSettle();
    expect(find.text('文件夹'), findsOneWidget);
    expect(find.textContaining('2026-01-02'), findsOneWidget);
    expect(find.text('1.0 KiB'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('文件夹'), findsNothing);
    expect(find.textContaining('2026-01-02'), findsNothing);
    expect(find.text('1.0 KiB'), findsOneWidget);
    expect(find.text('alpha.txt'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
