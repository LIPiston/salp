import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/sftp_editor.dart';
import 'package:salp/core/sftp_session.dart';

import 'support/sftp_fixture.dart';

void main() {
  final fixturePath = Platform.environment['SALP_SSH_FIXTURE'];
  group(
    'editor with loopback SFTP',
    skip: fixturePath == null ? 'Needs local SSH fixture' : false,
    () {
      late SftpFixture fixture;
      late SftpSession session;
      late File source;
      late SftpEditorFile editor;
      setUp(() async {
        fixture = await SftpFixture.create(fixturePath!);
        session = SftpSession(fixture.host);
        await session.open(
          fixture.repo,
          (_, _, _, _) async => false,
          (_) async => null,
        );
        await session.goTo(fixture.remote);
        expect(session.directoryReady, isTrue);
        source = File('${fixture.remote}/readme.txt');
        editor = session.editorFile(session.entries.single);
      });
      tearDown(() async {
        await session.close();
        session.dispose();
        await fixture.close();
      });
      Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));
      Future<void> noStagingFiles() async => expect(
        await Directory(fixture.remote)
            .list()
            .where((e) => e.path.contains('.salp-editor-'))
            .toList(),
        isEmpty,
      );

      test(
        'save atomically replaces content, preserves mode and can save again',
        () async {
          await Process.run('chmod', ['640', source.path]);
          final original = await editor.read();
          final saved = await editor.save(
            original,
            bytes('const 中文 = "hello";\r\n'),
          );
          expect(await source.readAsString(), 'const 中文 = "hello";\r\n');
          expect(saved.attributes.mode?.value, original.attributes.mode?.value);
          final reread = await editor.read();
          expect(reread.sameRevision(saved), isTrue);
          await editor.save(saved, bytes(''));
          expect(await source.length(), 0);
          await noStagingFiles();
        },
      );

      test('same-size same-mtime change conflicts; explicit overwrite is checked again', () async {
        final original = await editor.read();
        final time = await source.lastModified();
        await source.writeAsString('remote-modified');
        await source.setLastModified(time);
        expect(await source.length(), original.bytes.length);
        SftpEditorSnapshot? conflict;
        try {
          await editor.save(original, bytes('my edit'));
          fail('must conflict');
        } on SftpEditorConflict catch (e) {
          conflict = e.remote;
        }
        expect(await source.readAsString(), 'remote-modified');
        await source.writeAsString('changed again');
        await expectLater(
          editor.save(conflict, bytes('my edit')),
          throwsA(isA<SftpEditorConflict>()),
        );
        final latest = await editor.read();
        await editor.save(latest, bytes('my edit'));
        expect(await source.readAsString(), 'my edit');
        await noStagingFiles();
      });

      test(
        'change during staging is detected and staging file is cleaned',
        () async {
          final baseline = await editor.read();
          var reads = 0;
          final raced = _BeforeReadFile(editor, () async {
            if (++reads == 2) await source.writeAsString('external change');
          });
          await expectLater(
            raced.save(baseline, bytes('mine')),
            throwsA(isA<SftpEditorConflict>()),
          );
          expect(await source.readAsString(), 'external change');
          await noStagingFiles();
        },
      );

      test(
        'deleted or symlink replacement never recreates or edits the target',
        () async {
          final baseline = await editor.read();
          await source.delete();
          await expectLater(
            editor.save(baseline, bytes('mine')),
            throwsA(anything),
          );
          expect(await source.exists(), isFalse);
          final other = await File('${fixture.remote}/other')
              .writeAsString('untouched');
          await Link(source.path).create(other.path);
          await expectLater(
            editor.save(baseline, bytes('mine')),
            throwsA(anything),
          );
          expect(await other.readAsString(), 'untouched');
          await noStagingFiles();
        },
      );

      test('navigation and lock invalidate an existing editor', () async {
        final baseline = await editor.read();
        await session.parent();
        await expectLater(
          editor.save(baseline, bytes('mine')),
          throwsA(anything),
        );
        await session.goTo(fixture.remote);
        editor = session.editorFile(session.entries.single);
        session.setLocked(true);
        session.setLocked(false);
        await expectLater(editor.read(), throwsA(anything));
        expect(await source.readAsString(), 'remote-original');
      });

      test(
        'size limit applies to opening and saving without modifying source',
        () async {
          final baseline = await editor.read();
          await expectLater(
            editor.save(baseline, Uint8List(sftpEditorLimit + 1)),
            throwsA(anything),
          );
          expect(await source.readAsString(), 'remote-original');
          await source.writeAsBytes(Uint8List(sftpEditorLimit + 1));
          await expectLater(editor.read(), throwsA(anything));
        },
      );
    },
  );
}

class _BeforeReadFile extends SftpEditorFile {
  _BeforeReadFile(SftpEditorFile original, this.beforeRead)
    : super(original.client, original.path, original.check);
  final Future<void> Function() beforeRead;
  @override
  Future<SftpEditorSnapshot> read() async {
    await beforeRead();
    return super.read();
  }
}
