import 'dart:convert';

import 'package:flutter/services.dart';

/// Explicitly composed terminal input, stored in the existing snippet library.
/// No terminal listeners or global keyboard hooks are installed.
abstract final class TerminalMacro {
  static const prefix = 'salp-macro-v1:';
  static String encode(String input) => '$prefix${jsonEncode(input)}';
  static String? decode(String value) {
    if (!value.startsWith(prefix)) return null;
    try {
      final decoded = jsonDecode(value.substring(prefix.length));
      return decoded is String ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static String text(String value) =>
      value.replaceAll('\r\n', '\n').replaceAll('\n', '\r');

  /// Reproduce committed edits and caret movement in the dedicated composer.
  /// Count Unicode code points so surrogate pairs are never split.
  static String edit(TextEditingValue before, TextEditingValue after) {
    final old = before.text.runes.toList(), next = after.text.runes.toList();
    int caret(TextEditingValue value) => value.text
        .substring(
          0,
          value.selection.isValid
              ? value.selection.extentOffset
              : value.text.length,
        )
        .runes
        .length;
    var start = 0;
    while (start < old.length &&
        start < next.length &&
        old[start] == next[start]) {
      start++;
    }
    var endOld = old.length, endNew = next.length;
    while (endOld > start &&
        endNew > start &&
        old[endOld - 1] == next[endNew - 1]) {
      endOld--;
      endNew--;
    }
    String move(int delta) => delta < 0 ? '\x1b[D' * -delta : '\x1b[C' * delta;
    if (before.text == after.text) return move(caret(after) - caret(before));
    return '${move(endOld - caret(before))}${'\x7f' * (endOld - start)}'
        '${text(String.fromCharCodes(next.sublist(start, endNew)))}'
        '${move(caret(after) - endNew)}';
  }

  static String preview(String value) {
    final result = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      if (value.startsWith('\x1b[D', i) || value.startsWith('\x1b[C', i)) {
        result.write(value[i + 2] == 'D' ? '⟨←⟩' : '⟨→⟩');
        i += 2;
        continue;
      }
      final code = value.codeUnitAt(i);
      result.write(switch (code) {
        13 => '⟨Enter⟩\n',
        10 => '⟨LF⟩\n',
        9 => '⟨Tab⟩',
        127 => '⟨⌫⟩',
        < 32 => '⟨0x${code.toRadixString(16).padLeft(2, '0')}⟩',
        _ => value[i],
      });
    }
    return result.toString();
  }
}
