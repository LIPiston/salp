import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/sftp_session.dart';

import 'support/memory_sftp.dart';

SftpName entry([List<int> name = const [102]]) => SftpName.bytes(
  filenameBytes: Uint8List.fromList(name),
  longnameBytes: Uint8List(0),
  attr: SftpFileAttrs(mode: SftpFileMode.value(0x8000)),
);

Future<void> finished(MemorySession source) async {
  for (var i = 0; i < 1000; i++) {
    if (source.jobs.every(
      (j) =>
          j.state != TransferState.queued && j.state != TransferState.running,
    )) {
      return;
    }
    await Future<void>.delayed(Duration.zero);
  }
  fail('Transfer did not finish');
}

void main() {
  late MemorySession source, target;
  setUp(() {
    source = MemorySession('source');
    target = MemorySession('target');
  });
  tearDown(() async {
    await source.close();
    await target.close();
    source.dispose();
    target.dispose();
  });

  test(
    'streams large byte-exact filenames with progress and refresh',
    () async {
      final file = entry([255, 102]);
      final bytes = Uint8List.fromList(List.generate(300000, (i) => i % 251));
      source.memory.files[source.key(file.filenameBytes)] = bytes;
      source.transferTo(target, [file], (_) async => ConflictChoice.skip);
      await finished(source);
      expect(source.jobs.single.state, TransferState.complete);
      expect(source.jobs.single.bytes, bytes.length);
      expect(source.jobs.single.total, bytes.length);
      expect(target.memory.files[target.key(file.filenameBytes)], bytes);
      expect(source.memory.reads, greaterThan(2));
      expect(target.memory.largestWrite, lessThanOrEqualTo(32768));
      expect(target.refreshes, 1);
    },
  );

  for (final choice in ConflictChoice.values) {
    test('conflict $choice preserves original', () async {
      final file = entry();
      source.memory.files[source.key(file.filenameBytes)] = Uint8List.fromList([
        1,
        2,
      ]);
      target.memory.files[target.key(file.filenameBytes)] = Uint8List.fromList([
        9,
      ]);
      var prompts = 0;
      source.transferTo(target, [file], (_) async {
        prompts++;
        return choice;
      });
      await finished(source);
      expect(prompts, 1);
      expect(target.memory.files[target.key(file.filenameBytes)], [9]);
      expect(target.memory.files.length, choice == ConflictChoice.skip ? 1 : 2);
      expect(
        source.jobs.single.state,
        choice == ConflictChoice.skip
            ? TransferState.cancelled
            : TransferState.complete,
      );
    });
  }

  for (final side in ['source', 'target']) {
    for (final operation in ['lock', 'close', 'cancel']) {
      test(
        '$side $operation interrupts stream and removes partial file',
        () async {
          final file = entry();
          source.memory.files[source.key(file.filenameBytes)] = Uint8List(
            100000,
          );
          final affected = side == 'source' ? source : target;
          target.memory.afterWrite = () {
            if (operation == 'lock') {
              affected.setLocked(true);
              affected.setLocked(false);
            }
            if (operation == 'close') unawaited(affected.close());
            if (operation == 'cancel') source.cancel(source.jobs.single);
          };
          source.transferTo(target, [file], (_) async => ConflictChoice.skip);
          await finished(source);
          expect(source.jobs.single.state, isNot(TransferState.complete));
          expect(target.memory.files, isEmpty);
          expect(source.memory.reads, lessThan(4));
        },
      );
    }
  }

  test(
    'lock/unlock during conflict prompt revokes write and stale retry',
    () async {
      final file = entry();
      source.memory.files[source.key(file.filenameBytes)] = Uint8List.fromList([
        1,
      ]);
      target.memory.files[target.key(file.filenameBytes)] = Uint8List.fromList([
        9,
      ]);
      source.transferTo(target, [file], (_) async {
        target.setLocked(true);
        target.setLocked(false);
        return ConflictChoice.keepBoth;
      });
      await finished(source);
      source.retry(source.jobs.single);
      await finished(source);
      expect(target.memory.writes, 0);
      expect(target.memory.files.length, 1);
      expect(source.jobs.single.state, isNot(TransferState.complete));
    },
  );

  test('destination created at commit is never overwritten', () async {
    final file = entry();
    source.memory.files[source.key(file.filenameBytes)] = Uint8List.fromList([
      1,
    ]);
    target.memory.race = true;
    source.transferTo(target, [file], (_) async => ConflictChoice.skip);
    await finished(source);
    expect(source.jobs.single.state, TransferState.failed);
    expect(target.memory.files.values.single, [99]);
  });

  test('unavailable sessions and symlinks cannot enqueue', () {
    target.setLocked(true);
    expect(
      () => source.transferTo(target, [
        entry(),
      ], (_) async => ConflictChoice.skip),
      throwsStateError,
    );
    target.setLocked(false);
    final link = SftpName(
      filename: 'link',
      longname: '',
      attr: SftpFileAttrs(mode: SftpFileMode.value(0xa000)),
    );
    expect(
      () => source.transferTo(target, [link], (_) async => ConflictChoice.skip),
      throwsStateError,
    );
    expect(source.jobs, isEmpty);
  });
}
