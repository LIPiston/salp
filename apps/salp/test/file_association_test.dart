import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/file_association.dart';
import 'package:salp/core/repository.dart';

import 'appearance_repository_test.dart' show writeVault;

void main() {
  late Directory directory;
  late Repository repo;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('salp-associations-');
    repo = Repository(directory, Uint8List(32));
  });
  tearDown(() => directory.delete(recursive: true));

  test(
    'longest extension matches case-insensitively without matching folders',
    () {
      final text = FileAssociation(
        extension: '.txt',
        executable: '/bin/editor',
      );
      final tar = FileAssociation(
        extension: 'tar.gz',
        executable: '/bin/archive',
      );
      expect(FileAssociation.match([text, tar], 'report.TXT'), same(text));
      expect(FileAssociation.match([text, tar], '/tmp/file.tar.GZ'), same(tar));
      expect(FileAssociation.match([text], '/folder.txt/README'), isNull);
      expect(FileAssociation.match([text], '.txt'), isNull);
      expect(FileAssociation.match([text], 'text.txt.old'), isNull);
      for (final extension in ['', '*', '../txt', 'txt/png', 'txt exe']) {
        expect(
          () =>
              FileAssociation(extension: extension, executable: '/bin/editor'),
          throwsFormatException,
        );
      }
    },
  );

  test('associations reload encrypted, replace normalized extensions and stay local', () async {
    await repo.saveFileAssociation(
      FileAssociation(
        extension: 'TXT',
        executable: '/opt/Editor One',
        arguments: ['--new-window'],
      ),
      repo.epoch,
    );
    await repo.saveFileAssociation(
      FileAssociation(
        extension: '.txt',
        executable: '/opt/Editor Two',
        arguments: ['{file}'],
      ),
      repo.epoch,
    );
    final reopened = Repository(directory, repo.key);
    await reopened.load();
    expect(reopened.fileAssociations.single.extension, '.txt');
    expect(reopened.fileAssociations.single.executable, '/opt/Editor Two');
    expect(jsonEncode(reopened.syncEntries()), isNot(contains('Editor Two')));
    expect(
      latin1.decode(await File('${directory.path}/vault.salp').readAsBytes()),
      isNot(contains('Editor Two')),
    );
    await reopened.removeFileAssociation('.txt', reopened.epoch);
    await repo.load();
    expect(repo.fileAssociations, isEmpty);
  });

  test('failed and expired writes keep prior configuration; malformed records are skipped', () async {
    final first = FileAssociation(extension: 'txt', executable: '/opt/editor');
    await repo.saveFileAssociation(first, repo.epoch);
    await Directory('${directory.path}/vault.pending').create();
    await expectLater(
      repo.removeFileAssociation('.txt', repo.epoch),
      throwsA(isA<FileSystemException>()),
    );
    expect(repo.fileAssociations.single.executable, '/opt/editor');
    await Directory('${directory.path}/vault.pending').delete();
    final authority = repo.epoch++;
    await expectLater(
      repo.removeFileAssociation('.txt', authority),
      throwsStateError,
    );
    expect(repo.fileAssociations, hasLength(1));
    await writeVault(directory, repo.key, {
      'hosts': [],
      'credentials': {},
      'knownHosts': {},
      'fileAssociations': [
        null,
        {'extension': '*', 'executable': '/bin/editor'},
        first.toJson(),
      ],
    });
    await repo.load();
    expect(repo.fileAssociations.single.extension, '.txt');
  });

  test('actual process receives a spaced path literally; launch failures are reported', () async {
    final python = Platform.isWindows ? 'python' : 'python3';
    final source = File('${directory.path}/a ; touch unwanted.txt');
    await source.writeAsString('original');
    final output = '${directory.path}/received.json';
    final app = File('${directory.path}/capture app.py');
    await app.writeAsString(
      'import json,sys\nopen(sys.argv[1],"w").write(json.dumps(sys.argv[2:]))\n',
    );
    final association = FileAssociation(
      extension: 'txt',
      executable: python,
      arguments: [app.path, output, '--label=two words', '{file}'],
    );
    await association.open(source.path);
    expect(jsonDecode(await File(output).readAsString()), [
      '--label=two words',
      source.path,
    ]);
    expect(await File('${directory.path}/unwanted.txt').exists(), isFalse);
    await expectLater(
      FileAssociation(
        extension: 'txt',
        executable: File.fromUri(directory.uri.resolve('missing-editor')).path,
      ).open(source.path),
      throwsA(isA<ProcessException>()),
    );
    await expectLater(
      FileAssociation(
        extension: 'txt',
        executable: python,
        arguments: ['-c', 'import sys; sys.exit(7)'],
      ).open(source.path),
      throwsA(
        isA<ProcessException>().having((e) => e.errorCode, 'errorCode', 7),
      ),
    );
    await expectLater(
      association.open('${directory.path}/missing.txt'),
      throwsA(isA<FileSystemException>()),
    );
  });
}
