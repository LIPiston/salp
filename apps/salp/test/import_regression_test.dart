import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/nya/nya_import.dart';
import 'package:salp/core/nya/nya_snapshot.dart';
import 'package:salp/core/nya/redb_reader.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';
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

NyaPortableSnapshot _snapshot(
  Map<String, dynamic> sessions, {
  Map<String, dynamic>? passwords,
}) {
  final docs = <String, String>{
    'sessions': jsonEncode(sessions),
    if (passwords != null) 'passwords': jsonEncode(passwords),
  };
  return NyaPortableSnapshot(
    format: NyaContainerFormat.nyaSnapV2,
    snapshot: PortableSnapshot(
      schemaVersion: 3,
      metaJson: '{}',
      entityDocs: docs,
      legacyJsonDocs: const {},
      legacyTextDocs: const {},
    ),
  );
}

Map<String, dynamic> _connection(
  String id,
  String name, {
  String host = '192.0.2.10',
  int port = 22,
  String username = 'deploy',
  Map<String, dynamic>? auth,
}) => {
  'id': id,
  'name': name,
  'type': 'ssh',
  'host': host,
  'port': port,
  'username': username,
  'auth': ?auth,
};

void main() {
  test(
    'background decode keeps the decoded snapshot and error codes',
    () async {
      final bytes = File('test/fixtures/nya/backup_import_v3.nya')
          .readAsBytesSync();

      final snapshot = await decodeNyaPortableSnapshotInBackground(
        bytes,
        'fixture-import-password',
      );
      expect(snapshot.format, NyaContainerFormat.nyaSnapV2);
      expect(snapshot.snapshot.entityDocs, isNotEmpty);

      await expectLater(
        decodeNyaPortableSnapshotInBackground(bytes, 'wrong-password'),
        throwsA(
          isA<NyaDecodeException>().having(
            (error) => error.code,
            'code',
            NyaDecodeErrorCode.authenticationFailed,
          ),
        ),
      );
    },
  );

  test(
    '.nya same-file duplicate endpoints skip the later host with a warning',
    () {
      final preview = parseNyaPortableSnapshot(
        _snapshot({
          'connections': [
            _connection('conn-first', 'First', host: '192.0.2.70', port: 2222),
            _connection(
              'conn-second',
              'Second',
              host: '192.0.2.70',
              port: 2222,
            ),
            _connection('conn-third', 'Third', host: '192.0.2.71', port: 2222),
          ],
        }),
        'unused-password',
      );

      expect(preview.hosts.map((host) => host.name), ['First', 'Third']);
      expect(
        preview.warnings,
        contains(
          appStrings.storageImportNyaHostConflict(
            appStrings.storageImportEntryContext(2),
          ),
        ),
      );
      expect(preview.warnings.join(), isNot(contains('unused-password')));
    },
  );

  test(
    '.nya referenced accounts with missing or empty passwords warn explicitly',
    () {
      for (final password in <Object?>[null, '', '   ']) {
        final preview = parseNyaPortableSnapshot(
          _snapshot(
            {
              'connections': [
                _connection(
                  'conn-account',
                  'Account',
                  auth: {'mode': 'password', 'account_id': 'account-1'},
                ),
              ],
            },
            passwords: {
              'passwords': [
                {
                  'id': 'account-1',
                  'username': 'account-user',
                  'password': ?password,
                },
              ],
            },
          ),
          'unused-password',
        );

        expect(preview.hosts.single.username, 'account-user');
        expect(preview.credentials, isEmpty);
        expect(
          preview.warnings,
          contains(
            appStrings.storageImportNyaAccountPasswordMissing(
              appStrings.storageImportEntryContext(1),
            ),
          ),
        );
        expect(preview.warnings.join(), isNot(contains('unused-password')));
      }
    },
  );

  test('.nya account references follow upstream account priority and username defaults', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        {
          'connections': [
            _connection(
              'conn-account-trim',
              'Trimmed account id',
              host: '192.0.2.200',
              username: 'conn-user',
              auth: {
                'mode': 'none',
                'account_id': '  account-a  ',
                'password_id': 'account-b',
              },
            ),
            _connection(
              'conn-account-empty',
              'Empty account id',
              host: '192.0.2.201',
              username: 'conn-user',
              auth: {
                'mode': 'none',
                'account_id': '',
                'password_id': 'account-b',
              },
            ),
            _connection(
              'conn-account-missing',
              'Missing account id',
              host: '192.0.2.202',
              username: 'conn-user',
              auth: {'mode': 'none', 'password_id': 'account-b'},
            ),
            _connection(
              'conn-default-null',
              'Default username source',
              host: '192.0.2.203',
              username: 'conn-user',
              auth: {'mode': 'none', 'account_id': 'account-a'},
            ),
            _connection(
              'conn-explicit-connection',
              'Explicit connection source',
              host: '192.0.2.204',
              username: 'conn-user',
              auth: {
                'mode': 'none',
                'account_id': 'account-a',
                'username_source': 'connection',
              },
            ),
            _connection(
              'conn-explicit-account',
              'Explicit account source',
              host: '192.0.2.205',
              username: 'conn-user',
              auth: {
                'mode': 'none',
                'account_id': 'account-a',
                'username_source': 'account',
              },
            ),
            _connection(
              'conn-blank-account-username',
              'Blank account username',
              host: '192.0.2.206',
              username: 'conn-user',
              auth: {'mode': 'none', 'account_id': 'account-blank'},
            ),
          ],
        },
        passwords: {
          'passwords': [
            {'id': 'account-a', 'username': '  user-a  '},
            {'id': 'account-b', 'username': 'user-b'},
            {'id': 'account-blank', 'username': '   '},
          ],
        },
      ),
      'unused-password',
    );

    String usernameOf(String id) =>
        preview.hosts.singleWhere((host) => host.id == id).username;

    expect(preview.hosts, hasLength(7));
    expect(usernameOf('conn-account-trim'), 'user-a');
    expect(usernameOf('conn-account-empty'), 'user-b');
    expect(usernameOf('conn-account-missing'), 'user-b');
    expect(usernameOf('conn-default-null'), 'user-a');
    expect(usernameOf('conn-explicit-connection'), 'conn-user');
    expect(usernameOf('conn-explicit-account'), 'user-a');
    expect(usernameOf('conn-blank-account-username'), 'conn-user');
    expect(preview.warnings.join(), isNot(contains('unused-password')));
  });

  for (final format in ['OpenSSH', 'WindTerm', 'NyaTerm']) {
    testWidgets(
      '$format re-import of an existing endpoint is not rejected as stale',
      (tester) async {
        final dir = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('salp-import-regression-'),
        ))!;
        final previous = FilePickerPlatform.instance;
        FilePickerPlatform.instance = _SelectedImport(dir);
        final repo = Repository(dir, Uint8List(32));
        try {
          await tester.runAsync(
            () => File('${dir.path}/config').writeAsString(_source(format)),
          );
          repo.hosts.add(
            Host(
              id: 'existing',
              name: 'Existing',
              address: '192.0.2.10',
              port: 22,
              username: 'root',
            ),
          );
          repo.credentials['existing'] = const Credential(
            password: 'keep-existing',
          );

          await tester.pumpWidget(
            localizedTestApp(
              home: Scaffold(body: ImportDialog(repository: repo)),
            ),
          );
          if (format != 'OpenSSH') {
            await tester.tap(find.byType(DropdownButtonFormField<String>));
            await tester.pumpAndSettle();
            await tester.tap(find.text(format).last);
            await tester.pumpAndSettle();
          }
          await tester.runAsync(() async {
            await tester.tap(find.text('选择配置文件'));
            await _waitFor(
              tester,
              () => find.text('1 台主机可以导入').evaluate().isNotEmpty,
            );
          });
          await tester.pumpAndSettle();
          expect(find.text('1 台主机可以导入'), findsOneWidget);

          final revision = repo.revision.value;
          await tester.runAsync(() async {
            await tester.tap(find.text('导入预览中的主机'));
            await _waitFor(
              tester,
              () =>
                  repo.revision.value != revision ||
                  find.text('导入失败，现有配置已保留').evaluate().isNotEmpty,
            );
          });
          await tester.pumpAndSettle();
          expect(find.text('导入失败，现有配置已保留'), findsNothing);
          expect(repo.revision.value, greaterThan(revision));
          expect(repo.hosts.single.id, 'existing');
          expect(repo.credentials['existing']!.password, 'keep-existing');
          expect(tester.takeException(), isNull);
        } finally {
          FilePickerPlatform.instance = previous;
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() => dir.delete(recursive: true));
        }
      },
    );
  }
}

String _source(String format) => switch (format) {
  'OpenSSH' => 'Host Existing\n  HostName 192.0.2.10\n  User root\n',
  'WindTerm' => jsonEncode([
    {
      'session.protocol': 'SSH',
      'session.target': 'root@192.0.2.10',
      'session.label': 'Existing',
      'session.port': 22,
    },
  ]),
  _ => jsonEncode({
    'version': 1,
    'sessions': [
      {
        'type': 'ssh',
        'name': 'Existing',
        'host': '192.0.2.10',
        'port': 22,
        'username': 'root',
      },
    ],
  }),
};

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
