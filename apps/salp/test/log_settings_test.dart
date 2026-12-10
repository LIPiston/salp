import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/log_settings_dialog.dart';
import 'package:salp/ui/logs_dialog.dart';
import 'package:salp/core/vault_cipher.dart';

import 'key_library_ui_test.dart' show pumpCommitted;

void main() {
  testWidgets('active logs cannot be deleted from the viewer', (tester) async {
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-active-log-ui-'),
    ))!;
    addTearDown(() => dir.delete(recursive: true));
    final repo = (await tester.runAsync(
      () async => Repository(dir, Uint8List(32)),
    ))!;
    final log = (await tester.runAsync(
      () => SessionLog.start(Directory('${dir.path}/logs'), repo.key),
    ))!;
    try {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: salpLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LogsDialog(repository: repo)),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      final deletion = find.byTooltip('请先停止记录，再删除活动日志');
      expect(deletion, findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == '请先停止记录，再删除活动日志',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    } finally {
      await tester.runAsync(log.close);
    }
  });

  testWidgets(
    'audit viewer keeps metadata explanation and has no terminal redaction settings',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-audit-ui-'),
      ))!;
      addTearDown(() => dir.delete(recursive: true));
      final repo = (await tester.runAsync(
        () async => Repository(dir, Uint8List(32)),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: LogsDialog(repository: repo, audit: true)),
        ),
      );
      await pumpCommitted(
        tester,
        () =>
            tester
                .widget<IconButton>(find.byKey(const Key('log-refresh')))
                .onPressed !=
            null,
      );
      await tester.pumpAndSettle();
      expect(find.text('日志设置'), findsNothing);
      expect(find.textContaining('只含调用元数据'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'invalid regex rules keep the dialog open with a localized error',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-log-rule-error-ui-'),
      ))!;
      addTearDown(() => dir.delete(recursive: true));
      final repo = (await tester.runAsync(
        () async => Repository(dir, Uint8List(32)),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: LogSettingsDialog(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '脱敏正则规则（每行一条）'),
        '(unclosed',
      );
      await tester.tap(find.text('保存设置'));
      await tester.pumpAndSettle();
      expect(find.byType(LogSettingsDialog), findsOneWidget);
      expect(find.textContaining('不是有效的正则表达式'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('log settings can be saved locally from the log viewer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-log-policy-ui-'),
    ))!;
    addTearDown(() => dir.delete(recursive: true));
    final repo = (await tester.runAsync(
      () async => Repository(dir, Uint8List(32)),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: salpLocalizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: LogsDialog(repository: repo)),
      ),
    );
    await pumpCommitted(
      tester,
      () =>
          tester
              .widget<IconButton>(find.byKey(const Key('log-refresh')))
              .onPressed !=
          null,
    );
    await tester.pumpAndSettle();
    expect(find.text('日志设置'), findsOneWidget);
    await tester.tap(find.text('日志设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, '自动记录会话日志'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, '按正则规则脱敏'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, '脱敏正则规则（每行一条）'),
      'private-token\nsecond-token',
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('保存设置'));
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (find.byType(LogSettingsDialog).evaluate().isNotEmpty) {
        if (DateTime.now().isAfter(deadline)) {
          throw TestFailure(
            'log settings dialog did not close after the save completed',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    final reopened = Repository(dir, Uint8List(32));
    await tester.runAsync(reopened.load);
    expect(reopened.logPolicy.enabled, false);
    expect(reopened.logPolicy.redact, true);
    expect(reopened.logPolicy.redactRules, ['private-token', 'second-token']);
    expect(repo.syncEntries(), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'local encrypted log settings survive a vault save without entering sync',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-log-settings-');
      addTearDown(() => dir.delete(recursive: true));
      final key = Uint8List(32);
      final file = File('${dir.path}/vault.salp');
      await Repository(dir, key).save();
      final initial = jsonDecode(
        utf8.decode(VaultCipher().open(await file.readAsBytes(), key)),
      ) as Map<String, dynamic>;
      initial['logPolicy'] = {
        'retentionDays': 1,
        'maxTotalBytes': 33554432,
        'redact': true,
        'secrets': ['private-token'],
      };
      await file.writeAsBytes(
        VaultCipher().seal(
          Uint8List.fromList(utf8.encode(jsonEncode(initial))),
          key,
        ),
      );
      final repo = Repository(dir, key);
      await repo.load();
      await repo.save();
      final restored = jsonDecode(
        utf8.decode(VaultCipher().open(await file.readAsBytes(), key)),
      ) as Map;
      final restoredPolicy = restored['logPolicy'] as Map;
      expect(restoredPolicy['enabled'], true);
      expect(restoredPolicy['redactRules'], [RegExp.escape('private-token')]);
      expect(restoredPolicy.containsKey('secrets'), false);
      for (final key in ['retentionDays', 'maxTotalBytes', 'redact']) {
        expect(restoredPolicy[key], (initial['logPolicy'] as Map)[key]);
      }
      expect(
        utf8.decode(await file.readAsBytes(), allowMalformed: true),
        isNot(contains('private-token')),
      );
      expect(jsonEncode(repo.syncEntries()), isNot(contains('private-token')));
    },
  );
}
