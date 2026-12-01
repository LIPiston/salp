import 'workspace_navigation.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sensitive_authentication.dart';
import 'package:salp/core/vault_cipher.dart';
import 'package:salp/ui/workbench.dart';
import 'package:salp/ui/sensitive_authentication.dart';

void main() {
  for (final (protected, action) in [
    for (final protected in [true, false])
      for (final action in ['编辑', '复制配置']) (protected, action),
  ]) {
    final title = action == '编辑' ? '编辑主机' : '复制主机';
    testWidgets(
      'saved credential $action honors its category: protected=$protected',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final directory = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('salp-reauth-editor-'),
        ))!;
        final repository = (await tester.runAsync(() async {
          final repository = Repository(directory, Uint8List(32));
          repository.masterPassword = await MasterPassword.create(
            'current-password',
          );
          await repository.upsert(
            Host(id: 'saved', name: 'Saved host', address: 'host.invalid'),
            const Credential(password: 'stored-secret'),
          );
          if (!protected) {
            await repository.setSensitiveAuthentication(
              SensitiveAction.credentialEdit,
              false,
              'current-password',
              repository.epoch,
            );
          }
          return repository;
        }))!;
        try {
          await tester.pumpWidget(
            MaterialApp(
              locale: const Locale('zh'),
              localizationsDelegates: salpLocalizationDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Workbench(repository: repository),
            ),
          );
          await navigate(tester, '主机');
          await tester.tap(find.byTooltip('主机操作'));
          await tester.pumpAndSettle();
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
          if (protected) {
            expect(find.text(title), findsNothing);
          } else {
            expect(find.text(title), findsOneWidget);
            expect(
              tester
                  .widget<TextField>(find.widgetWithText(TextField, '密码'))
                  .controller!
                  .text,
              'stored-secret',
            );
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        } finally {
          await tester.runAsync(() => directory.delete(recursive: true));
        }
      },
    );
  }

  testWidgets(
    'settings reject an old window after lock and unlock before its first edit',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-reauth-stale-'),
      ))!;
      final repository = (await tester.runAsync(
        () async => Repository(directory, Uint8List(32)),
      ))!;
      repository.masterPassword = await tester.runAsync(
        () => MasterPassword.create('current-password'),
      );
      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: salpLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SensitiveAuthenticationDialog(repository: repository),
            ),
          ),
        );
        repository.epoch += 2;
        await tester.tap(find.byKey(const Key('sensitive-action-logView')));
        await tester.pumpAndSettle();
        expect(
          repository.requiresSensitiveAuthentication(SensitiveAction.logView),
          true,
        );
        await tester.pumpWidget(const SizedBox());
      } finally {
        await tester.runAsync(() => directory.delete(recursive: true));
      }
    },
  );

  testWidgets(
    'category switch rejects a wrong password and persists only after current-password confirmation',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-reauth-toggle-'),
      ))!;
      final repository = (await tester.runAsync(
        () async => Repository(directory, Uint8List(32)),
      ))!;
      repository.masterPassword = await tester.runAsync(
        () => MasterPassword.create('current-password'),
      );
      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: salpLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SensitiveAuthenticationDialog(repository: repository),
            ),
          ),
        );
        Future<void> change(String password, bool Function() finished) async {
          await tester.tap(
            find.byKey(const Key('sensitive-action-credentialEdit')),
          );
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), password);
          await tester.runAsync(() async {
            await tester.tap(find.text('确定'));
            for (var i = 0; i < 200 && !finished(); i++) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
              await tester.pump();
            }
          });
          await tester.pumpAndSettle();
        }

        await change(
          'wrong',
          () => find.text('未更改保护，请检查当前主密码或重新打开设置').evaluate().isNotEmpty,
        );
        expect(
          repository.requiresSensitiveAuthentication(
            SensitiveAction.credentialEdit,
          ),
          true,
        );
        await change(
          'current-password',
          () => !repository.requiresSensitiveAuthentication(
            SensitiveAction.credentialEdit,
          ),
        );
        expect(
          repository.requiresSensitiveAuthentication(
            SensitiveAction.credentialEdit,
          ),
          false,
        );
        final reopened = Repository(directory, repository.key);
        await tester.runAsync(reopened.load);
        expect(
          reopened.requiresSensitiveAuthentication(
            SensitiveAction.credentialEdit,
          ),
          false,
        );
        expect(
          reopened.requiresSensitiveAuthentication(
            SensitiveAction.secretReveal,
          ),
          true,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        await tester.runAsync(() => directory.delete(recursive: true));
      }
    },
  );
  group('sensitive authorization', () {
    late Directory directory;
    late Repository repository;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('salp-reauth-core-');
      repository = Repository(directory, Uint8List(32));
      repository.masterPassword = await MasterPassword.create(
        'current-password',
      );
      await repository.save();
    });
    tearDown(() => directory.delete(recursive: true));

    test('disabling one category needs the current password and survives encrypted reopen', () async {
      await expectLater(
        repository.setSensitiveAuthentication(
          SensitiveAction.credentialEdit,
          false,
          'wrong',
          repository.epoch,
        ),
        throwsStateError,
      );
      expect(
        repository.requiresSensitiveAuthentication(
          SensitiveAction.credentialEdit,
        ),
        true,
      );
      await repository.setSensitiveAuthentication(
        SensitiveAction.credentialEdit,
        false,
        'current-password',
        repository.epoch,
      );
      final reopened = Repository(directory, repository.key);
      await reopened.load();
      expect(
        reopened.requiresSensitiveAuthentication(
          SensitiveAction.credentialEdit,
        ),
        false,
      );
      expect(
        reopened.requiresSensitiveAuthentication(SensitiveAction.secretReveal),
        true,
      );
      expect(
        reopened.requiresSensitiveAuthentication(SensitiveAction.logView),
        true,
      );
      expect(
        reopened.requiresSensitiveAuthentication(SensitiveAction.mcpConfigure),
        true,
      );
      expect(reopened.syncEntries(), isEmpty);
      final grant = await reopened.authorizeSensitive(
        SensitiveAction.credentialEdit,
        authority: reopened.epoch,
      );
      expect(grant, returnsNormally);
      await expectLater(
        reopened.authorizeSensitive(
          SensitiveAction.secretReveal,
          authority: reopened.epoch,
        ),
        throwsStateError,
      );
    });

    test(
      'a stale settings window cannot disable a category after lock and unlock',
      () async {
        final authority = repository.epoch;
        repository.epoch += 2;
        await expectLater(
          repository.setSensitiveAuthentication(
            SensitiveAction.logView,
            false,
            'current-password',
            authority,
          ),
          throwsStateError,
        );
        expect(
          repository.requiresSensitiveAuthentication(SensitiveAction.logView),
          true,
        );
      },
    );

    test('locking during verification prevents a policy change', () async {
      final write = repository.setSensitiveAuthentication(
        SensitiveAction.logView,
        false,
        'current-password',
        repository.epoch,
      );
      repository.locked = true;
      repository.epoch++;
      await expectLater(write, throwsStateError);
      repository.locked = false;
      expect(
        repository.requiresSensitiveAuthentication(SensitiveAction.logView),
        true,
      );
      final reopened = Repository(directory, repository.key);
      await reopened.load();
      expect(
        reopened.requiresSensitiveAuthentication(SensitiveAction.logView),
        true,
      );
    });

    test(
      'failed persistence retains the protected policy in memory and on disk',
      () async {
        await Directory('${directory.path}/vault.pending').create();
        await expectLater(
          repository.setSensitiveAuthentication(
            SensitiveAction.secretReveal,
            false,
            'current-password',
            repository.epoch,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(
          repository.requiresSensitiveAuthentication(
            SensitiveAction.secretReveal,
          ),
          true,
        );
        final reopened = Repository(directory, repository.key);
        await reopened.load();
        expect(
          reopened.requiresSensitiveAuthentication(
            SensitiveAction.secretReveal,
          ),
          true,
        );
      },
    );

    test(
      'sensitive grants expire across lock, password or category changes',
      () async {
        final first = await repository.authorizeSensitive(
          SensitiveAction.secretReveal,
          password: 'current-password',
          authority: repository.epoch,
        );
        repository.epoch += 2;
        expect(first, throwsStateError);
        final second = await repository.authorizeSensitive(
          SensitiveAction.secretReveal,
          password: 'current-password',
          authority: repository.epoch,
        );
        await repository.setSensitiveAuthentication(
          SensitiveAction.secretReveal,
          false,
          'current-password',
          repository.epoch,
        );
        expect(second, throwsStateError);
        final third = await repository.authorizeSensitive(
          SensitiveAction.secretReveal,
          authority: repository.epoch,
        );
        repository.masterPassword = await MasterPassword.create(
          'replacement-password',
        );
        expect(third, throwsStateError);
      },
    );

    test('pure local use adds no password gate and cannot disable unconfigured protection', () async {
      repository.masterPassword = null;
      final grant = await repository.authorizeSensitive(
        SensitiveAction.credentialEdit,
        authority: repository.epoch,
      );
      expect(grant, returnsNormally);
      await expectLater(
        repository.setSensitiveAuthentication(
          SensitiveAction.credentialEdit,
          false,
          '',
          repository.epoch,
        ),
        throwsStateError,
      );
      expect(
        repository.sensitiveAuthentication.requires(
          SensitiveAction.credentialEdit,
        ),
        true,
      );
    });
  });
  test(
    'new local vaults retain protected defaults for every sensitive category',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-reauth-');
      try {
        final repository = Repository(directory, Uint8List(32));
        await repository.save();
        final bytes = await File('${directory.path}/vault.salp').readAsBytes();
        final data = jsonDecode(
          utf8.decode(VaultCipher().open(bytes, repository.key)),
        ) as Map;
        expect(data['sensitiveAuthentication'], {
          'credentialEdit': true,
          'secretReveal': true,
          'logView': true,
          'mcpConfigure': true,
        });
        expect(repository.syncEntries(), isEmpty);
        expect(
          utf8.decode(bytes, allowMalformed: true),
          isNot(contains('sensitiveAuthentication')),
        );
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'settings expose separate sensitive categories after a master password is set',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-reauth-ui-'),
      ))!;
      final repository = (await tester.runAsync(
        () async => Repository(directory, Uint8List(32)),
      ))!;
      repository.masterPassword = await tester.runAsync(
        () => MasterPassword.create('current-password'),
      );
      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: salpLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Workbench(repository: repository),
          ),
        );
        await tester.ensureVisible(
          find.byKey(const Key('library-nav-settings')),
        );
        await tester.tap(find.byKey(const Key('library-nav-settings')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings-section-security')));
        await tester.pumpAndSettle();
        expect(find.text('敏感操作再认证'), findsOneWidget);
        await tester.ensureVisible(find.text('配置敏感操作'));
        await tester.tap(find.text('配置敏感操作'));
        await tester.pumpAndSettle();
        expect(find.byType(SwitchListTile), findsNWidgets(4));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        await tester.runAsync(() => directory.delete(recursive: true));
      }
    },
  );
}
