import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salp/ui/terminal_macro.dart';

TextEditingValue value(String text, [int? cursor]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: cursor ?? text.length),
);

void main() {
  test(
    'committed edits preserve backspace, replacement, caret and Unicode',
    () {
      expect(TerminalMacro.edit(value(''), value('你好')), '你好');
      expect(TerminalMacro.edit(value('abc'), value('ab')), '\x7f');
      expect(TerminalMacro.edit(value('abc', 1), value('ac', 1)), '\x1b[C\x7f');
      expect(TerminalMacro.edit(value('abc'), value('abc', 1)), '\x1b[D\x1b[D');
      expect(TerminalMacro.edit(value('a😀'), value('a')), '\x7f');
      expect(TerminalMacro.edit(value(''), value('echo ok\n')), 'echo ok\r');
      expect(TerminalMacro.edit(value('abc'), value('axc', 2)), '\x1b[D\x7fx');
    },
  );

  test('snippet encoding round trips exact control input and rejects malformed data', () {
    const input = '你好\t\x7f\x1b[D\r';
    expect(TerminalMacro.decode(TerminalMacro.encode(input)), input);
    expect(TerminalMacro.decode('ordinary snippet'), isNull);
    expect(TerminalMacro.decode('${TerminalMacro.prefix}{'), isNull);
    expect(TerminalMacro.decode('${TerminalMacro.prefix}[]'), isNull);
    expect(TerminalMacro.preview(input), '你好⟨Tab⟩⟨⌫⟩⟨←⟩⟨Enter⟩\n');
    expect(TerminalMacro.preview('\x03'), '⟨0x03⟩');
  });
}
