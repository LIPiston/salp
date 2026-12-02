import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/sftp_browser_state.dart';

void main() {
  void expectPath(String? actual, String expected) {
    expect(actual, isNotNull);
    expect(
      p.equals(actual!, expected),
      isTrue,
      reason: 'expected the same lexical path: $actual vs $expected',
    );
  }

  late Directory root;
  late LocalBrowser browser;
  late String rootPath;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('salp-local-browser-');
    await Directory(p.join(root.path, 'sub')).create();
    await File(p.join(root.path, 'sub', 'inside.txt')).writeAsString('inside');
    await File(p.join(root.path, 'plain.txt')).writeAsString('plain');
    await File(p.join(root.path, '.hidden.txt')).writeAsString('hidden');
    browser = LocalBrowser(initialDirectory: root.path);
    await browser.ensureLoaded();
    rootPath = browser.path!;
  });

  tearDown(() async {
    browser.dispose();
    await root.delete(recursive: true);
  });

  test(
    'lists only the current directory and classifies links without follow',
    () async {
      final target = await Directory('${root.path}/target').create();
      await File('${target.path}/nested.txt').writeAsString('nested');
      await Link('${root.path}/linked').create(target.path);

      await browser.refresh();

      final names = browser.entries.map((entry) => entry.name).toList();
      expect(names, containsAll(['sub', 'plain.txt', 'linked']));
      expect(names, isNot(contains('nested.txt')));
      final link = browser.entries.singleWhere(
        (entry) => entry.name == 'linked',
      );
      expect(link.kind, LocalEntryKind.link);
      expect(link.isDirectory, isFalse);
      expect(link.isFile, isFalse);
      await expectLater(browser.preview(link), throwsStateError);
      await expectLater(verifyLocalTransferSource(link.path), throwsStateError);
    },
  );

  test(
    'failed navigation keeps the last successful directory and entries',
    () async {
      await browser.open('${root.path}/sub');
      final subPath = browser.path!;
      final entries = List<LocalEntry>.from(browser.entries);
      await browser.open('${root.path}/missing');
      expect(browser.error, isNotNull);
      expectPath(browser.path, subPath);
      expect(browser.entries, entries);
      expect(browser.loading, isFalse);
      expect(browser.entries.single.name, 'inside.txt');
    },
  );

  test(
    'history, refresh and selection follow the remote browsing rules',
    () async {
      await browser.open('${root.path}/sub');
      final subPath = browser.path!;
      final inside = browser.entries.single;
      browser.selected.add(inside.path);
      await browser.refresh();
      expect(browser.selected, contains(inside.path));
      expect(browser.canGoBack, isTrue);

      await browser.goBack();
      expectPath(browser.path, rootPath);
      expect(browser.selected, isEmpty);
      expect(browser.canGoForward, isTrue);

      // Refreshing a past visit must not discard the forward branch.
      await browser.refresh();
      expectPath(browser.path, rootPath);
      expect(browser.canGoForward, isTrue, reason: 'refresh is not a visit');

      await browser.goForward();
      expectPath(browser.path, subPath);
      expect(browser.selected, isEmpty);
      await browser.refresh();
      expectPath(browser.path, subPath);
      expect(browser.canGoForward, isFalse);
      await browser.parent();
      expectPath(browser.path, rootPath);
      expect(browser.canGoForward, isFalse);
    },
  );

  test(
    'lexical canonicalization absorbs separator and dot-segment variants',
    () async {
      await browser.open(p.join(root.path, '.', 'sub'));
      expectPath(browser.path, p.join(root.path, 'sub'));
      expect(browser.entries.single.name, 'inside.txt');
      expect(browser.canGoBack, isTrue);
    },
  );

  test('enumeration stops at the configured limit and says so', () async {
    for (var i = 0; i < 5; i++) {
      await File('${root.path}/entry-$i.txt').writeAsString('$i');
    }
    browser.dispose();
    browser = LocalBrowser(initialDirectory: root.path, maxEntries: 3);
    await browser.ensureLoaded();
    expect(browser.entries, hasLength(3));
    expect(browser.noticeText, contains('3'));
  });

  test(
    'lock cancels a pending navigation and clears selection and capture',
    () async {
      final pending = browser.open('${root.path}/sub');
      final action = browser.captureAction();
      browser.setLocked(true);
      browser.setLocked(false);
      await pending;
      expectPath(browser.path, rootPath);
      expect(browser.loading, isFalse);
      expect(browser.selected, isEmpty);
      expect(action, throwsStateError);
      expect(browser.captureAction(), returnsNormally);
      await browser.open('${root.path}/sub');
      expectPath(browser.path, p.join(rootPath, 'sub'));
    },
  );

  test('preview bounds are enforced before reading a local file', () async {
    final small = browser.entries.singleWhere(
      (entry) => entry.name == 'plain.txt',
    );
    expect(await browser.preview(small), 'plain'.codeUnits);
    await File('${root.path}/large.bin')
        .writeAsBytes(List<int>.filled(1048577, 0));
    await browser.refresh();
    final large = browser.entries.singleWhere(
      (entry) => entry.name == 'large.bin',
    );
    await expectLater(browser.preview(large), throwsStateError);
  });

  test('local sorting filters hidden names and keeps directories first', () {
    final entries = [
      const LocalEntry(
        path: '/x/zeta',
        name: 'zeta',
        kind: LocalEntryKind.directory,
      ),
      const LocalEntry(
        path: '/x/b.txt',
        name: 'b.txt',
        kind: LocalEntryKind.file,
        size: 2,
      ),
      const LocalEntry(
        path: '/x/a.txt',
        name: 'a.txt',
        kind: LocalEntryKind.file,
        size: 1,
      ),
      const LocalEntry(
        path: '/x/.hidden',
        name: '.hidden',
        kind: LocalEntryKind.file,
      ),
    ];
    final visible = browseLocalEntries(
      entries,
      query: '.txt',
      showHidden: false,
      sort: SftpSort.size,
    );
    expect(visible.map((entry) => entry.name), ['a.txt', 'b.txt']);
    final all = browseLocalEntries(entries, showHidden: false);
    expect(all.first.name, 'zeta');
    expect(all.map((entry) => entry.name), isNot(contains('.hidden')));
  });
}
