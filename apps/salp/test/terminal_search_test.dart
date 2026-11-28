import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/terminal_search.dart';
import 'package:xterm/xterm.dart';

void main() {
  test('search respects case, literal punctuation, and result limits', () {
    final terminal = Terminal()..resize(80, 24);
    terminal.write('ERROR [a.b] error [axb] error');
    expect(searchTerminal(terminal, 'error'), hasLength(3));
    expect(
      searchTerminal(terminal, 'error', caseSensitive: true),
      hasLength(2),
    );
    expect(searchTerminal(terminal, '[a.b]'), hasLength(1));
    expect(searchTerminal(terminal, 'error', limit: 2), hasLength(2));
    expect(searchTerminal(terminal, ''), isEmpty);
  });

  test('Chinese and emoji matches use cells rather than string offsets', () {
    final terminal = Terminal()..resize(80, 24);
    terminal.write('a中文😀ok');
    final match = searchTerminal(terminal, '文😀').single;
    expect(match.begin, const CellOffset(3, 0));
    expect(match.end, const CellOffset(7, 0));
    expect(terminal.buffer.getText(match), '文😀');
  });

  test('search joins soft wraps but never joins separate output lines', () {
    final terminal = Terminal()..resize(8, 4);
    terminal.write('123456needle\r\nfoo\r\nbar');
    final match = searchTerminal(terminal, 'needle').single;
    expect(match.begin, const CellOffset(6, 0));
    expect(match.end, const CellOffset(4, 1));
    expect(searchTerminal(terminal, 'foobar'), isEmpty);
    terminal.resize(12, 4);
    expect(searchTerminal(terminal, 'needle'), hasLength(1));
  });

  test('blank cells separate words and alternate buffers stay separate', () {
    final terminal = Terminal()..resize(80, 24);
    terminal.write('foo\x1b[3Cbar');
    expect(searchTerminal(terminal, 'foobar'), isEmpty);
    expect(searchTerminal(terminal, 'foo   bar'), hasLength(1));
    terminal.write('\x1b[?1049halternate');
    expect(searchTerminal(terminal, 'foo'), isEmpty);
    expect(searchTerminal(terminal, 'alternate'), hasLength(1));
    terminal.write('\x1b[?1049l');
    expect(searchTerminal(terminal, 'foo'), hasLength(1));
  });
}
