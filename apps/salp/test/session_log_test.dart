import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:salp/core/session_log.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/log_policy.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';

void main() {
  test('literal redaction preserves greedy matches for every streamed chunk boundary', () async {
    final dir = await Directory.systemTemp.createTemp('salp-redaction-chunks-');
    final key = Uint8List(32);
    final random = Random(20261125);
    final cases = <({List<String> secrets, String text})>[
      (secrets: ['ab', 'bcdef', 'cde'], text: 'abcdef'),
      (secrets: ['abc', 'abcdef', 'bc', 'ef'], text: 'abcdef abc'),
      (secrets: ['aaaaab', 'aaaac', 'aa'], text: 'aaaaaab aaaac'),
      (secrets: ['私密🔑', '🔑a', '密', 'a.*b'], text: 'a.*b 私密🔑a 私密🔑'),
      (secrets: ['abc', 'abc', '[REDACTED]'], text: 'abc[REDACTED]ab'),
    ];
    const alphabet = ['a', 'b', 'c', ' ', '私', '密', '🔑'];
    String word(int length) => List.generate(
      length,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    for (var i = 0; i < 30; i++) {
      final secrets = List.generate(8, (_) => word(1 + random.nextInt(6)));
      cases.add((
        secrets: secrets,
        text: '${word(30)}${secrets.join()}${word(30)}',
      ));
    }
    String reference(String text, List<String> secrets) {
      final result = StringBuffer();
      for (var offset = 0; offset < text.length;) {
        var length = 0;
        for (final secret in secrets) {
          if (secret.length > length && text.startsWith(secret, offset)) {
            length = secret.length;
          }
        }
        if (length > 0) {
          result.write('[REDACTED]');
          offset += length;
        } else {
          result.writeCharCode(text.codeUnitAt(offset++));
        }
      }
      return result.toString();
    }

    try {
      for (final sample in cases) {
        for (final unitChunks in [true, false]) {
          final log = await SessionLog.start(
            dir,
            key,
            policy: LogPolicy(redact: true, secrets: sample.secrets),
          );
          try {
            for (var offset = 0; offset < sample.text.length;) {
              final end = min(
                sample.text.length,
                offset + (unitChunks ? 1 : 1 + random.nextInt(9)),
              );
              expect(log.append(sample.text.substring(offset, end)), true);
              offset = end;
            }
          } finally {
            await log.close();
          }
          final actual = (await SessionLog.read(
            log.file,
            key,
          )).map((row) => row['text']).join();
          expect(actual, reference(sample.text, sample.secrets));
        }
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('long literal redaction stays responsive for repeated terminal output', () async {
    final dir = await Directory.systemTemp.createTemp('salp-redaction-work-');
    final key = Uint8List(32);
    final secrets = List.generate(
      32,
      (index) => '${'a' * 255}${String.fromCharCode(0x100 + index)}',
    );
    final text = 'a' * (1024 * 1024);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, secrets: secrets),
    );
    try {
      final elapsed = Stopwatch()..start();
      expect(log.append(text), true);
      await log.close();
      elapsed.stop();
      expect(
        elapsed.elapsed,
        lessThan(const Duration(seconds: 3)),
        reason:
            'valid literal policies must not block terminal output for seconds',
      );
      final rows = await SessionLog.read(log.file, key);
      expect(rows.map((row) => row['text']).join(), text);
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('concurrent writers share remaining directory capacity', () async {
    final dir = await Directory.systemTemp.createTemp('salp-shared-budget-');
    final key = Uint8List(32);
    final filler = await SessionLog.start(dir, key);
    final first = await SessionLog.start(dir, key);
    final second = await SessionLog.start(dir, key);
    try {
      final handle = await filler.file.open(mode: FileMode.append);
      await handle.truncate(64 * 1024 * 1024 - 256);
      await handle.close();
      await SessionLog.prune(dir);
      expect(first.append('a' * 100), true);
      expect(second.append('b' * 100), false);
      expect(
        await first.file.length() + await second.file.length(),
        lessThanOrEqualTo(256),
      );
      expect(
        (await SessionLog.read(first.file, key)).single['text'],
        'a' * 100,
      );
    } finally {
      await filler.close();
      await first.close();
      await second.close();
      await dir.delete(recursive: true);
    }
  });

  test('lowering total limit applies to sessions already recording', () async {
    final dir = await Directory.systemTemp.createTemp('salp-updated-budget-');
    final blocker = await SessionLog.start(dir, Uint8List(32));
    final writer = await SessionLog.start(dir, Uint8List(32));
    try {
      final handle = await blocker.file.open(mode: FileMode.append);
      await handle.truncate(32 * 1024 * 1024);
      await handle.close();
      await SessionLog.prune(
        dir,
        policy: LogPolicy(maxTotalBytes: 32 * 1024 * 1024),
      );
      expect(writer.append('must not exceed new cap'), false);
      expect(await blocker.file.exists(), true);
    } finally {
      await blocker.close();
      await writer.close();
      await dir.delete(recursive: true);
    }
  });

  test('configured retention applies only to inactive expired logs', () async {
    final dir = await Directory.systemTemp.createTemp('salp-short-retention-');
    addTearDown(() => dir.delete(recursive: true));
    final old = File('${dir.path}/old.salp-log');
    await old.writeAsString('old');
    await old.setLastModified(DateTime.now().subtract(const Duration(days: 2)));
    await SessionLog.prune(dir, policy: LogPolicy(retentionDays: 1));
    expect(await old.exists(), false);
  });

  test(
    'append stops at total budget without deleting another active log',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-active-budget-');
      final key = Uint8List(32);
      final blocker = await SessionLog.start(dir, key);
      final log = await SessionLog.start(dir, key);
      try {
        // Sparse allocation represents another active writer at the directory cap,
        // without encrypting 64 MiB just to exercise this allocation boundary.
        final handle = await blocker.file.open(mode: FileMode.append);
        await handle.truncate(64 * 1024 * 1024);
        await handle.close();
        await SessionLog.prune(dir);
        expect(log.append('new record'), false);
        expect(log.limited, true);
        expect(await blocker.file.exists(), true);
        expect(await log.file.length(), 0);
      } finally {
        await blocker.close();
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('redaction handles literal metacharacters and a longer split match at close', () async {
    final dir = await Directory.systemTemp.createTemp(
      'salp-literal-redaction-',
    );
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(
        redact: true,
        secrets: ['abc', 'abcdef', 'a.*b', '私密🔑'],
      ),
    );
    try {
      for (final part in ['abc', 'def a.', '*b 私', '密🔑 ab']) {
        expect(log.append(part), true);
      }
      await log.close();
      final text = (await SessionLog.read(
        log.file,
        key,
      )).map((r) => r['text']).join();
      expect(text, '[REDACTED] [REDACTED] [REDACTED] ab');
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test(
    'pruning never deletes an active log even when its timestamp expires',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-active-log-');
      final log = await SessionLog.start(dir, Uint8List(32));
      try {
        await log.file.setLastModified(
          DateTime.now().subtract(const Duration(days: 8)),
        );
        await SessionLog.prune(dir);
        expect(await log.file.exists(), true);
        expect(log.append('still recording'), true);
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'active identity absorbs separator and case differences before pruning',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-active-identity-');
      final log = await SessionLog.start(dir, Uint8List(32));
      try {
        final separated = Platform.isWindows
            ? File(log.file.path.replaceAll(r'\', '/'))
            : log.file;
        expect(
          SessionLog.isActive(separated),
          isTrue,
          reason: 'the active registry must not depend on separator spelling',
        );
        if (Platform.isWindows) {
          expect(
            SessionLog.isActive(File(log.file.path.toUpperCase())),
            isTrue,
            reason: 'Windows paths compare case-insensitively',
          );
        }
        await log.file.setLastModified(
          DateTime.now().subtract(const Duration(days: 8)),
        );
        await SessionLog.prune(dir);
        expect(await log.file.exists(), true);
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'prune keeps an undeletable inactive log counted instead of throwing',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-locked-prune-');
      final active = await SessionLog.start(dir, Uint8List(32));
      final locked = File(p.join(dir.path, 'locked.salp-log'));
      await locked.writeAsString('');
      final handle = await locked.open(mode: FileMode.append);
      await handle.truncate(33 * 1024 * 1024);
      try {
        final bounded = await SessionLog.prune(
          dir,
          policy: LogPolicy(maxTotalBytes: 32 * 1024 * 1024),
        );
        if (Platform.isWindows) {
          // Windows refuses to unlink a file with another open handle. The
          // prune must survive and report that space is still over budget.
          expect(bounded, isFalse);
          expect(await locked.exists(), isTrue);
        } else {
          // POSIX unlinks the file while the handle stays valid.
          expect(await locked.exists(), isFalse);
        }
      } finally {
        await handle.close();
        await active.close();
      }
      if (Platform.isWindows) {
        expect(
          await SessionLog.prune(
            dir,
            policy: LogPolicy(maxTotalBytes: 32 * 1024 * 1024),
          ),
          isTrue,
          reason: 'releasing the handle lets a later prune reclaim the space',
        );
        expect(await locked.exists(), isFalse);
      }
      await dir.delete(recursive: true);
    },
  );

  test(
    'pruning removes oldest logs until total encrypted storage is bounded',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-total-log-');
      try {
        for (var i = 0; i < 5; i++) {
          final file = File('${dir.path}/$i.salp-log');
          final handle = await file.open(mode: FileMode.write);
          await handle.truncate(16 * 1024 * 1024);
          await handle.close();
          await file.setLastModified(
            DateTime.now().subtract(Duration(hours: 5 - i)),
          );
        }
        await SessionLog.prune(dir);
        expect(await File('${dir.path}/0.salp-log').exists(), false);
        expect(await File('${dir.path}/4.salp-log').exists(), true);
        final files = await dir
            .list()
            .where((f) => f is File)
            .cast<File>()
            .toList();
        var total = 0;
        for (final file in files) {
          total += await file.length();
        }
        expect(total, lessThanOrEqualTo(64 * 1024 * 1024));
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test('session logging redacts secrets across network chunks while terminal stays original', () async {
    final dir = await Directory.systemTemp.createTemp('salp-redaction-');
    final key = Uint8List(32);
    final repo = Repository(dir, key);
    await repo.save();
    final vault = File('${dir.path}/vault.salp');
    final data = jsonDecode(
      utf8.decode(VaultCipher().open(await vault.readAsBytes(), key)),
    ) as Map<String, dynamic>;
    data['logPolicy'] = {
      'retentionDays': 1,
      'maxTotalBytes': 33554432,
      'redact': true,
      'secrets': ['token-secret', 'secret-long'],
    };
    await vault.writeAsBytes(
      VaultCipher().seal(
        Uint8List.fromList(utf8.encode(jsonEncode(data))),
        key,
      ),
    );
    await repo.load();
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final accepted = Completer<Socket>();
    final listener = server.listen(accepted.complete);
    final session = TerminalSession(
      'redaction',
      host: Host(
        id: 'test',
        name: 'test',
        address: '127.0.0.1',
        port: server.port,
        protocol: Protocol.telnet,
      ),
    );
    Socket? peer;
    try {
      await session.openTelnet();
      peer = await accepted.future;
      await session.startLog(repo);
      final file = session.log!.file;
      for (final part in [
        'prefix token-',
        'secret ',
        'secret-',
        'long suffix',
      ]) {
        peer.add(utf8.encode(part));
        await peer.flush();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await session.stopLog();
      final text = (await SessionLog.read(
        file,
        key,
      )).map((r) => r['text']).join();
      expect(text, 'prefix [REDACTED] [REDACTED] suffix');
      expect(
        session.terminal.buffer.getText(),
        contains('prefix token-secret secret-long suffix'),
      );
    } finally {
      await session.close();
      peer?.destroy();
      await listener.cancel();
      await server.close();
      await dir.delete(recursive: true);
    }
  });

  test('retention removes only expired salp logs', () async {
    final dir = await Directory.systemTemp.createTemp('salp-log-retention-');
    try {
      final old = File('${dir.path}/old.salp-log');
      final other = File('${dir.path}/notes.txt');
      await old.writeAsString('old');
      await other.writeAsString('keep');
      final past = DateTime.now().subtract(const Duration(days: 8));
      await old.setLastModified(past);
      await other.setLastModified(past);
      await SessionLog.prune(dir);
      expect(await old.exists(), false);
      expect(await other.exists(), true);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test(
    'session log encrypts timestamped output and has a bounded size',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-log-');
      try {
        final key = Uint8List(32);
        final log = await SessionLog.start(dir, key, maxBytes: 256);
        log.append('secret terminal output');
        log.append('中文\r\n');
        await log.close();
        final raw = await log.file.readAsBytes();
        expect(
          String.fromCharCodes(raw).contains('secret terminal output'),
          false,
        );
        final rows = await SessionLog.read(log.file, key);
        expect(
          rows.map((e) => e['text']).join(),
          'secret terminal output中文\r\n',
        );
        expect(DateTime.tryParse(rows.first['at'] as String), isNotNull);
        final limited = await SessionLog.start(dir, key, maxBytes: 128);
        expect(limited.append('x' * 1000), false);
        expect(limited.limited, true);
        await limited.close();
        expect(await limited.file.length(), lessThanOrEqualTo(128));
        final corrupt = await log.file.open(mode: FileMode.append);
        await corrupt.writeFrom([0, 0, 0, 10, 1, 2]);
        await corrupt.close();
        await expectLater(
          SessionLog.read(log.file, key),
          throwsFormatException,
        );
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
}
