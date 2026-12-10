import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/log_replay.dart';
import 'package:salp/core/log_text.dart';

void main() {
  Map<String, dynamic> row(int milliseconds, String text) => {
    'at': DateTime.utc(2026)
        .add(Duration(milliseconds: milliseconds))
        .toIso8601String(),
    'text': text,
  };

  test('timeline starts at first output and retains file order across clock rollback', () {
    final records = [
      row(5000, 'first\r\n'),
      row(7000, 'second\r\n'),
      row(6000, 'third\r\n'),
      row(9000, 'last'),
    ];
    final replay = LogReplay.parse(records)!;
    expect(replay.duration, const Duration(seconds: 4));
    expect(replay.textAt(Duration.zero), 'first');
    expect(replay.textAt(const Duration(milliseconds: 1999)), 'first');
    expect(replay.textAt(const Duration(seconds: 2)), 'first\nsecond\nthird');
    expect(
      replay.textAt(const Duration(days: 1)),
      'first\nsecond\nthird\nlast',
    );
    expect(replay.textAt(const Duration(seconds: 1)), 'first');
    expect(replay.textAt(const Duration(seconds: -1)), 'first');
    expect(records[2]['at'], row(6000, '')['at']);
    expect(records[0]['text'], 'first\r\n');
  });

  test(
    'empty or undated logs have no invented timeline; one frame is readable',
    () {
      expect(LogReplay.parse([]), isNull);
      expect(
        LogReplay.parse([
          {'text': 'legacy'},
        ]),
        isNull,
      );
      expect(
        LogReplay.parse([
          row(0, 'first'),
          {'at': 'invalid', 'text': 'last'},
        ]),
        isNull,
      );
      final replay = LogReplay.parse([row(0, 'only')])!;
      expect(replay.duration, Duration.zero);
      expect(replay.textAt(Duration.zero), 'only');
    },
  );

  test('forward playback and backward seeks preserve split terminal operations and Unicode', () {
    final chunks = [
      'progress 10%',
      '\r\x1b[',
      '2K完成\ud83d',
      '\ude42\r\n',
      '\x1b]0;hidden',
      '\x07done',
    ];
    final replay = LogReplay.parse([
      for (var i = 0; i < chunks.length; i++) row(i * 1000, chunks[i]),
    ])!;
    expect(replay.textAt(Duration.zero), 'progress 10%');
    expect(replay.textAt(const Duration(seconds: 1)), 'progress 10%');
    expect(replay.textAt(const Duration(seconds: 2)), '完成');
    expect(replay.textAt(const Duration(seconds: 3)), '完成🙂');
    expect(replay.textAt(const Duration(seconds: 5)), '完成🙂\ndone');
    expect(replay.textAt(Duration.zero), 'progress 10%');
    expect(replay.textAt(const Duration(seconds: 5)), readableLogText(chunks));
  });
}
