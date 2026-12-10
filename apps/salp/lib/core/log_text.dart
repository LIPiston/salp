import 'package:xterm/xterm.dart';

/// A bounded terminal snapshot for reading, never for persistence or export.
/// Logs have no recorded viewport size; use 120 columns / 40 rows and retain
/// 10,000 physical lines.
String readableLogText(Iterable<String> chunks) {
  final renderer = LogTextRenderer();
  for (final chunk in chunks) {
    renderer.add(chunk);
  }
  return renderer.text;
}

/// Incremental form of the same bounded, plain-text terminal snapshot.
class LogTextRenderer {
  LogTextRenderer() {
    terminal.setLineFeedMode(true);
  }

  final terminal = Terminal(maxLines: 10000)..resize(120, 40);
  final _filter = _TerminalTextFilter();
  String _pending = '';

  void add(String chunk) {
    var text = _pending + _filter.add(chunk);
    _pending = '';
    // An encrypted record can end halfway through a UTF-16 surrogate pair.
    if (text.isNotEmpty &&
        text.codeUnitAt(text.length - 1) >= 0xd800 &&
        text.codeUnitAt(text.length - 1) <= 0xdbff) {
      _pending = text.substring(text.length - 1);
      text = text.substring(0, text.length - 1);
    }
    if (text.isNotEmpty) terminal.write(text);
  }

  String get text {
    final output = StringBuffer();
    final lines = terminal.buffer.lines;
    for (var row = 0; row < lines.length; row++) {
      final line = lines[row];
      if (row > 0 && !line.isWrapped) output.writeln();
      var end = line.length;
      while (end > 0 && line.getCodePoint(end - 1) == 0) {
        // Keep the trailing cell of a wide character.
        if (end > 1 && line.getWidth(end - 2) == 2) break;
        end--;
      }
      for (var column = 0; column < end; column++) {
        final code = line.getCodePoint(column);
        output.writeCharCode(code == 0 ? 0x20 : code);
        if (line.getWidth(column) == 2) column++;
      }
    }
    return output.toString().replaceFirst(RegExp(r'\n+$'), '');
  }
}

enum _State { text, escape, intermediate, csi, string, stringEscape }

/// Drop non-visible control strings before handing cursor/erase operations to
/// the existing terminal emulator. In particular DCS/APC/PM/SOS payloads must
/// not become text when an emulator doesn't implement their protocols.
class _TerminalTextFilter {
  var state = _State.text;
  var sequence = '';
  var osc = false;

  String add(String chunk) {
    final output = StringBuffer();
    for (final code in chunk.codeUnits) {
      if (state == _State.string || state == _State.stringEscape) {
        if (code == 0x9c ||
            (osc && code == 0x07) ||
            (state == _State.stringEscape && code == 0x5c) ||
            code == 0x18 ||
            code == 0x1a) {
          state = _State.text;
        } else {
          state = code == 0x1b ? _State.stringEscape : _State.string;
        }
        continue;
      }
      if (code == 0x18 || code == 0x1a) {
        state = _State.text;
        sequence = '';
        continue;
      }
      if (code == 0x1b) {
        state = _State.escape;
        sequence = '\x1b';
        continue;
      }
      if (code == 0x9b) {
        state = _State.csi;
        sequence = '\x1b[';
        continue;
      }
      if (code == 0x9d ||
          code == 0x90 ||
          code == 0x98 ||
          code == 0x9e ||
          code == 0x9f) {
        state = _State.string;
        osc = code == 0x9d;
        continue;
      }
      switch (state) {
        case _State.text:
          if (code == 8 ||
              code == 9 ||
              code == 10 ||
              code == 11 ||
              code == 12 ||
              code == 13 ||
              code == 14 ||
              code == 15 ||
              (code >= 0x20 && (code < 0x7f || code > 0x9f))) {
            output.writeCharCode(code);
          }
        case _State.escape:
          if (code == 0x5b) {
            sequence += '[';
            state = _State.csi;
          } else if (code == 0x5d ||
              code == 0x50 ||
              code == 0x58 ||
              code == 0x5e ||
              code == 0x5f) {
            state = _State.string;
            osc = code == 0x5d;
          } else if (code >= 0x20 && code <= 0x2f) {
            sequence += String.fromCharCode(code);
            state = _State.intermediate;
          } else {
            output.write('$sequence${String.fromCharCode(code)}');
            state = _State.text;
          }
        case _State.intermediate:
          if (code >= 0x30 && code <= 0x7e) {
            // The terminal implements the G0/G1 charset designations.
            if (sequence == '\x1b(' || sequence == '\x1b)') {
              output.write('$sequence${String.fromCharCode(code)}');
            }
            state = _State.text;
          } else if (sequence.length < 256) {
            sequence += String.fromCharCode(code);
          }
        case _State.csi:
          if (code >= 0x40 && code <= 0x7e) {
            // Styling cannot affect plain text. Skipping SGR also avoids the
            // emulator's unchecked reads for incomplete RGB parameters.
            if (code != 0x6d && _boundedCsi(sequence)) {
              output.write('$sequence${String.fromCharCode(code)}');
            }
            state = _State.text;
          } else if (sequence.isNotEmpty) {
            sequence = sequence.length < 256
                ? '$sequence${String.fromCharCode(code)}'
                : '';
          }
        case _State.string:
        case _State.stringEscape:
          break;
      }
    }
    // Incomplete escapes/control strings remain private until completed.
    return output.toString();
  }
}

bool _boundedCsi(String sequence) {
  if (sequence.isEmpty) return false;
  var value = 0;
  for (var i = 2; i < sequence.length; i++) {
    final code = sequence.codeUnitAt(i);
    if (code >= 0x30 && code <= 0x39) {
      value = value * 10 + code - 0x30;
      // Bound work for repeat/insert/scroll commands, not just buffer storage.
      if (value > 10000) return false;
    } else if (code == 0x3b) {
      value = 0;
    } else if (i != 2 || code < 0x3c || code > 0x3f) {
      // The emulator supports numeric parameters and a private-mode prefix.
      return false;
    }
  }
  return true;
}
