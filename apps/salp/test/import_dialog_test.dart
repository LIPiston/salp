import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/host_import.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/import_dialog.dart';

import 'support/localized_app.dart';

final class _ChosenFile extends PlatformFile {
  _ChosenFile(this.file);
  final File file;
  @override
  Uri get uri => file.uri;
  @override
  String get name => file.uri.pathSegments.last;
  @override
  int? lengthSync() => file.lengthSync();
  @override
  Future<int?> length() => file.length();
  @override
  Future<Uint8List> readAsBytes() => file.readAsBytes();
  @override
  Stream<Uint8List> readAsByteStream() =>
      file.openRead().map(Uint8List.fromList);
  @override
  Never get xFile => throw UnimplementedError();
}

class _SelectedImport extends FilePickerPlatform {
  _SelectedImport(this.directory);
  final Directory directory;
  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => directory.uri;
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _ChosenFile(File('${directory.path}/config'));
}

void main() {
  testWidgets('NyaTerm preview and commit preserve Telnet from official type', (
    tester,
  ) async {
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-json-import-dialog-'),
    ))!;
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _SelectedImport(dir);
    final repo = Repository(dir, Uint8List(32));
    try {
      await tester.runAsync(
        () => File('${dir.path}/config').writeAsString(
          File('test/fixtures/import/nyaterm-v1.json').readAsStringSync(),
        ),
      );
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(body: ImportDialog(repository: repo)),
        ),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('NyaTerm').last);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('选择配置文件'));
        final deadline = DateTime.now().add(const Duration(seconds: 3));
        while (DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
          if (find.text('2 台主机可以导入').evaluate().isNotEmpty) break;
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('2 台主机可以导入'), findsOneWidget);
      expect(
        find.text('TELNET · router.example.com:23 · 跳板 0'),
        findsOneWidget,
      );
      expect(repo.hosts, isEmpty);
      await tester.runAsync(() async {
        await tester.tap(find.text('导入预览中的主机'));
        final deadline = DateTime.now().add(const Duration(seconds: 3));
        while (repo.hosts.isEmpty && DateTime.now().isBefore(deadline)) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      final router = repo.hosts.singleWhere(
        (host) => host.name == 'Lab router',
      );
      expect(router.protocol, Protocol.telnet);
      expect(router.port, 23);
      expect(repo.hosts.first.group, 'Production/Web');
      expect(tester.takeException(), isNull);
    } finally {
      FilePickerPlatform.instance = previous;
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets(
    'selected Include directory is previewed before import commits the expanded host',
    (tester) async {
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-import-dialog-'),
      );
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _SelectedImport(dir!);
      final repo = (await tester.runAsync(
        () async => Repository(dir, Uint8List(32)),
      ))!;
      try {
        await tester.runAsync(() async {
          await File('${dir.path}/config')
              .writeAsString('Include extra.conf\n');
          await File('${dir.path}/extra.conf').writeAsString(
            'Host imported\n HostName selected.test\n User deploy\n',
          );
        });
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(body: ImportDialog(repository: repo)),
          ),
        );
        await tester.tap(find.text('选择 Include 允许目录（可选）'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(find.text('选择配置文件'));
          final deadline = DateTime.now().add(const Duration(seconds: 3));
          while (DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
            if (find.text('1 台主机可以导入').evaluate().isNotEmpty) break;
          }
        });
        await tester.pumpAndSettle();
        expect(find.text('1 台主机可以导入'), findsOneWidget);
        expect(repo.hosts, isEmpty);
        await tester.runAsync(() async {
          await tester.tap(find.text('导入预览中的主机'));
          final deadline = DateTime.now().add(const Duration(seconds: 3));
          while (repo.hosts.isEmpty && DateTime.now().isBefore(deadline)) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(repo.hosts.single.address, 'selected.test');
        expect(repo.hosts.single.username, 'deploy');
        expect(tester.takeException(), isNull);
      } finally {
        FilePickerPlatform.instance = previous;
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => dir.delete(recursive: true));
      }
    },
  );

  testWidgets(
    'encrypted .nya previews credentials, asks for explicit confirmation, then commits',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-nya-import-dialog-'),
      ))!;
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _SelectedImport(dir);
      final repo = Repository(dir, Uint8List(32));
      try {
        await tester.runAsync(
          () => File('${dir.path}/config').writeAsBytes(
            File('test/fixtures/nya/backup_import_v3.nya').readAsBytesSync(),
          ),
        );
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(body: ImportDialog(repository: repo)),
          ),
        );
        await _selectNyaTerm(tester);
        await tester.runAsync(() async {
          await tester.tap(find.text('选择配置文件'));
          await _waitFor(
            tester,
            () => find.text('解锁 NyaTerm 备份').evaluate().isNotEmpty,
          );
        });
        await tester.enterText(
          find.byType(TextField),
          'fixture-import-password',
        );
        await tester.runAsync(() async {
          await tester.tap(find.text('确定'));
          await _waitFor(
            tester,
            () => find.text('3 台主机可以导入').evaluate().isNotEmpty,
          );
        });
        await tester.pumpAndSettle();
        expect(find.text('可导入 3 个凭据'), findsOneWidget);
        expect(find.text('fixture-import-inline-password'), findsNothing);
        expect(find.text('fixture-import-private-key'), findsNothing);
        expect(repo.hosts, isEmpty);

        // The credential notice is an explicit gate: cancelling changes nothing.
        await tester.runAsync(() async {
          await tester.tap(find.text('导入预览中的主机'));
          await _waitFor(
            tester,
            () => find.text('导入保存的凭据？').evaluate().isNotEmpty,
          );
        });
        await tester.runAsync(() async {
          await tester.tap(
            find.descendant(
              of: find.widgetWithText(AlertDialog, '导入保存的凭据？'),
              matching: find.text('取消'),
            ),
          );
        });
        await tester.pumpAndSettle();
        expect(repo.hosts, isEmpty);

        await tester.runAsync(() async {
          await tester.tap(find.text('导入预览中的主机'));
          await _waitFor(
            tester,
            () => find.text('导入保存的凭据？').evaluate().isNotEmpty,
          );
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('导入凭据'),
            ),
          );
          await _waitFor(tester, () => repo.hosts.length == 3);
        });
        await tester.pumpAndSettle();
        expect(repo.hosts.map((host) => host.name), [
          'Inline host',
          'Key host',
          'Account host',
        ]);
        expect(
          repo.credentials['conn-inline']!.password,
          'fixture-import-inline-password',
        );
        expect(
          repo.credentials['conn-key']!.privateKey,
          'fixture-import-private-key',
        );
        expect(
          repo.credentials['conn-key']!.passphrase,
          'fixture-import-passphrase',
        );
        expect(
          repo.credentials['conn-account']!.password,
          'fixture-import-account-password',
        );
        expect(repo.hosts.any((host) => host.name == 'Proxy host'), isFalse);
        expect(tester.takeException(), isNull);
      } finally {
        FilePickerPlatform.instance = previous;
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => dir.delete(recursive: true));
      }
    },
  );

  testWidgets('a wrong .nya password can be retried without leaking secrets', (
    tester,
  ) async {
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-nya-wrong-password-'),
    ))!;
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _SelectedImport(dir);
    final repo = Repository(dir, Uint8List(32));
    try {
      await tester.runAsync(
        () => File('${dir.path}/config').writeAsBytes(
          File('test/fixtures/nya/backup_import_v3.nya').readAsBytesSync(),
        ),
      );
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(body: ImportDialog(repository: repo)),
        ),
      );
      await _selectNyaTerm(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text('选择配置文件'));
        await _waitFor(
          tester,
          () => find.text('解锁 NyaTerm 备份').evaluate().isNotEmpty,
        );
      });
      await tester.enterText(find.byType(TextField), 'wrong-password');
      await tester.runAsync(() async {
        await tester.tap(find.text('确定'));
        await _waitFor(
          tester,
          () => find.text('密码不正确或无法打开该备份，请重试').evaluate().isNotEmpty,
        );
      });
      expect(find.text('wrong-password'), findsNothing);
      expect(find.text('fixture-import-inline-password'), findsNothing);
      await tester.enterText(find.byType(TextField), 'fixture-import-password');
      await tester.runAsync(() async {
        await tester.tap(find.text('确定'));
        await _waitFor(
          tester,
          () => find.text('3 台主机可以导入').evaluate().isNotEmpty,
        );
      });
      await tester.pumpAndSettle();
      expect(find.text('3 台主机可以导入'), findsOneWidget);
      expect(repo.hosts, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      FilePickerPlatform.instance = previous;
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('expired authority does not commit a previewed import', (
    tester,
  ) async {
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-import-expired-'),
    ))!;
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _SelectedImport(dir);
    final repo = Repository(dir, Uint8List(32));
    try {
      await tester.runAsync(
        () => File('${dir.path}/config').writeAsString(
          File('test/fixtures/import/nyaterm-v1.json').readAsStringSync(),
        ),
      );
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(body: ImportDialog(repository: repo)),
        ),
      );
      await _selectNyaTerm(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text('选择配置文件'));
        await _waitFor(
          tester,
          () => find.text('2 台主机可以导入').evaluate().isNotEmpty,
        );
      });
      repo.epoch++;
      await tester.runAsync(() async {
        await tester.tap(find.text('导入预览中的主机'));
        await _waitFor(
          tester,
          () => find.text('导入失败，现有配置已保留').evaluate().isNotEmpty,
        );
      });
      expect(repo.hosts, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      FilePickerPlatform.instance = previous;
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  test('applyImportPreview never overwrites existing hosts or credentials', () {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.hosts.add(
      Host(
        id: 'existing-id',
        name: 'Existing',
        address: '192.0.2.1',
        port: 22,
        username: 'root',
      ),
    );
    repo.credentials['existing-id'] = const Credential(
      password: 'old-password',
    );
    final preview = ImportPreview()
      ..hosts.addAll([
        Host(
          id: 'existing-id',
          name: 'Same id',
          address: '192.0.2.2',
          port: 22,
          username: 'root',
        ),
        Host(
          id: 'same-address',
          name: 'Same address',
          address: '192.0.2.1',
          port: 22,
          username: 'root',
        ),
        Host(
          id: 'new-with-password',
          name: 'New with password',
          address: '192.0.2.3',
          port: 22,
          username: 'root',
        ),
        Host(
          id: 'new-without-password',
          name: 'New without password',
          address: '192.0.2.4',
          port: 22,
          username: 'root',
        ),
      ]);
    preview.credentials['new-with-password'] = const Credential(
      password: 'new-password',
    );
    preview.credentials['new-without-password'] = const Credential();

    final added = applyImportPreview(repo, preview, ' (imported)');
    expect(added, 2);
    expect(repo.hosts.map((host) => host.id), [
      'existing-id',
      'new-with-password',
      'new-without-password',
    ]);
    expect(repo.credentials['existing-id']!.password, 'old-password');
    expect(repo.credentials['new-with-password']!.password, 'new-password');
    expect(repo.credentials.containsKey('new-without-password'), isFalse);
  });

  testWidgets(
    'legacy JSON import skips an existing endpoint without a stale-preview error',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-import-legacy-conflict-'),
      ))!;
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _SelectedImport(dir);
      final repo = Repository(dir, Uint8List(32));
      try {
        repo.hosts.add(
          Host(
            id: 'existing-router',
            name: 'Existing router',
            address: 'router.example.com',
            port: 23,
            username: 'root',
            protocol: Protocol.telnet,
          ),
        );
        repo.credentials['existing-router'] = const Credential(
          password: 'existing-secret',
        );
        await tester.runAsync(
          () => File('${dir.path}/config').writeAsString(
            File('test/fixtures/import/nyaterm-v1.json').readAsStringSync(),
          ),
        );
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(body: ImportDialog(repository: repo)),
          ),
        );
        await _selectNyaTerm(tester);
        await tester.runAsync(() async {
          await tester.tap(find.text('选择配置文件'));
          await _waitFor(
            tester,
            () => find.text('2 台主机可以导入').evaluate().isNotEmpty,
          );
        });
        await tester.runAsync(() async {
          await tester.tap(find.text('导入预览中的主机'));
          await _waitFor(tester, () => repo.hosts.length == 2);
        });
        await tester.pumpAndSettle();
        expect(repo.hosts.map((host) => host.name), ['Existing router', 'Web']);
        expect(
          repo.credentials['existing-router']!.password,
          'existing-secret',
        );
        expect(find.text('导入失败，现有配置已保留'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        FilePickerPlatform.instance = previous;
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => dir.delete(recursive: true));
      }
    },
  );

  testWidgets(
    '.nya commit is rejected when the repository changes after preview',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-nya-stale-commit-'),
      ))!;
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _SelectedImport(dir);
      final repo = Repository(dir, Uint8List(32));
      try {
        await tester.runAsync(
          () => File('${dir.path}/config').writeAsBytes(
            File('test/fixtures/nya/backup_import_v3.nya').readAsBytesSync(),
          ),
        );
        await tester.pumpWidget(
          localizedTestApp(
            home: Scaffold(body: ImportDialog(repository: repo)),
          ),
        );
        await _selectNyaTerm(tester);
        await tester.runAsync(() async {
          await tester.tap(find.text('选择配置文件'));
          await _waitFor(
            tester,
            () => find.text('解锁 NyaTerm 备份').evaluate().isNotEmpty,
          );
        });
        await tester.enterText(
          find.byType(TextField),
          'fixture-import-password',
        );
        await tester.runAsync(() async {
          await tester.tap(find.text('确定'));
          await _waitFor(
            tester,
            () => find.text('3 台主机可以导入').evaluate().isNotEmpty,
          );
        });
        // Simulate a concurrent edit that now collides with a previewed host.
        repo.hosts.add(
          Host(
            id: 'conn-inline',
            name: 'Appeared later',
            address: '192.0.2.101',
            port: 2222,
            username: 'root',
          ),
        );
        await tester.runAsync(() async {
          await tester.tap(find.text('导入预览中的主机'));
          await _waitFor(
            tester,
            () => find.text('导入保存的凭据？').evaluate().isNotEmpty,
          );
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('导入凭据'),
            ),
          );
          await _waitFor(
            tester,
            () => find.text('导入失败，现有配置已保留').evaluate().isNotEmpty,
          );
        });
        await tester.pumpAndSettle();
        expect(repo.hosts.map((host) => host.name), ['Appeared later']);
        expect(tester.takeException(), isNull);
      } finally {
        FilePickerPlatform.instance = previous;
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => dir.delete(recursive: true));
      }
    },
  );

  test('a stale preview is rejected instead of silently skipping hosts', () {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.hosts.add(
      Host(
        id: 'existing-id',
        name: 'Existing',
        address: '192.0.2.1',
        port: 22,
        username: 'root',
      ),
    );
    final preview = ImportPreview()
      ..hosts.add(
        Host(
          id: 'existing-id',
          name: 'Conflict',
          address: '192.0.2.2',
          port: 22,
          username: 'root',
        ),
      );
    expect(
      () => applyImportPreview(
        repo,
        preview,
        ' (imported)',
        failOnConflict: true,
      ),
      throwsA(isA<StateError>()),
    );
    expect(repo.hosts.single.id, 'existing-id');
  });
}

Future<void> _selectNyaTerm(WidgetTester tester) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('NyaTerm').last);
  await tester.pumpAndSettle();
}

Future<void> _waitFor(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('timed out waiting for the UI state');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await tester.pump();
  }
}
