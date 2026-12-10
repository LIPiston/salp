import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/log_text.dart';
import 'package:xterm/xterm.dart';

void main() {
  test(
    'colored snapshots preserve split SGR while hiding control payloads',
    () {
      final renderer = LogTextRenderer(preserveAnsi: true);
      const input =
          '\x1b[31mR\x1b[38;5;42mP\x1b[38;2;1;2;3mT'
          '\x1b[48;2;4;5;6mB\x1b[0mN\x1b]52;c;hidden\x07';
      for (final unit in input.split('')) {
        renderer.add(unit);
      }
      expect(renderer.text, 'RPTBN');
      final line = renderer.terminal.buffer.lines[0];
      expect(line.getForeground(0), CellColor.named | 1);
      expect(line.getForeground(1), CellColor.palette | 42);
      expect(line.getForeground(2), CellColor.rgb | 0x010203);
      expect(line.getBackground(3), CellColor.rgb | 0x040506);
      expect(line.getForeground(4), 0);
      expect(line.getBackground(4), 0);
    },
  );

  test('malformed colors cannot crash or corrupt a colored snapshot', () {
    final renderer = LogTextRenderer(preserveAnsi: true);
    renderer.add(
      'A\x1b[38mB\x1b[38;2;1mC\x1b[48;5mD'
      '\x1b[38;5;999mE\x1b[38:2::1:2:3mF\x1b[32mG',
    );
    expect(renderer.text, 'ABCDEFG');
    expect(
      renderer.terminal.buffer.lines[0].getForeground(6),
      CellColor.named | 2,
    );
  });

  const cases = <(String, String, String)>[
    ('color and modes', '\x1b[?2004h\x1b[32mready\x1b[0m\x1b[?2004l', 'ready'),
    (
      'incomplete and colon color parameters',
      'A\x1b[38mB\x1b[38;2mC\x1b[48;5mD\x1b[38:2::1:2:3mE',
      'ABCDE',
    ),
    ('excessive repeat count', 'x\x1b[10001b!', 'x!'),
    (
      'title and hyperlink',
      '\x1b]0;private title\x07\x1b]8;;https://example.com\x1b\\文档\x1b]8;;\x1b\\',
      '文档',
    ),
    (
      'control strings',
      'before\x1bPprivate payload\x1b\\\x1b_hidden\x1b\\\x1b^hidden\x1b\\\x1bXhidden\x1b\\after',
      'beforeafter',
    ),
    ('C1 controls', '\x9d0;title\x9c\x9b31mready\x9b0m\x90hidden\x9c', 'ready'),
    (
      'progress overwrite',
      'Downloading 10%\r\x1b[2KDownloading 100%\r\nDone',
      'Downloading 100%\nDone',
    ),
    ('backspace is cursor movement', 'abc\bX\r\nlonger\rshort', 'abX\nshortr'),
    ('cursor editing', 'one\r\ntwo\x1b[1A\r\x1b[2KONE\x1b[1B\rT', 'ONE\nTwo'),
    (
      'tabs and blank lines',
      'a\tb\r\n\r\n  indented',
      'a       b\n\n  indented',
    ),
    ('Unicode', '中文🙂\r\n完成', '中文🙂\n完成'),
    ('incomplete CSI', 'keep\x1b[38;2;', 'keep'),
    ('incomplete OSC', 'keep\x1b]0;not visible', 'keep'),
  ];

  for (final (name, input, expected) in cases) {
    test('$name renders incrementally without exposing control strings', () {
      final renderer = LogTextRenderer();
      for (final unit in input.split('')) {
        renderer.add(unit);
        expect(renderer.text, isNot(contains('\x1b')));
      }
      expect(renderer.text, expected);
    });
    test('$name is readable regardless of record boundaries', () {
      expect(readableLogText([input]), expected);
      // Every UTF-16 boundary, including inside an escape terminator or emoji.
      for (var split = 0; split <= input.length; split++) {
        expect(
          readableLogText([input.substring(0, split), input.substring(split)]),
          expected,
          reason: '$name split at $split',
        );
      }
      expect(readableLogText(input.split('')), expected);
    });
  }

  test(
    'long lines and early output survive terminal wrapping and scrolling',
    () {
      final long = 'x' * 400;
      final lines = List.generate(120, (i) => 'line-$i');
      expect(
        readableLogText(['$long\r\n', lines.join('\r\n')]),
        '$long\n${lines.join('\n')}',
      );
    },
  );

  test('the preview bounds scrollback without mutating its source', () {
    final chunks = List.generate(10050, (i) => 'line-$i\r\n');
    final text = readableLogText(chunks);
    expect(text, isNot(contains('line-0\n')));
    expect(text, contains('line-10049'));
    expect(chunks.first, 'line-0\r\n');
    expect(chunks.last, 'line-10049\r\n');
  });
}
