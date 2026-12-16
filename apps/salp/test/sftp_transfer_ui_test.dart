import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/sftp_browser.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/sftp_view.dart';

import 'support/memory_sftp.dart';

void main() {
  for (final narrow in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets(
        'selected copy confirmation ${narrow ? 'narrow' : 'desktop'} ${dark ? 'dark' : 'light'}',
        (tester) async {
          tester.view.physicalSize = narrow
              ? const Size(390, 600)
              : const Size(1440, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final source = MemorySession('source');
          final target = MemorySession(
            'destination-with-a-long-session-label-to-test-wrapping',
          );
          final file = SftpName(
            filename: 'selected.txt',
            longname: '',
            attr: SftpFileAttrs(mode: SftpFileMode.value(0x8000), size: 3),
          );
          source.entries = [file];
          source.memory.files[source.key(file.filenameBytes)] =
              Uint8List.fromList([1, 2, 3]);
          final locale = narrow ? 'zh' : 'en';
          LocaleController.synchronize(locale);
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: salpLocalizationDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: salpTheme(
                touch: narrow,
                brightness: dark ? Brightness.dark : Brightness.light,
              ),
              home: Scaffold(
                body: SftpView(
                  session: source,
                  siblingSessions: [source, target],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final copy = find.byKey(const Key('sftp-transfer-to-session'));
          expect(tester.widget<IconButton>(copy).onPressed, isNull);
          final row = find.byKey(ValueKey('sftp-entry-${sftpEntryKey(file)}'));
          await tester.ensureVisible(row);
          await tester.tap(
            find.descendant(of: row, matching: find.byType(Checkbox)),
          );
          await tester.pumpAndSettle();
          await tester.tap(copy);
          await tester.pumpAndSettle();
          expect(source.jobs, isEmpty);
          final confirm = find.byKey(const Key('sftp-transfer-confirm'));
          expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
          expect(find.byKey(ObjectKey(source)), findsNothing);
          await tester.tap(find.byKey(ObjectKey(target)));
          await tester.pumpAndSettle();
          expect(find.textContaining(remoteLabel(target.path)), findsWidgets);
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(source.jobs.single.state, TransferState.complete);
          expect(target.memory.files[target.key(file.filenameBytes)], [
            1,
            2,
            3,
          ]);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await source.close();
          await target.close();
          source.dispose();
          target.dispose();
        },
      );
    }
  }

  for (final change in ['lock', 'close', 'navigate', 'sourceLock']) {
    testWidgets('confirmation rejects $change while open', (tester) async {
      final source = MemorySession('source');
      final target = MemorySession('target');
      final file = SftpName(
        filename: 'file',
        longname: '',
        attr: SftpFileAttrs(size: 1),
      );
      source.entries = [file];
      LocaleController.synchronize('en');
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: salpTheme(touch: false),
          home: Scaffold(
            body: SftpView(session: source, siblingSessions: [target]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('sftp-entry-${sftpEntryKey(file)}'));
      await tester.tap(
        find.descendant(of: row, matching: find.byType(Checkbox)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sftp-transfer-to-session')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ObjectKey(target)));
      await tester.pumpAndSettle();
      if (change == 'lock') {
        target.setLocked(true);
        target.setLocked(false);
      }
      if (change == 'sourceLock') {
        source.setLocked(true);
        source.setLocked(false);
      }
      if (change == 'close') await target.close();
      if (change == 'navigate') {
        target.path = Uint8List.fromList(utf8.encode('/elsewhere'));
        // Trigger a session notification as real navigation does.
        target.clearCompleted();
      }
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('sftp-transfer-confirm')),
            )
            .onPressed,
        isNull,
      );
      expect(source.jobs, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await source.close();
      await target.close();
      source.dispose();
      target.dispose();
    });
  }

  testWidgets(
    'empty destination list explains how to continue and can cancel',
    (tester) async {
      final source = MemorySession('source');
      source.entries = [
        SftpName(filename: 'file', longname: '', attr: SftpFileAttrs(size: 1)),
      ];
      LocaleController.synchronize('en');
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SftpView(session: source)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sftp-transfer-to-session')));
      await tester.pumpAndSettle();
      expect(
        find.text('Open another SFTP session to choose a destination.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(source.jobs, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await source.close();
      source.dispose();
    },
  );
}
