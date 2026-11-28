import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/sftp_browser.dart';

SftpName entry(String name, int mode, int size, int modified) => SftpName(
  filename: name,
  longname: name,
  attr: SftpFileAttrs(
    mode: SftpFileMode.value(mode),
    size: size,
    modifyTime: modified,
  ),
);

void main() {
  test(
    'literal case-insensitive filtering does not mutate the remote listing',
    () {
      final entries = [
        entry('z', 0x8000, 20, 2),
        entry('[PROD]中文.txt', 0x8000, 30, 3),
        entry('prod.txt', 0x8000, 10, 1),
      ];
      final filtered = browseSftpEntries(entries, query: '[prod]');
      expect(filtered.map((e) => e.filename), ['[PROD]中文.txt']);
      expect(entries.map((e) => e.filename), ['z', '[PROD]中文.txt', 'prod.txt']);
    },
  );
  test('newest sort keeps directories first with unknown metadata last', () {
    final entries = [
      entry('old.txt', 0x8000, 300, 1),
      entry('folder', 0x4000, 0, 0),
      SftpName(filename: 'unknown.txt', longname: '', attr: SftpFileAttrs()),
      entry('new.txt', 0x8000, 1, 10),
    ];
    final result = browseSftpEntries(
      entries,
      sort: SftpSort.modified,
      ascending: false,
    );
    expect(result.map((e) => e.filename), [
      'folder',
      'new.txt',
      'old.txt',
      'unknown.txt',
    ]);
  });
  test('selection keys distinguish raw bytes from escaped display names', () {
    final raw = SftpName.bytes(
      filenameBytes: Uint8List.fromList([128]),
      longnameBytes: Uint8List(0),
      attr: SftpFileAttrs(),
    );
    final text = entry(r'\x80', 0x8000, 0, 0);
    expect(sftpEntryKey(raw), 'gA==');
    expect(sftpEntryKey(text), 'XHg4MA==');
  });
  test('download selection excludes directories links and device files', () {
    for (final mode in [0x4000, 0xa000, 0x1000, 0x2000, 0xc000]) {
      expect(canDownloadEntry(entry('special', mode, 0, 0)), isFalse);
    }
    expect(canDownloadEntry(entry('normal', 0x8000, 0, 0)), isTrue);
  });
}
