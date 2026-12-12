import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';
import 'package:salp/core/platform_files.dart';
import 'package:salp/ui/logs_dialog.dart';

import 'key_library_ui_test.dart' show pumpCommitted;

Widget panel(Repository repository, {bool audit = false}) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: LogsPanel(repository: repository, audit: audit),
  ),
);

void main() {
  testWidgets(
    'a damaged log remains visible without hiding readable session records',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('salp-logs-damage-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      final broken = File.fromUri(dir.uri.resolve('logs/broken.salp-log'));
      await tester.runAsync(() async {
        final log = await SessionLog.start(
          Directory('${dir.path}/logs'),
          repo.key,
          metadata: LogMetadata(
            title: 'Readable session',
            startedAt: DateTime.now(),
          ),
        );
        log.append('readable body');
        await log.close();
        await broken.writeAsBytes([0, 0, 0, 100, 1, 2]);
      });
      await tester.pumpWidget(panel(repo));
      await pumpCommitted(
        tester,
        () => find.text('Readable session').evaluate().isNotEmpty,
      );
      expect(find.text('信息不可读'), findsOneWidget);
      // Directory enumeration may spell the same Windows path differently.
      // Select the damaged row through the status the user sees.
      await tester.tap(find.text('信息不可读'));
      await pumpCommitted(
        tester,
        () => find.text('日志无法读取、尚未完成写入或授权已过期').evaluate().isNotEmpty,
      );
      expect(find.text('Readable session'), findsOneWidget);
      await tester.tap(find.text('Readable session'));
      await pumpCommitted(
        tester,
        () => find.textContaining('readable body').evaluate().isNotEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'encrypted metadata supports search, date filtering and legacy reading at narrow widths',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('salp-logs-index-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      await tester.runAsync(() async {
        for (final data in [
          ('Production', 'deploy', DateTime.now()),
          (
            'Archive',
            'backup',
            DateTime.now().subtract(const Duration(days: 3)),
          ),
        ]) {
          final log = await SessionLog.start(
            Directory('${dir.path}/logs'),
            repo.key,
            metadata: LogMetadata(
              title: data.$1,
              host: data.$1,
              username: data.$2,
              address: '192.0.2.12',
              port: 22,
              startedAt: data.$3,
            ),
          );
          log.append('${data.$1} output');
          await log.close();
        }
        final legacy = await SessionLog.start(
          Directory('${dir.path}/logs'),
          repo.key,
        );
        legacy.append('legacy text');
        await legacy.close();
      });
      await tester.pumpWidget(panel(repo));
      await pumpCommitted(
        tester,
        () => find.text('Production').evaluate().isNotEmpty,
      );
      expect(find.text('Archive'), findsOneWidget);
      expect(find.text('历史日志'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('log-search')), 'DEPLOY');
      await tester.pumpAndSettle();
      expect(find.text('Production'), findsOneWidget);
      expect(find.text('Archive'), findsNothing);
      await tester.enterText(find.byKey(const Key('log-search')), '');
      await tester.tap(find.byKey(const Key('log-date-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('今天').last);
      await tester.pumpAndSettle();
      expect(find.text('Archive'), findsNothing);
      expect(find.text('Production'), findsOneWidget);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tester.tap(find.text('历史日志'));
      await pumpCommitted(
        tester,
        () => find.textContaining('legacy text').evaluate().isNotEmpty,
      );
      expect(find.textContaining('null'), findsNothing);
      await tester.tap(find.text('返回列表'));
      await tester.pumpAndSettle();
      expect(find.text('Archive'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('saved logs can be bookmarked and filtered', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('salp-logs-saved-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    late File saved;
    late File other;
    await tester.runAsync(() async {
      final first = await SessionLog.start(
        Directory('${dir.path}/logs'),
        repo.key,
        metadata: LogMetadata(
          title: 'Saved session',
          host: 'saved-host',
          startedAt: DateTime.now(),
        ),
      );
      first.append('saved output');
      await first.close();
      saved = first.file;
      final second = await SessionLog.start(
        Directory('${dir.path}/logs'),
        repo.key,
        metadata: LogMetadata(
          title: 'Other session',
          host: 'other-host',
          startedAt: DateTime.now(),
        ),
      );
      second.append('other output');
      await second.close();
      other = second.file;
    });
    await tester.pumpWidget(panel(repo));
    await pumpCommitted(
      tester,
      () => find.text('saved-host').evaluate().isNotEmpty,
    );
    await tester.tap(find.byKey(ValueKey('log-save-${saved.path}')));
    await pumpCommitted(tester, () => repo.savedLogs.contains(saved.path));
    expect(find.byIcon(Icons.bookmark), findsOneWidget);
    await tester.tap(find.byKey(const Key('log-saved-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅已保存').last);
    await tester.pumpAndSettle();
    expect(find.text('saved-host'), findsOneWidget);
    expect(find.text('other-host'), findsNothing);
    expect(repo.savedLogs, contains(saved.path));
    expect(repo.savedLogs, isNot(contains(other.path)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('export writes decrypted output without display timestamps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('salp-logs-export-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = (await tester.runAsync(
      () async => Repository(dir, Uint8List(32)),
    ))!;
    late File file;
    await tester.runAsync(() async {
      final log = await SessionLog.start(
        Directory('${dir.path}/logs'),
        repo.key,
        metadata: LogMetadata(
          title: 'Export fixture',
          host: 'export/fixture',
          startedAt: DateTime.now(),
        ),
      );
      log.append('\x1b]0;private title\x07\x1b[32mfirst output\x1b[0m\r\n');
      log.append('working 10%\r\x1b[2Ksecond output\n');
      await log.close();
      file = log.file;
      await repo.setLogComment(file.path, 'Only a local comment', repo.epoch);
    });
    String? exportedName;
    String? exportedType;
    Uint8List? exportedBytes;
    PlatformFiles.saveFileOverrideForTesting =
        ({
          required String fileName,
          required Uint8List bytes,
          required String mimeType,
        }) async {
          exportedName = fileName;
          exportedType = mimeType;
          exportedBytes = bytes;
          return Uri.file('${dir.path}/$fileName');
        };
    addTearDown(() => PlatformFiles.saveFileOverrideForTesting = null);

    await tester.pumpWidget(panel(repo));
    await pumpCommitted(
      tester,
      () => find.text('export/fixture').evaluate().isNotEmpty,
    );
    await tester.tap(find.byKey(ValueKey('log-row-${file.path}')));
    await pumpCommitted(
      tester,
      () => find.byKey(const Key('log-export')).evaluate().isNotEmpty,
    );
    expect(find.text('first output\nsecond output'), findsOneWidget);
    expect(find.textContaining('private title'), findsNothing);
    await tester.tap(find.byKey(const Key('log-replay-view')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('log-replay-play')), findsOneWidget);
    await tester.tap(find.byKey(const Key('log-raw-view')));
    await tester.pumpAndSettle();
    expect(find.textContaining('\x1b]0;private title\x07'), findsOneWidget);
    expect(find.textContaining('[20'), findsOneWidget);
    await tester.tap(find.byKey(const Key('log-readable-view')));
    await tester.pumpAndSettle();
    expect(find.text('first output\nsecond output'), findsOneWidget);
    await tester.tap(find.byKey(const Key('log-export')));
    await pumpCommitted(tester, () => exportedBytes != null);

    expect(exportedName, 'export-fixture.txt');
    expect(exportedType, 'text/plain');
    expect(
      utf8.decode(exportedBytes!),
      '\x1b]0;private title\x07\x1b[32mfirst output\x1b[0m\r\n'
      'working 10%\r\x1b[2Ksecond output\n',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('export failure reports an export error', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('salp-logs-export-error-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    late File file;
    await tester.runAsync(() async {
      final log = await SessionLog.start(
        Directory('${dir.path}/logs'),
        repo.key,
        metadata: LogMetadata(
          title: 'Export failure',
          startedAt: DateTime.now(),
        ),
      );
      log.append('output');
      await log.close();
      file = log.file;
    });
    PlatformFiles.saveFileOverrideForTesting = ({
      required String fileName,
      required Uint8List bytes,
      required String mimeType,
    }) async => throw const FileSystemException('no destination');
    addTearDown(() => PlatformFiles.saveFileOverrideForTesting = null);

    await tester.pumpWidget(panel(repo));
    await pumpCommitted(
      tester,
      () => find.text('Export failure').evaluate().isNotEmpty,
    );
    await tester.tap(find.byKey(ValueKey('log-row-${file.path}')));
    await pumpCommitted(
      tester,
      () => find.byKey(const Key('log-export')).evaluate().isNotEmpty,
    );
    await tester.tap(find.byKey(const Key('log-export')));
    await pumpCommitted(
      tester,
      () => find.text('无法导出日志').evaluate().isNotEmpty,
    );
    expect(find.text('日志无法读取、尚未完成写入或授权已过期'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('embedded logs require logView authorization before listing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-logs-panel-'),
    ))!;
    addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
    final repo = Repository(dir, Uint8List(32));
    repo.masterPassword = await tester.runAsync(
      () => MasterPassword.create('correct-password'),
    );

    await tester.pumpWidget(panel(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('查看日志前验证主密码'), findsOneWidget);
    expect(find.text('没有本地日志'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.text('需要再验证'), findsOneWidget);
    expect(find.text('验证并查看'), findsOneWidget);
    expect(find.text('没有本地日志'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('unprotected embedded logs show the shared empty list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-logs-panel-open-'),
    ))!;
    addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
    final repo = Repository(dir, Uint8List(32));

    await tester.pumpWidget(panel(repo));
    await pumpCommitted(
      tester,
      () =>
          find.byKey(const Key('log-refresh')).evaluate().isNotEmpty &&
          tester
                  .widget<IconButton>(find.byKey(const Key('log-refresh')))
                  .onPressed !=
              null,
    );
    await tester.pumpAndSettle();
    expect(find.text('本地加密日志'), findsOneWidget);
    expect(find.text('没有本地日志'), findsOneWidget);
    expect(find.text('日志设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
