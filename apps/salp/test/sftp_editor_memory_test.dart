import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/sftp_editor.dart';

import 'support/sftp_editor_memory.dart';

void main() {
  Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));
  test(
    'save preserves permissions, exact UTF-8 bytes and supports a second save',
    () async {
      final client = EditorMemoryClient('const a = 1;\r\n');
      final file = client.editor();
      final baseline = await file.read();
      final saved = await file.save(baseline, bytes('\ufeffconst 中文 = 2;\r\n'));
      expect(saved.text, '\ufeffconst 中文 = 2;\r\n');
      expect(saved.attributes.mode?.value, baseline.attributes.mode?.value);
      expect((await file.read()).sameRevision(saved), isTrue);
      await file.save(saved, bytes(''));
      expect(client.remote.bytes, isEmpty);
      expect(client.renameCount, 2);
      expect(client.files.length, 1);
    },
  );
  test(
    'same-size same-timestamp replacement and a second overwrite race conflict',
    () async {
      final client = EditorMemoryClient('one');
      final file = client.editor();
      final baseline = await file.read();
      client.replace('two');
      await expectLater(
        file.save(baseline, bytes('mine')),
        throwsA(isA<SftpEditorConflict>()),
      );
      expect(utf8.decode(client.remote.bytes), 'two');
      final detected = await file.read();
      client.replace('six');
      await expectLater(
        file.save(detected, bytes('mine')),
        throwsA(isA<SftpEditorConflict>()),
      );
      expect(client.renameCount, 0);
    },
  );
  test(
    'a change during staging prevents replacement and removes temporary file',
    () async {
      final client = EditorMemoryClient('one');
      final file = client.editor();
      final baseline = await file.read();
      client.afterWrite = () => client.replace('external');
      await expectLater(
        file.save(baseline, bytes('mine')),
        throwsA(isA<SftpEditorConflict>()),
      );
      expect(utf8.decode(client.remote.bytes), 'external');
      expect(client.files.length, 1);
      expect(client.renameCount, 0);
    },
  );
  for (final failure in ['write', 'rename', 'authority']) {
    test('$failure failure keeps original and cleans staging file', () async {
      final client = EditorMemoryClient('one');
      var authorized = true;
      final file = client.editor(
        check: () {
          if (!authorized) throw StateError('expired');
        },
      );
      final baseline = await file.read();
      client.failWrite = failure == 'write';
      client.failRename = failure == 'rename';
      if (failure == 'authority') client.afterWrite = () => authorized = false;
      await expectLater(file.save(baseline, bytes('mine')), throwsA(anything));
      expect(utf8.decode(client.remote.bytes), 'one');
      expect(client.files.length, 1);
      expect(client.renameCount, 0);
    });
  }
  test('symlinks, oversized files and binary text are rejected', () async {
    final client = EditorMemoryClient('one');
    final file = client.editor();
    final baseline = await file.read();
    await expectLater(
      file.save(baseline, Uint8List(sftpEditorLimit + 1)),
      throwsA(anything),
    );
    client.remote.mode = 0xa1ff;
    await expectLater(file.read(), throwsA(anything));
    client.remote.mode = 0x81a0;
    client.remote.bytes = Uint8List(sftpEditorLimit + 1);
    await expectLater(file.read(), throwsA(anything));
    expect(
      () => SftpEditorSnapshot(bytes('a\u0000b'), baseline.attributes).text,
      throwsFormatException,
    );
    expect(
      () => SftpEditorSnapshot(
        Uint8List.fromList([255]),
        baseline.attributes,
      ).text,
      throwsFormatException,
    );
  });
}
