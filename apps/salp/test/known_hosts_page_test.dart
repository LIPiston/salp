import 'dart:io';
import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/known_hosts_page.dart';

import 'support/selected_key_file.dart';
import 'key_library_ui_test.dart' show pumpCommitted;

class _FailingRepository extends Repository {
  _FailingRepository(super.directory, super.key);

  @override
  Future<void> update(
    void Function(Repository draft) change, {
    int? authority,
    void Function()? authorize,
  }) async {
    throw StateError('simulated write failure');
  }
}

Widget page(Repository repository) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: KnownHostsPage(repository: repository)),
);

void main() {
  testWidgets(
    'preview chooses a single key per endpoint and confirms replacement',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final directory = Directory.systemTemp.createTempSync('salp-known-ui-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      repo.knownHosts['[conflict.test]:22'] = 'ssh-ed25519 SHA256:old';
      const zero =
          'AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      const one =
          'AAAAC3NzaC1lZDI1NTE5AAAAIAEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEB';
      final file = File('${directory.path}/known_hosts')
        ..writeAsStringSync('''
new.test ssh-ed25519 $zero
conflict.test ssh-ed25519 $zero
conflict.test ssh-ed25519 $one
|1|hashed ssh-ed25519 $zero
''');
      final original = FilePickerPlatform.instance;
      addTearDown(() => FilePickerPlatform.instance = original);
      FilePickerPlatform.instance = SelectedKeyPicker(
        Future.value([SelectedKeyFile(file)]),
      );
      await tester.pumpWidget(page(repo));
      await tester.pump();
      await tester.tap(find.byKey(const Key('known-hosts-import')));
      await pumpCommitted(
        tester,
        () =>
            find.byKey(const Key('known-import-dialog')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      final fresh = find.byKey(
        const ValueKey(
          'known-import-[new.test]:22-SHA256:kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk',
        ),
      );
      final old = find.byKey(
        const ValueKey(
          'known-import-[conflict.test]:22-SHA256:kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk',
        ),
      );
      final replacement = find.byKey(
        const ValueKey(
          'known-import-[conflict.test]:22-SHA256:RXm/ruZ0eTzRXKwi1AQEDynB0VgHQ2ac9KPSFdf/YnA',
        ),
      );
      expect(tester.widget<CheckboxListTile>(fresh).value, true);
      expect(tester.widget<CheckboxListTile>(old).value, false);
      expect(tester.widget<CheckboxListTile>(replacement).value, false);
      await tester.ensureVisible(old);
      await tester.tap(
        find.descendant(of: old, matching: find.byType(Checkbox)),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(old).value, true);
      expect(tester.widget<CheckboxListTile>(replacement).value, false);
      await tester.ensureVisible(replacement);
      await tester.tap(
        find.descendant(of: replacement, matching: find.byType(Checkbox)),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(old).value, false);
      expect(tester.widget<CheckboxListTile>(replacement).value, true);
      await tester.tap(find.widgetWithText(FilledButton, '导入所选'));
      await tester.pumpAndSettle();
      expect(find.text('替换所选主机信任？'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '取消').last);
      await tester.pumpAndSettle();
      expect(repo.knownHosts, {'[conflict.test]:22': 'ssh-ed25519 SHA256:old'});
      await tester.tap(find.widgetWithText(FilledButton, '导入所选'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await pumpCommitted(
        tester,
        () => repo.knownHosts.containsKey('[new.test]:22'),
      );
      await tester.pumpAndSettle();
      expect(
        repo.knownHosts['[new.test]:22'],
        endsWith('kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk'),
      );
      expect(
        repo.knownHosts['[conflict.test]:22'],
        isNot(endsWith('kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk')),
      );
      await tester.runAsync(() async {
        final reopened = Repository(directory, Uint8List(32));
        await reopened.load();
        expect(reopened.knownHosts, repo.knownHosts);
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('late file selection after lock never opens a trust preview', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-known-locked-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    final original = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = original);
    final result = Completer<List<PlatformFile>>();
    final picker = SelectedKeyPicker(result.future);
    FilePickerPlatform.instance = picker;
    await tester.pumpWidget(page(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('known-hosts-import')));
    await tester.pump();
    expect(picker.opened, true);
    repo.epoch++;
    repo.locked = true;
    result.complete([]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('known-import-dialog')), findsNothing);
    expect(repo.knownHosts, isEmpty);
    expect(File('${directory.path}/vault.salp').existsSync(), false);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'ambiguous new endpoint requires choosing a candidate; stale preview cannot save',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'salp-known-stale-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      final file = File('${directory.path}/known_hosts')
        ..writeAsStringSync('''
new.test ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
new.test ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEB
''');
      final original = FilePickerPlatform.instance;
      addTearDown(() => FilePickerPlatform.instance = original);
      FilePickerPlatform.instance = SelectedKeyPicker(
        Future.value([SelectedKeyFile(file)]),
      );
      await tester.pumpWidget(page(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('known-hosts-import')));
      await pumpCommitted(
        tester,
        () =>
            find.byKey(const Key('known-import-dialog')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      final tiles = find.byType(CheckboxListTile);
      expect(tester.widget<CheckboxListTile>(tiles.first).value, false);
      expect(tester.widget<CheckboxListTile>(tiles.last).value, false);
      await tester.tap(
        find.descendant(of: tiles.first, matching: find.byType(Checkbox)),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => repo.update(
          (draft) =>
              draft.knownHosts['[new.test]:22'] = 'ssh-ed25519 SHA256:changed',
        ),
      );
      await tester.tap(find.widgetWithText(FilledButton, '导入所选'));
      await pumpCommitted(
        tester,
        () => find.byType(SnackBar).evaluate().isNotEmpty,
      );
      expect(repo.knownHosts['[new.test]:22'], 'ssh-ed25519 SHA256:changed');
      expect(find.byKey(const Key('known-import-dialog')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('lists endpoint, algorithm and fingerprint and filters them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.hosts.add(
      Host(id: 'dev', name: '开发主机', address: '127.0.0.1', port: 39583),
    );
    repo.knownHosts['[127.0.0.1]:39583'] = 'ssh-ed25519 SHA256:AAAABBBBCCCC';
    repo.knownHosts['[127.0.0.1]:22'] = 'ssh-rsa SHA256:DDDDEEEEFFFF';

    await tester.pumpWidget(page(repo));
    await tester.pumpAndSettle();

    expect(find.text('已知主机'), findsOneWidget);
    expect(find.text('2 个 pin'), findsOneWidget);
    expect(find.text('开发主机'), findsOneWidget);
    expect(find.text('[127.0.0.1]:39583'), findsOneWidget);
    expect(find.text('ssh-ed25519'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('known-host-card-[127.0.0.1]:39583')),
    );
    await tester.pumpAndSettle();
    expect(find.text('SHA256:AAAABBBBCCCC'), findsOneWidget);
    expect(find.byKey(const Key('known-host-details')), findsOneWidget);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.tap(find.widgetWithText(OutlinedButton, '复制公开指纹'));
    await tester.pump();
    expect(copied, 'SHA256:AAAABBBBCCCC');
    expect(find.text('已复制公开指纹'), findsOneWidget);

    await tester.tap(find.byKey(const Key('known-host-details-close')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('known-hosts-search')), 'DDDD');
    await tester.pump();
    expect(find.text('开发主机'), findsNothing);
    expect(find.text('[127.0.0.1]:22'), findsOneWidget);
    expect(find.text('SHA256:AAAABBBBCCCC'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('known-hosts-search')),
      'no-such-host',
    );
    await tester.pump();
    expect(find.text('没有匹配的信任记录'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('removal asks for credentialEdit authorization before deleting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final master = await tester.runAsync(
      () => MasterPassword.create('correct-password'),
    );
    repo.masterPassword = master;
    repo.knownHosts['[127.0.0.1]:39583'] = 'ssh-ed25519 SHA256:AAAABBBBCCCC';

    await tester.pumpWidget(page(repo));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('known-host-card-[127.0.0.1]:39583')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '移除信任记录'));
    await tester.pumpAndSettle();

    expect(find.text('移除已知主机信任？'), findsOneWidget);
    expect(find.textContaining('[127.0.0.1]:39583'), findsWidgets);
    expect(find.textContaining('下次连接该端点将重新要求信任'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();

    expect(find.text('修改凭据或主机信任前验证主密码'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(repo.knownHosts['[127.0.0.1]:39583'], isNotNull);
    expect(
      find.byKey(const Key('known-host-card-[127.0.0.1]:39583')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed transaction keeps the row and shows an error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FailingRepository(Directory.systemTemp, Uint8List(32));
    repo.knownHosts['[127.0.0.1]:39583'] = 'ssh-ed25519 SHA256:AAAABBBBCCCC';

    await tester.pumpWidget(page(repo));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('known-host-card-[127.0.0.1]:39583')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '移除信任记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('known-hosts-error')), findsOneWidget);
    expect(find.textContaining('记录已保留'), findsOneWidget);
    expect(
      find.byKey(const Key('known-host-card-[127.0.0.1]:39583')),
      findsOneWidget,
    );
    expect(repo.knownHosts['[127.0.0.1]:39583'], isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
