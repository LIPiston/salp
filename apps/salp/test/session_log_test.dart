import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:salp/core/session_log.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/log_replay.dart';
import 'package:salp/core/log_policy.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp_execution.dart';
import 'package:salp/core/mcp_identity.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';

/// Injects a failure while a token is built, after a rule has matched. The
/// redactor must fail closed rather than echo the unredacted line.
class _ThrowingRandom implements Random {
  @override
  bool nextBool() => throw StateError('injected token failure');
  @override
  double nextDouble() => throw StateError('injected token failure');
  @override
  int nextInt(int max) => throw StateError('injected token failure');
}

void main() {
  test(
    'recorded sizes are encrypted, survive rolling and stay out of export',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-log-size-');
      addTearDown(() => dir.delete(recursive: true));
      final key = Uint8List(32);
      final log = await SessionLog.start(
        dir,
        key,
        maxBytes: 1024,
        rolling: true,
      );
      addTearDown(log.close);
      expect(log.resize(80, 24), true);
      expect(log.resize(80, 24), true);
      expect(log.resize(0, 99999), true);
      for (var i = 0; i < 12; i++) {
        expect(log.append('line-$i ${'x' * 120}\n'), true);
      }
      await log.close();
      final files = dir.listSync().whereType<File>().toList();
      expect(files.length, greaterThan(1));
      var resizeCount = 0;
      for (final file in files) {
        final output = await SessionLog.read(file, key);
        final events = await SessionLog.read(file, key, includeEvents: true);
        resizeCount += events.where((r) => r['event'] == 'resize').length;
        expect(output.every((r) => r['event'] != 'resize'), true);
        expect(file.lengthSync(), lessThanOrEqualTo(1024));
        final replay = LogReplay.parse(events)!;
        replay.textAt(replay.duration);
        expect(replay.terminal.viewWidth, 80);
        expect(replay.terminal.viewHeight, 24);
        expect(
          latin1.decode(file.readAsBytesSync()),
          isNot(contains('columns')),
        );
      }
      expect(resizeCount, 1);
    },
  );

  test('session records initial and silent viewport changes without flushing secrets', () async {
    final dir = await Directory.systemTemp.createTemp('salp-session-size-');
    addTearDown(() => dir.delete(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    repo.logPolicy = LogPolicy(redact: true, redactRules: ['SECRET']);
    final session = TerminalSession('sized session');
    addTearDown(session.close);
    session.terminal.resize(90, 30);
    await session.startLog(repo);
    final file = session.log!.file;
    session.log!.append('SEC');
    session.terminal.resize(100, 32);
    session.log!.append('RET\n');
    await session.stopLog();
    final events = await SessionLog.read(file, repo.key, includeEvents: true);
    final sizes = events.where((r) => r['event'] == 'resize').toList();
    expect(sizes.map((r) => [r['columns'], r['rows']]).toList(), [
      [90, 30],
      [100, 32],
    ]);
    final raw = (await SessionLog.read(
      file,
      repo.key,
    )).map((r) => r['text']).join();
    expect(raw, isNot(contains('SECRET')));
    expect(raw, isNot(contains('SEC')));
  });

  test('metadata allocation failure leaves no active file and later recording succeeds', () async {
    final dir = await Directory.systemTemp.createTemp('salp-log-header-limit-');
    addTearDown(() => dir.delete(recursive: true));
    final key = Uint8List(32);
    final metadata = LogMetadata(
      title: 'Header allocation',
      startedAt: DateTime.now(),
    );
    await expectLater(
      SessionLog.start(dir, key, maxBytes: 32, metadata: metadata),
      throwsFormatException,
    );
    expect(await dir.list().toList(), isEmpty);
    final log = await SessionLog.start(dir, key, metadata: metadata);
    addTearDown(log.close);
    expect(
      (await SessionLog.readMetadata(log.file, key))!.title,
      'Header allocation',
    );
    expect(await SessionLog.read(log.file, key), isEmpty);
    expect(log.append('next output', flush: true), true);
    await log.close();
    expect(SessionLog.isActive(log.file), false);
    expect(
      (await SessionLog.read(log.file, key)).single['text'],
      'next output',
    );
  });

  test(
    'session metadata is encrypted, snapshotted and excluded from output rows',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-log-metadata-');
      addTearDown(() => dir.delete(recursive: true));
      final key = Uint8List(32);
      final repo = Repository(dir, key);
      final session = TerminalSession(
        'Deploy terminal',
        host: Host(
          id: 'deploy-id',
          name: 'Production',
          address: '192.0.2.12',
          port: 2222,
          username: 'deploy',
        ),
      );
      addTearDown(session.close);
      final before = DateTime.now().toUtc();
      await session.startLog(repo);
      final file = session.log!.file;
      session.log!.append('actual output', flush: true);
      await session.stopLog();
      final metadata = await SessionLog.readMetadata(file, key);
      expect(metadata!.title, 'Deploy terminal');
      expect(metadata.host, 'Production');
      expect(metadata.username, 'deploy');
      expect(metadata.address, '192.0.2.12');
      expect(metadata.port, 2222);
      expect(metadata.startedAt.isBefore(before), false);
      expect(
        (await SessionLog.read(file, key)).single['text'],
        'actual output',
      );
      final cipher = latin1.decode(await file.readAsBytes());
      for (final secret in [
        'Deploy terminal',
        'Production',
        'deploy',
        '192.0.2.12',
        'actual output',
      ]) {
        expect(cipher, isNot(contains(secret)));
      }
      final legacy = await SessionLog.start(
        Directory('${dir.path}/legacy'),
        key,
      );
      legacy.append('legacy output');
      await legacy.close();
      expect(await SessionLog.readMetadata(legacy.file, key), isNull);
      expect(
        (await SessionLog.read(legacy.file, key)).single['text'],
        'legacy output',
      );
    },
  );

  test('each rolled file retains metadata without leaking it into output or exceeding limits', () async {
    final dir = await Directory.systemTemp.createTemp('salp-log-meta-roll-');
    addTearDown(() => dir.delete(recursive: true));
    final key = Uint8List(32);
    final metadata = LogMetadata(
      title: 'Rolling session',
      startedAt: DateTime.utc(2026, 12, 7),
    );
    final log = await SessionLog.start(
      dir,
      key,
      maxBytes: 1024,
      rolling: true,
      metadata: metadata,
    );
    addTearDown(log.close);
    final expected = StringBuffer();
    for (var i = 0; i < 8; i++) {
      final text = 'line-$i ${'x' * 150}\n';
      expected.write(text);
      expect(log.append(text), true);
    }
    await log.close();
    final files = dir.listSync().whereType<File>().toList();
    expect(files.length, greaterThan(1));
    final output = <String>[];
    for (final file in files) {
      expect(await file.length(), lessThanOrEqualTo(1024));
      expect(
        (await SessionLog.readMetadata(file, key))!.title,
        'Rolling session',
      );
      output.add(
        (await SessionLog.read(file, key)).map((row) => row['text']).join(),
      );
    }
    expect(
      output.join().split('\n').where((line) => line.isNotEmpty).toList()
        ..sort(),
      expected.toString().split('\n').where((line) => line.isNotEmpty).toList()
        ..sort(),
    );
  });

  test(
    'redaction failure emits a marker instead of the original line',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-redact-failure-');
      final key = Uint8List(32);
      final log = await SessionLog.start(
        dir,
        key,
        policy: LogPolicy(redact: true, redactRules: [r'TOKEN=\S+']),
        random: _ThrowingRandom(),
      );
      try {
        expect(log.append('prefix TOKEN=abc-secret\r\n'), true);
        await log.close();
        final actual = (await SessionLog.read(
          log.file,
          key,
        )).map((row) => row['text']).join();
        expect(actual, '<redaction-failed>\r\n');
        expect(actual, isNot(contains('prefix')));
        expect(actual, isNot(contains('abc-secret')));
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'a secret split across a forced flush is still fully redacted',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-flush-split-');
      final key = Uint8List(32);
      final log = await SessionLog.start(
        dir,
        key,
        policy: LogPolicy(redact: true, redactRules: [r'TOKEN=[A-Za-z-]+']),
        random: Random(21),
      );
      try {
        // 4094 filler bytes put the first half of the secret at the 4096
        // boundary; the first append is long enough to force a flush there.
        expect(log.append('${'x' * 4094}TOKEN=ab'), true);
        expect(log.append('c-secret'), true);
        await log.close();
        final actual = (await SessionLog.read(
          log.file,
          key,
        )).map((row) => row['text']).join();
        expect(actual, startsWith('x' * 100));
        expect(actual, isNot(contains('abc-secret')));
        expect(actual, isNot(contains('abc-')));
        expect(actual, isNot(contains('secret')));
        expect(RegExp(r'<[^<>]{6,12}>').allMatches(actual), hasLength(1));
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'a long line keeps the pending buffer bounded without losing bytes',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-pending-bound-');
      final key = Uint8List(32);
      final log = await SessionLog.start(
        dir,
        key,
        policy: LogPolicy(redact: true, redactRules: ['secret']),
        random: Random(22),
      );
      try {
        final source = StringBuffer();
        for (var index = 0; index < 64; index++) {
          final part = 'x' * 1024;
          source.write(part);
          expect(log.append(part), true);
        }
        final emitted = (await SessionLog.read(
          log.file,
          key,
        )).map((row) => row['text']).join();
        // A forced flush may retain a bounded tail, never the whole line.
        expect(emitted.length, greaterThanOrEqualTo(source.length - 4096));
        await log.close();
        final complete = (await SessionLog.read(
          log.file,
          key,
        )).map((row) => row['text']).join();
        expect(complete, source.toString());
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('final flush emits every remaining non-sensitive byte', () async {
    final dir = await Directory.systemTemp.createTemp('salp-final-chunk-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, redactRules: ['secret']),
      random: Random(23),
    );
    try {
      for (final part in ['alpha ', 'beta ', 'secret', ' gamma ', 'delta']) {
        expect(log.append(part), true);
      }
      log.flush();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(actual, startsWith('alpha beta <'));
      expect(actual, endsWith('> gamma delta'));
      expect(actual, isNot(contains('secret')));
      expect(RegExp(r'<[^<>]{6,12}>').allMatches(actual), hasLength(1));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('empty regex rules leave the log content unchanged', () async {
    final dir = await Directory.systemTemp.createTemp('salp-no-rules-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true),
      random: Random(1),
    );
    try {
      const text = 'HINDSIGHT_API_LLM_API_KEY=sk-plain-key\n';
      expect(log.append(text), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(actual, text);
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test(
    'regex rules replace matches with random angle-bracket tokens',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-regex-token-');
      final key = Uint8List(32);
      const secret =
          'sk-magpie-key-c1e5b7844d7d1cc81f7e52b952e9681eaef483453deed813';
      final text = 'HINDSIGHT_API_LLM_API_KEY=$secret';
      final log = await SessionLog.start(
        dir,
        key,
        policy: LogPolicy(redact: true, redactRules: ['sk-[A-Za-z0-9-]+']),
        random: Random(7),
      );
      try {
        expect(log.append(text), true);
        await log.close();
        final actual = (await SessionLog.read(
          log.file,
          key,
        )).map((row) => row['text']).join();
        expect(actual, startsWith('HINDSIGHT_API_LLM_API_KEY=<'));
        expect(actual, endsWith('>'));
        final token = actual.substring(actual.indexOf('<'));
        expect(RegExp(r'^<[^<>]{6,12}>$').hasMatch(token), true);
        expect(actual, isNot(contains(secret)));
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('a regex match split across chunks is still redacted', () async {
    final dir = await Directory.systemTemp.createTemp('salp-regex-chunks-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, redactRules: ['sk-[A-Za-z0-9-]+']),
      random: Random(8),
    );
    try {
      for (final part in [
        'HINDSIGHT_API_LLM_API_KEY=sk-mag',
        'pie-key-c1e5b7844d7d1cc81f7e52b952e9681eaef483453deed813',
      ]) {
        expect(log.append(part), true);
      }
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(actual, startsWith('HINDSIGHT_API_LLM_API_KEY=<'));
      expect(RegExp(r'<[^<>]{6,12}>').hasMatch(actual), true);
      expect(actual, isNot(contains('sk-magpie')));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('two matches of the same rule get different random tokens', () async {
    final dir = await Directory.systemTemp.createTemp('salp-regex-random-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, redactRules: ['sk-[a-z]+']),
      random: Random(9),
    );
    try {
      expect(log.append('key one sk-alpha and key two sk-beta\n'), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      final tokens = RegExp(r'<[^<>]{6,12}>')
          .allMatches(actual)
          .map((match) => match.group(0)!)
          .toList();
      expect(tokens, hasLength(2));
      expect(tokens[0], isNot(tokens[1]));
      expect(actual, isNot(contains('sk-alpha')));
      expect(actual, isNot(contains('sk-beta')));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('generated tokens never contain an ellipsis character', () async {
    final dir = await Directory.systemTemp.createTemp('salp-token-alphabet-');
    final key = Uint8List(32);
    const samples = 200;
    final text = List.generate(samples, (index) => 'secret$index').join(' ');
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, redactRules: ['secret[0-9]+']),
      random: Random(12),
    );
    try {
      expect(log.append(text), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      final tokens = RegExp(r'<[^<>]{6,12}>')
          .allMatches(actual)
          .map((match) => match.group(0)!)
          .toList();
      expect(tokens, hasLength(samples));
      for (final token in tokens) {
        expect(token, isNot(contains('…')));
      }
      expect(actual, isNot(contains('…')));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('a later rule sees only the original line, never a token', () async {
    final dir = await Directory.systemTemp.createTemp('salp-rule-order-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      // The wide rule would match the `<` and `>` of any token emitted by the
      // first rule, yet it has no match of its own in the original line.
      policy: LogPolicy(redact: true, redactRules: ['sk-[a-z]+', '[<>]']),
      random: Random(13),
    );
    try {
      expect(log.append('key sk-alpha tail'), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(actual, isNot(contains('sk-alpha')));
      expect(RegExp(r'^key <[^<>]{6,12}> tail$').hasMatch(actual), true);
      expect(RegExp(r'<[^<>]{6,12}>').allMatches(actual), hasLength(1));
      expect(actual, isNot(contains('<<')));
      expect(actual, isNot(contains('>>')));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('overlapping rules emit one token per matched interval', () async {
    final dir = await Directory.systemTemp.createTemp('salp-rule-overlap-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(
        redact: true,
        // Identical, duplicate, and nested matches all cover `sk-alpha`.
        redactRules: ['sk-[a-z]+', 'sk-alpha', 'alpha'],
      ),
      random: Random(14),
    );
    try {
      expect(log.append('key sk-alpha end'), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(RegExp(r'^key <[^<>]{6,12}> end$').hasMatch(actual), true);
      expect(RegExp(r'<[^<>]{6,12}>').allMatches(actual), hasLength(1));
      expect(actual, isNot(contains('sk-alpha')));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('dollar anchor matches a line terminated by LF', () async {
    final dir = await Directory.systemTemp.createTemp('salp-anchor-lf-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, redactRules: [r'TOKEN=\S+$']),
      random: Random(15),
    );
    try {
      expect(log.append('prefix TOKEN=abc-secret\n'), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(actual, isNot(contains('abc-secret')));
      expect(actual, startsWith('prefix <'));
      expect(actual, endsWith('>\n'));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('dollar anchor matches a line terminated by CRLF', () async {
    final dir = await Directory.systemTemp.createTemp('salp-anchor-crlf-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, redactRules: [r'TOKEN=\S+$']),
      random: Random(16),
    );
    try {
      expect(log.append('prefix TOKEN=abc-secret\r\n'), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(actual, isNot(contains('abc-secret')));
      expect(actual, startsWith('prefix <'));
      expect(actual, endsWith('>\r\n'));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test('caret anchor matches the start of a complete line', () async {
    final dir = await Directory.systemTemp.createTemp('salp-anchor-start-');
    final key = Uint8List(32);
    final log = await SessionLog.start(
      dir,
      key,
      policy: LogPolicy(redact: true, redactRules: [r'^export ']),
      random: Random(17),
    );
    try {
      expect(log.append('export TOKEN=abc-secret\n'), true);
      await log.close();
      final actual = (await SessionLog.read(
        log.file,
        key,
      )).map((row) => row['text']).join();
      expect(actual, isNot(contains('export ')));
      expect(actual, startsWith('<'));
      expect(actual, endsWith('TOKEN=abc-secret\n'));
    } finally {
      await log.close();
      await dir.delete(recursive: true);
    }
  });

  test(
    'zero-width matches insert no tokens but real rules still apply',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-zero-width-');
      final key = Uint8List(32);
      final log = await SessionLog.start(
        dir,
        key,
        policy: LogPolicy(redact: true, redactRules: [r'\b', r'TOKEN=\S+']),
        random: Random(18),
      );
      try {
        expect(log.append('plain line\nTOKEN=abc-secret\n'), true);
        await log.close();
        final actual = (await SessionLog.read(
          log.file,
          key,
        )).map((row) => row['text']).join();
        expect(actual, startsWith('plain line\n'));
        expect(actual, isNot(contains('abc-secret')));
        expect(RegExp(r'<[^<>]{6,12}>').allMatches(actual), hasLength(1));
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'regex redaction stays responsive for repeated terminal output',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-redaction-work-');
      final key = Uint8List(32);
      final text = List.generate(
        20000,
        (index) => 'secret$index normal line\n',
      ).join();
      final log = await SessionLog.start(
        dir,
        key,
        policy: LogPolicy(redact: true, redactRules: ['secret[0-9]+']),
        random: Random(10),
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
              'valid regex policies must not block terminal output for seconds',
        );
        final rows = (await SessionLog.read(
          log.file,
          key,
        )).map((row) => row['text']).join();
        expect(rows, isNot(contains('secret19999')));
        expect(rows, contains('normal line'));
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('concurrent writers share remaining directory capacity', () async {
    final dir = await Directory.systemTemp.createTemp('salp-shared-budget-');
    final key = Uint8List(32);
    final filler = await SessionLog.start(dir, key);
    final first = await SessionLog.start(dir, key);
    final second = await SessionLog.start(dir, key);
    try {
      final handle = await filler.file.open(mode: FileMode.append);
      await handle.truncate(10 * 1024 * 1024 - 256);
      await handle.close();
      await SessionLog.prune(dir, policy: LogPolicy());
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

  test(
    'regex rules handle escaped metacharacters across streaming chunks',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'salp-regex-metacharacters-',
      );
      final key = Uint8List(32);
      final log = await SessionLog.start(
        dir,
        key,
        policy: LogPolicy(redact: true, redactRules: [r'a\.\*b', '私密🔑']),
        random: Random(11),
      );
      try {
        for (final part in ['a.*', 'b 私', '密🔑 ab']) {
          expect(log.append(part), true);
        }
        await log.close();
        final text = (await SessionLog.read(
          log.file,
          key,
        )).map((r) => r['text']).join();
        expect(text, isNot(contains('a.*b')));
        expect(text, isNot(contains('私密🔑')));
        expect(RegExp(r'<[^<>]{6,12}>').allMatches(text).length, 2);
        expect(text, endsWith(' ab'));
      } finally {
        await log.close();
        await dir.delete(recursive: true);
      }
    },
  );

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
      final dir = await Directory.systemTemp.createTemp(
        'salp-active-identity-',
      );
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
    'pruning removes oldest logs until each host directory is bounded',
    () async {
      final root = await Directory.systemTemp.createTemp('salp-total-log-');
      final dir = Directory('${root.path}/host');
      await dir.create(recursive: true);
      try {
        for (var i = 0; i < 6; i++) {
          final file = File('${dir.path}/$i.salp-log');
          final handle = await file.open(mode: FileMode.write);
          await handle.truncate(2 * 1024 * 1024);
          await handle.close();
          await file.setLastModified(
            DateTime.now().subtract(Duration(hours: 6 - i)),
          );
        }
        await SessionLog.pruneTree(root);
        expect(await File('${dir.path}/0.salp-log').exists(), false);
        expect(await File('${dir.path}/1.salp-log').exists(), true);
        final files = await dir
            .list()
            .where((f) => f is File)
            .cast<File>()
            .toList();
        var total = 0;
        for (final file in files) {
          total += await file.length();
        }
        expect(total, lessThanOrEqualTo(10 * 1024 * 1024));
      } finally {
        await root.delete(recursive: true);
      }
    },
  );

  test('session logging applies regex rules across network chunks while terminal stays original', () async {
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
      final tokens = RegExp(r'<[^<>]{6,12}>')
          .allMatches(text)
          .map((match) => match.group(0)!)
          .toList();
      expect(tokens, hasLength(2));
      expect(text, startsWith('prefix <'));
      expect(text, endsWith('> suffix'));
      expect(text, isNot(contains('token-secret')));
      expect(text, isNot(contains('secret-long')));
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

  test('host directories are isolated and sanitized', () async {
    final root = await Directory.systemTemp.createTemp('salp-host-dirs-');
    try {
      final one = SessionLog.directoryForHost(root, 'host/one');
      final two = SessionLog.directoryForHost(root, 'host-two');
      expect(one.parent.path, root.path);
      expect(two.parent.path, root.path);
      expect(one.path, isNot(contains('/host/one')));
      expect(one.path, endsWith('host_one'));
      await one.create(recursive: true);
      await two.create(recursive: true);
      final expired = File('${one.path}/expired.salp-log');
      final recent = File('${two.path}/recent.salp-log');
      await expired.writeAsString('old');
      await recent.writeAsString('recent');
      await expired.setLastModified(
        DateTime.now().subtract(const Duration(days: 8)),
      );
      await recent.setLastModified(
        DateTime.now().subtract(const Duration(days: 6)),
      );
      await SessionLog.pruneTree(root);
      expect(await expired.exists(), false);
      expect(await recent.exists(), true);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('one host budget does not evict another host logs', () async {
    final root = await Directory.systemTemp.createTemp('salp-host-budget-');
    try {
      final busy = SessionLog.directoryForHost(root, 'busy');
      final quiet = SessionLog.directoryForHost(root, 'quiet');
      await busy.create(recursive: true);
      await quiet.create(recursive: true);
      for (var i = 0; i < 6; i++) {
        final file = File('${busy.path}/$i.salp-log');
        final handle = await file.open(mode: FileMode.write);
        await handle.truncate(2 * 1024 * 1024);
        await handle.close();
        await file.setLastModified(
          DateTime.now().subtract(Duration(hours: 6 - i)),
        );
      }
      final keep = File('${quiet.path}/keep.salp-log');
      await keep.writeAsString('keep');
      expect(await SessionLog.pruneTree(root), true);
      var busyTotal = 0;
      for (final file
          in await busy.list().where((e) => e is File).cast<File>().toList()) {
        busyTotal += await file.length();
      }
      expect(busyTotal, lessThanOrEqualTo(10 * 1024 * 1024));
      expect(await keep.exists(), true);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('a full session log rolls over and keeps recording', () async {
    final dir = await Directory.systemTemp.createTemp('salp-log-roll-');
    final key = Uint8List(32);
    try {
      final log = await SessionLog.start(
        dir,
        key,
        maxBytes: 512,
        rolling: true,
      );
      final first = log.file;
      for (var i = 0; i < 30; i++) {
        expect(log.append('line $i\n'), true);
      }
      expect(log.limited, false);
      expect(log.file.path, isNot(first.path));
      expect(await first.exists(), true);
      final firstText = (await SessionLog.read(
        first,
        key,
      )).map((r) => r['text']).join();
      final currentText = (await SessionLog.read(
        log.file,
        key,
      )).map((r) => r['text']).join();
      expect('$firstText$currentText', contains('line 0'));
      expect('$firstText$currentText', contains('line 29'));
      await log.close();
      for (final file
          in await dir.list().where((e) => e is File).cast<File>().toList()) {
        expect(await file.length(), lessThanOrEqualTo(512));
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test(
    'MCP mirror text is logged with redaction while remaining visible',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-mirror-log-');
      final key = Uint8List(32);
      final repo = Repository(dir, key);
      repo.logPolicy = LogPolicy(redact: true, redactRules: ['secret']);
      final session = TerminalSession(
        'mirror',
        host: Host(
          id: 'host/one',
          name: 'mirror',
          address: '127.0.0.1',
          username: 'root',
        ),
      );
      try {
        await session.startLog(repo);
        expect(session.log, isNotNull);
        final expected = SessionLog.directoryForHost(
          Directory('${dir.path}/logs'),
          'host/one',
        );
        expect(session.log!.file.parent.path, expected.path);
        expect(session.writeExecution('╭─ secret\r\n│ visible\r\n'), true);
        final file = session.log!.file;
        await session.stopLog();
        final text = (await SessionLog.read(
          file,
          key,
        )).map((r) => r['text']).join();
        expect(text, contains('╭─ <'));
        expect(RegExp(r'<[^<>]{6,12}>').hasMatch(text), true);
        expect(text, contains('│ visible'));
        expect(text, isNot(contains('╭─ secret')));
        expect(session.terminal.buffer.getText(), contains('╭─ secret'));
      } finally {
        await session.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'MCP execution mirror logs only two blank separator rows and no frame text',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-mirror-frame-');
      final key = Uint8List(32);
      final repo = Repository(dir, key);
      final session = TerminalSession(
        'mirror-frame',
        host: Host(
          id: 'host/mirror',
          name: 'mirror',
          address: '127.0.0.1',
          username: 'root',
        ),
      );
      try {
        await session.startLog(repo);
        final record = session.executions.begin(
          'printf hi',
          const McpClientIdentity('a', 'p', agentName: 'hermes'),
        );
        final mirror = McpExecutionMirror(
          record: record,
          write: session.writeExecution,
          columns: session.executionColumns,
          buffer: session.terminal.mainBuffer,
        );
        mirror.start();
        mirror.append(Uint8List.fromList(utf8.encode('hi\r\n')));
        mirror.finish();
        final file = session.log!.file;
        await session.stopLog();
        final text = (await SessionLog.read(
          file,
          key,
        )).map((r) => r['text']).join();
        // Two blank rows above the command, then the command and its output.
        expect(text, startsWith('\r\n\r\n\$ printf hi\r\n'));
        expect(text, contains('\r\nhi\r\n'));
        // No frame characters, title, or result label reach the log.
        for (final frame in ['╭', '│', '╰', '─', 'hermes']) {
          expect(text, isNot(contains(frame)), reason: 'leaked $frame');
        }
        expect(record.region, isNotNull);
      } finally {
        await session.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'automatic logging is on by default and respects an explicit opt-out',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-auto-log-');
      final key = Uint8List(32);
      final repo = Repository(dir, key);
      final on = TerminalSession(
        'on',
        host: Host(id: 'auto-on', name: 'on', address: '127.0.0.1'),
      );
      final off = TerminalSession(
        'off',
        host: Host(id: 'auto-off', name: 'off', address: '127.0.0.1'),
      );
      try {
        expect(repo.logPolicy.enabled, true);
        await on.autoStartLog(repo);
        expect(on.log, isNotNull);
        await on.stopLog();
        repo.logPolicy = LogPolicy(enabled: false);
        await off.autoStartLog(repo);
        expect(off.log, isNull);
        expect(
          SessionLog.directoryForHost(
            Directory('${dir.path}/logs'),
            'auto-off',
          ).existsSync(),
          false,
        );
        // An explicit manual start still works while automatic logging is off.
        await off.startLog(repo);
        expect(off.log, isNotNull);
      } finally {
        await on.close();
        await off.close();
        await dir.delete(recursive: true);
      }
    },
  );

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
