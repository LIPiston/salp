import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/logs_dialog.dart';

import 'appearance_repository_test.dart' show writeVault;
import 'key_library_ui_test.dart' show pumpCommitted;

void main() {
  late Directory directory;
  late Repository repo;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('salp-log-comments-');
    repo = Repository(directory, Uint8List(32));
  });
  tearDown(() => directory.deleteSync(recursive: true));

  test(
    'comments reload encrypted, stay local and never rewrite log bytes',
    () async {
      final log = await SessionLog.start(
        Directory('${directory.path}/logs'),
        repo.key,
      );
      log.append('\x1b[32moriginal\x1b[0m\r\n');
      await log.close();
      final original = await log.file.readAsBytes();
      await repo.setLogComment(
        log.file.path,
        '  发布排查\nrestart verified  ',
        repo.epoch,
      );
      final reopened = Repository(directory, repo.key);
      await reopened.load();
      expect(reopened.logComments[log.file.path], '发布排查\nrestart verified');
      expect(
        jsonEncode(reopened.syncEntries()),
        isNot(contains('restart verified')),
      );
      expect(
        latin1.decode(await File('${directory.path}/vault.salp').readAsBytes()),
        isNot(contains('restart verified')),
      );
      expect(await log.file.readAsBytes(), original);
      await reopened.setLogComment(log.file.path, '  \n  ', reopened.epoch);
      await repo.load();
      expect(repo.logComments, isEmpty);
    },
  );

  test(
    'failed or expired comment writes publish nothing and can be retried',
    () async {
      await repo.setLogComment('session', 'before', repo.epoch);
      final pending = await Directory('${directory.path}/vault.pending')
          .create();
      await expectLater(
        repo.setLogComment('session', 'lost', repo.epoch),
        throwsA(anything),
      );
      expect(repo.logComments['session'], 'before');
      await pending.delete();
      final authority = repo.epoch;
      repo.epoch++;
      await expectLater(
        repo.setLogComment('session', 'expired', authority),
        throwsA(anything),
      );
      expect(repo.logComments['session'], 'before');
      await repo.setLogComment('session', 'retry', repo.epoch);
      final reopened = Repository(directory, repo.key);
      await reopened.load();
      expect(reopened.logComments['session'], 'retry');
    },
  );

  test(
    'legacy and malformed comments restore safely and enforce the text limit',
    () async {
      for (final value in [
        null,
        'invalid',
        {'valid': 'kept', 'bad': 42, 'empty': '  ', 'long': 'x' * 2001},
      ]) {
        await writeVault(directory, repo.key, {
          'hosts': [],
          'credentials': {},
          'knownHosts': {},
          'logComments': value,
        });
        await repo.load();
        expect(repo.logComments, value is Map ? {'valid': 'kept'} : isEmpty);
      }
      await expectLater(
        repo.setLogComment('session', 'x' * 2001, repo.epoch),
        throwsA(isA<FormatException>()),
      );
      expect(repo.logComments.containsKey('session'), isFalse);
    },
  );

  for (final width in [1280.0, 390.0]) {
    testWidgets('edit, cancel, search and remove a local comment at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late SessionLog log;
      await tester.runAsync(() async {
        log = await SessionLog.start(
          Directory('${directory.path}/logs'),
          repo.key,
          metadata: LogMetadata(title: 'Production', startedAt: DateTime.now()),
        );
        log.append('original body');
        await log.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: salpTheme(brightness: Brightness.light),
          home: Scaffold(body: LogsPanel(repository: repo, audit: false)),
        ),
      );
      await pumpCommitted(
        tester,
        () => find.text('Production').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Production'));
      await pumpCommitted(
        tester,
        () => find.byKey(const Key('log-comment-edit')).evaluate().isNotEmpty,
      );
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('log-comment-input')),
        '发布验收 Restart verified',
      );
      await tester.tap(find.byKey(const Key('log-comment-save')));
      await pumpCommitted(
        tester,
        () => repo.logComments[log.file.path] != null,
      );
      await tester.pumpAndSettle();
      expect(find.text('发布验收 Restart verified'), findsOneWidget);
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('log-comment-input')),
        'cancelled',
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.logComments[log.file.path], '发布验收 Restart verified');
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('log-comment-input')),
        '发布验收 Restart verified after retry',
      );
      await tester.runAsync(
        () => Directory('${directory.path}/vault.pending').create(),
      );
      await tester.tap(find.byKey(const Key('log-comment-save')));
      await pumpCommitted(
        tester,
        () => find.textContaining('输入的内容仍保留').evaluate().isNotEmpty,
      );
      expect(repo.logComments[log.file.path], '发布验收 Restart verified');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('log-comment-input')))
            .controller!
            .text,
        '发布验收 Restart verified after retry',
      );
      await tester.runAsync(
        () => Directory('${directory.path}/vault.pending').delete(),
      );
      await tester.tap(find.byKey(const Key('log-comment-save')));
      await pumpCommitted(
        tester,
        () =>
            repo.logComments[log.file.path] ==
            '发布验收 Restart verified after retry',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('返回列表'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('log-search')), 'RESTART');
      await tester.pumpAndSettle();
      expect(find.text('Production'), findsOneWidget);
      await tester.tap(find.text('Production'));
      await pumpCommitted(
        tester,
        () => find.byKey(const Key('log-comment-edit')).evaluate().isNotEmpty,
      );
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('log-comment-input')), '');
      await tester.tap(find.byKey(const Key('log-comment-save')));
      await pumpCommitted(tester, () => repo.logComments.isEmpty);
      await tester.pumpAndSettle();
      await tester.tap(find.text('返回列表'));
      await tester.pumpAndSettle();
      expect(find.text('Production'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
