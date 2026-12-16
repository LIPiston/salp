import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'logs show real encrypted SSH metadata, preserve history and filter across window sizes',
    (tester) async {
      final config =
          jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
      final directory = await Directory.systemTemp.createTemp(
        'salp-logs-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        preset: AppearancePreset.termiusBlueGray,
        language: 'zh',
        themeMode: bool.fromEnvironment('SALP_LIGHT_WORKFLOWS')
            ? AppearanceThemeMode.light
            : AppearanceThemeMode.dark,
      );
      final host = Host(
        id: 'fixture',
        name: '开发环境',
        address: '127.0.0.1',
        port: config['port'] as int,
        username: config['username'] as String,
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      final logs = Directory('${directory.path}/logs');
      final archived = await SessionLog.start(
        logs,
        repo.key,
        metadata: LogMetadata(
          title: '归档维护',
          host: '归档环境',
          username: 'backup',
          address: '192.0.2.21',
          port: 22,
          startedAt: DateTime.now().subtract(const Duration(days: 3)),
        ),
      );
      archived.append('Archived maintenance output\n');
      await archived.close();
      final legacy = await SessionLog.start(logs, repo.key);
      legacy.append('LEGACY_OUTPUT_OK\n');
      await legacy.close();
      repo.logComments[legacy.file.path] = '待删除的历史备注';
      repo.savedLogs.add(legacy.file.path);
      await repo.save();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      expect(
        Theme.of(tester.element(find.byType(Workbench))).brightness,
        const bool.fromEnvironment('SALP_LIGHT_WORKFLOWS')
            ? Brightness.light
            : Brightness.dark,
      );
      await tester.tap(find.byKey(const Key('host-inspect-fixture')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-connect')));
      await until(
        tester,
        () =>
            workbench.tabs.isNotEmpty &&
            workbench.tabs.last.terminal.connected as bool,
      );
      final session = workbench.tabs.last.terminal as TerminalSession;
      addTearDown(session.close);
      await until(tester, () => session.log != null);
      await session.send(
        "printf '\\033[32mLOG_%s\\033[0m\\r\\nLOG_PROGRESS 10%%\\r\\033[2KLOG_PROGRESS 100%%\\r\\n\\033]0;LOG_HIDDEN_%s\\007' BODY_OK TITLE\n",
      );
      await until(
        tester,
        () => session.terminal.buffer.getText().contains('LOG_PROGRESS 100%'),
      );
      session.log!.flush();
      final logFile = session.log!.file;
      final metadata = await SessionLog.readMetadata(logFile, repo.key);
      expect(metadata!.host, '开发环境');
      expect(metadata.username, host.username);
      expect(metadata.address, '127.0.0.1');
      expect(metadata.port, host.port);
      expect(
        latin1.decode(await logFile.readAsBytes()),
        isNot(contains('LOG_BODY_OK')),
      );
      await tester.tap(find.byKey(const Key('library-tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-logs')));
      await until(
        tester,
        () => find.byKey(const ValueKey('log-list')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      final sessionRow = find.byKey(ValueKey('log-row-${logFile.path}'));
      expect(
        find.descendant(of: sessionRow, matching: find.text('开发环境')),
        findsOneWidget,
      );
      expect(find.text('归档环境'), findsOneWidget);
      expect(find.text('历史日志'), findsOneWidget);
      expect(find.text('记录中'), findsOneWidget);
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      if (evidence != null) await Directory(evidence).create(recursive: true);
      UiRecording? recording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/logs-workflow.mp4');
      addTearDown(() async => recording?.stop());
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.tap(find.byKey(ValueKey('log-save-${logFile.path}')));
      await until(tester, () => repo.savedLogs.contains(logFile.path));
      expect(repo.savedLogs, contains(logFile.path));
      await tester.tap(find.byKey(const Key('log-saved-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('仅已保存').last);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sessionRow, matching: find.text('开发环境')),
        findsOneWidget,
      );
      expect(find.text('归档环境'), findsNothing);
      await shot(tester, root, 'logs-saved-only');
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.tap(find.byKey(const Key('log-saved-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部').last);
      await tester.pumpAndSettle();
      expect(find.text('归档环境'), findsOneWidget);
      await shot(tester, root, 'logs-table');
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.enterText(
        find.byKey(const Key('log-search')),
        host.username.toUpperCase(),
      );
      await tester.pumpAndSettle();
      expect(find.text('归档环境'), findsNothing);
      expect(
        find.descendant(of: sessionRow, matching: find.text('开发环境')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.enterText(find.byKey(const Key('log-search')), '');
      await tester.tap(find.byKey(const Key('log-date-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('今天').last);
      await tester.pumpAndSettle();
      expect(find.text('归档环境'), findsNothing);
      await shot(tester, root, 'logs-today');
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.tap(sessionRow);
      await until(
        tester,
        () => find.textContaining('LOG_BODY_OK').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      final readable = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(readable, contains('LOG_BODY_OK\nLOG_PROGRESS 100%'));
      expect(readable, isNot(contains('\x1b')));
      expect(readable, isNot(contains('LOG_HIDDEN_TITLE')));
      await shot(tester, root, 'logs-content');
      expect(find.textContaining('"type":"session"'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.tap(find.byKey(const Key('log-raw-view')));
      await tester.pumpAndSettle();
      expect(find.textContaining('LOG_HIDDEN_TITLE'), findsOneWidget);
      expect(find.textContaining('\x1b[32mLOG_BODY_OK'), findsOneWidget);
      await shot(tester, root, 'logs-content-raw');
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.tap(find.byKey(const Key('log-readable-view')));
      await tester.pumpAndSettle();
      expect(find.textContaining('LOG_HIDDEN_TITLE'), findsNothing);
      const comment = '发布验收 · restart verified\n已核对输出，保留原始记录';
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('log-comment-input')),
        comment,
      );
      await shot(tester, root, 'logs-comment-editor');
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await tester.tap(find.byKey(const Key('log-comment-save')));
      await until(tester, () => repo.logComments[logFile.path] == comment);
      await tester.pumpAndSettle();
      expect(find.text(comment), findsOneWidget);
      await shot(tester, root, 'logs-comment-saved');
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('log-comment-input')),
        '不保存的草稿',
      );
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(repo.logComments[logFile.path], comment);
      final reopened = Repository(directory, repo.key);
      await reopened.load();
      expect(reopened.logComments[logFile.path], comment);
      expect(
        jsonEncode(reopened.syncEntries()),
        isNot(contains('restart verified')),
      );
      expect(
        latin1.decode(await File('${directory.path}/vault.salp').readAsBytes()),
        isNot(contains('restart verified')),
      );
      await recording?.stop();
      recording = null;
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await shot(tester, root, 'logs-content-zh-390');
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'logs-comment-zh-390');
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'en',
        ),
      );
      await tester.pumpAndSettle();
      await shot(tester, root, 'logs-content-en-390');
      await tester.tap(find.byKey(const Key('log-comment-edit')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'logs-comment-en-390');
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'zh',
        ),
      );
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      await tester.tap(find.text('返回列表'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('log-search')), 'RESTART');
      await tester.pumpAndSettle();
      expect(sessionRow, findsOneWidget);
      expect(find.text('历史日志'), findsNothing);
      await shot(tester, root, 'logs-comment-search');
      await tester.enterText(find.byKey(const Key('log-search')), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-hosts')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-logs')));
      await tester.pumpAndSettle();
      expect(find.text('归档环境'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await recording?.capture();
      await recording?.stop();
      recording = null;
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await shot(tester, root, 'logs-zh-390');
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'en',
        ),
      );
      await tester.pumpAndSettle();
      await shot(tester, root, 'logs-en-390');
      await tester.tap(find.text('Legacy log'));
      await until(
        tester,
        () => find.textContaining('LEGACY_OUTPUT_OK').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('null'), findsNothing);
      await tester.tap(find.text('Back to list'));
      await tester.pumpAndSettle();
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'zh',
        ),
      );
      tester.view.physicalSize = const Size(1280, 800);
      await session.stopLog();
      final originalBytes = await logFile.readAsBytes();
      await repo.setLogComment(logFile.path, '', repo.epoch);
      expect(repo.logComments.containsKey(logFile.path), false);
      await repo.setLogComment(logFile.path, comment, repo.epoch);
      expect(await logFile.readAsBytes(), originalBytes);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log-refresh')));
      await until(
        tester,
        () =>
            tester
                .widget<IconButton>(find.byKey(const Key('log-refresh')))
                .onPressed !=
            null,
      );
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('log-row-${legacy.file.path}'));
      await tester.tap(
        find.descendant(of: row, matching: find.byIcon(Icons.delete_outline)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(await legacy.file.exists(), true);
      await tester.tap(
        find.descendant(of: row, matching: find.byIcon(Icons.delete_outline)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await until(tester, () => !legacy.file.existsSync());
      await until(
        tester,
        () => !repo.logComments.containsKey(legacy.file.path),
      );
      expect(repo.savedLogs, isNot(contains(legacy.file.path)));
      expect(await logFile.exists(), true);
      expect(await archived.file.exists(), true);
      expect(
        (await SessionLog.read(
          logFile,
          repo.key,
        )).map((row) => row['text']).join(),
        contains('LOG_BODY_OK'),
      );
      expect(tester.takeException(), isNull);
      for (final tab in workbench.tabs.toList()) {
        await tab.close();
      }
      await tester.pumpWidget(const SizedBox());
      debugPrint(
        'LOGS_OK real-SSH encrypted-session-metadata saved-bookmark saved-only readable-ANSI-progress raw-toggle original-preserved legacy search today-filter refresh delete-confirm zh-en-390-1280',
      );
      debugPrint(
        'LOG_COMMENTS_OK encrypted-reload local-only edit cancel case-insensitive-search clear original-bytes-preserved delete-metadata-cleanup zh-en-390-1280',
      );
    },
    skip: fixture == null,
  );
}
