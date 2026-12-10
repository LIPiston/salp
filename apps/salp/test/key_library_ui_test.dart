import 'dart:io';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/ssh_key.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/dialogs.dart';
import 'package:salp/ui/key_inventory.dart';
import 'package:salp/ui/key_editor.dart';

import 'support/key_fixture.dart';
import 'support/localized_app.dart';
import 'support/selected_key_file.dart';

Future<void> committed(bool Function() condition) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (!condition() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(condition(), true);
}

Future<void> pumpCommitted(
  WidgetTester tester,
  bool Function() condition,
) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (!condition() && DateTime.now().isBefore(end)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(condition(), true);
}

void main() {
  Future<Repository> setup(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('salp-key-ui-');
    addTearDown(() => dir.deleteSync(recursive: true));
    return (await tester.runAsync(() async => Repository(dir, Uint8List(32))))!;
  }

  testWidgets(
    'generate, persist and copy a public key without exposing private material',
    (tester) async {
      final repo = await setup(tester);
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
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(SalpRepositoryApp(repository: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-keys')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('key-generate')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('key-private')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('key-name')),
        'Generated deployment',
      );
      await tester.enterText(
        find.byKey(const Key('key-passphrase')),
        'test-generated-passphrase',
      );
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('key-save')));
        await committed(() => repo.sshKeys.isNotEmpty);
      });
      await tester.pumpAndSettle();
      expect(repo.sshKeys.single.algorithm, 'ssh-ed25519');
      expect(find.textContaining('BEGIN OPENSSH'), findsNothing);
      expect(find.text('test-generated-passphrase'), findsNothing);
      final copy = find.byKey(const Key('key-copy-public'));
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(copied, repo.sshKeys.single.publicKey);
      await tester.runAsync(() async {
        final reloaded = Repository(repo.directory, Uint8List(32));
        await reloaded.load();
        expect(reloaded.sshKeys.single.toJson(), repo.sshKeys.single.toJson());
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('locking during generation prevents its later save', (
    tester,
  ) async {
    final repo = await setup(tester);
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: KeyInventory(repository: repo, onEdit: (_) async {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('key-generate')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('key-name')), 'Must not save');
    final editor = tester.state<KeyEditorState>(find.byType(KeyEditor));
    await tester.runAsync(() async {
      final saving = editor.save();
      expect(editor.busy, true);
      repo.locked = true;
      repo.epoch++;
      await saving;
    });
    await tester.pumpAndSettle();
    expect(repo.sshKeys, isEmpty);
    expect(File('${repo.directory.path}/vault.salp').existsSync(), false);
    expect(editor.pem.text, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('linked host opens its visible editor in the host section', (
    tester,
  ) async {
    final repo = await setup(tester);
    await tester.runAsync(() async {
      await repo.saveSshKey(
        await SavedSshKey.parse(
          id: 'shared',
          name: 'Original',
          privateKey: testPrivateKey,
        ),
        repo.epoch,
      );
      await repo.upsert(
        Host(id: 'one', name: 'Linked host', address: 'one.example'),
        const Credential(keyId: 'shared'),
      );
    });
    await tester.pumpWidget(SalpRepositoryApp(repository: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-nav-keys')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('key-card-shared')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Linked host'));
    await tester.tap(find.text('Linked host'));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    expect(tester.widget<HostEditor>(find.byType(HostEditor)).host?.id, 'one');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'linked host navigation discards a dirty key draft only after confirmation',
    (tester) async {
      final repo = await setup(tester);
      await tester.runAsync(() async {
        await repo.saveSshKey(
          await SavedSshKey.parse(
            id: 'shared',
            name: 'Original',
            privateKey: testPrivateKey,
          ),
          repo.epoch,
        );
        await repo.upsert(
          Host(id: 'one', name: 'Linked host', address: 'one.example'),
          const Credential(keyId: 'shared'),
        );
      });
      var opened = 0;
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: KeyInventory(
              repository: repo,
              onEdit: (_) async {
                opened++;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('key-card-shared')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('key-name')), 'Unsaved');
      await tester.ensureVisible(find.text('Linked host'));
      await tester.tap(find.text('Linked host'));
      await tester.pumpAndSettle();
      expect(opened, 0);
      expect(find.text('放弃密钥修改？'), findsOneWidget);
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(find.byKey(const Key('key-name')), findsNothing);
      expect(repo.sshKeys.single.name, 'Original');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'file import reads selected bytes and lock invalidates a late picker',
    (tester) async {
      final repo = await setup(tester);
      final file = File('${repo.directory.path}/id_ed25519')
        ..writeAsStringSync(testPrivateKey);
      final original = FilePickerPlatform.instance;
      addTearDown(() => FilePickerPlatform.instance = original);
      var selection = Completer<List<PlatformFile>>();
      FilePickerPlatform.instance = SelectedKeyPicker(selection.future);
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: KeyInventory(repository: repo, onEdit: (_) async {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('key-import')));
      await tester.pumpAndSettle();
      selection.complete([SelectedKeyFile(file)]);
      await tester.pumpAndSettle();
      await pumpCommitted(
        tester,
        () => tester
            .widget<TextField>(find.byKey(const Key('key-private')))
            .controller!
            .text
            .isNotEmpty,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('key-private')))
            .controller!
            .text,
        testPrivateKey,
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('key-save')));
        await committed(() => repo.sshKeys.isNotEmpty);
      });
      await tester.pumpAndSettle();
      expect(repo.sshKeys.single.name, 'id_ed25519');
      selection = Completer<List<PlatformFile>>();
      FilePickerPlatform.instance = SelectedKeyPicker(selection.future);
      await tester.tap(find.byKey(const Key('key-import-file')));
      await tester.pumpAndSettle();
      repo.locked = true;
      repo.epoch++;
      selection.complete([SelectedKeyFile(file)]);
      await tester.pumpAndSettle();
      await pumpCommitted(
        tester,
        () => !tester.state<KeyEditorState>(find.byType(KeyEditor)).busy,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('key-private')))
            .controller!
            .text,
        isEmpty,
      );
      expect(repo.sshKeys, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'new key sidebar keeps draft across resize and navigation; save, rename, delete',
    (tester) async {
      final repo = await setup(tester);
      await tester.pumpWidget(SalpRepositoryApp(repository: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-keys')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('key-new')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('key-name')),
        'Shared development',
      );
      await tester.enterText(
        find.byKey(const Key('key-private')),
        testPrivateKey,
      );
      await tester.tap(find.byKey(const Key('library-nav-hosts')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-keys')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('Shared development'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('key-save')));
        await committed(() => repo.sshKeys.isNotEmpty);
      });
      await tester.pumpAndSettle();
      expect(repo.sshKeys.single.privateKey, testPrivateKey);
      expect(find.textContaining('BEGIN OPENSSH'), findsNothing);
      await tester.enterText(find.byKey(const Key('key-name')), 'Renamed');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('key-save')));
        await committed(() => repo.sshKeys.single.name == 'Renamed');
      });
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('key-editor-close')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1280, 900);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('key-delete-${repo.sshKeys.single.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      await pumpCommitted(tester, () => repo.sshKeys.isEmpty);
      await tester.pumpAndSettle();
      expect(find.textContaining('BEGIN OPENSSH'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'host editor stores only the shared key reference; cards never reveal PEM',
    (tester) async {
      final repo = await setup(tester);
      await tester.runAsync(() async {
        await repo.saveSshKey(
          await SavedSshKey.parse(
            id: 'shared',
            name: 'Shared key',
            privateKey: testPrivateKey,
          ),
          repo.epoch,
        );
      });
      final host = Host(id: 'one', name: 'One', address: 'one.example');
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: HostEditor(repository: repo, host: host, embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final selector = find.byKey(const Key('host-saved-key'));
      await tester.ensureVisible(selector);
      await tester.pumpAndSettle();
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shared key').last);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.state<HostEditorState>(find.byType(HostEditor)).save();
      });
      expect(repo.credentials['one']!.keyId, 'shared');
      expect(repo.credentials['one']!.privateKey, isEmpty);
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: KeyInventory(repository: repo, onEdit: (_) async {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Shared key'), findsOneWidget);
      expect(find.textContaining('BEGIN OPENSSH'), findsNothing);
      await tester.tap(find.byKey(const Key('key-delete-shared')));
      await tester.pumpAndSettle();
      expect(repo.sshKeys, hasLength(1));
      expect(find.textContaining('先移除'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
