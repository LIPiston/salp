import 'package:xterm/xterm.dart';

/// Literal search over the active terminal buffer, in terminal cell coordinates.
List<BufferRangeLine> searchTerminal(
  Terminal terminal,
  String query, {
  bool caseSensitive = false,
  int limit = 2000,
}) {
  if (query.isEmpty || limit <= 0) return [];
  final pattern = RegExp(
    RegExp.escape(query),
    caseSensitive: caseSensitive,
    unicode: true,
  );
  final found = <BufferRangeLine>[];
  final text = StringBuffer();
  final starts = <CellOffset>[];
  final ends = <CellOffset>[];
  final lines = terminal.buffer.lines;

  void flush() {
    for (final match in pattern.allMatches(text.toString())) {
      found.add(BufferRangeLine(starts[match.start], ends[match.end - 1]));
      if (found.length == limit) break;
    }
    text.clear();
    starts.clear();
    ends.clear();
  }

  for (var y = 0; y < lines.length; y++) {
    final line = lines[y];
    if (!line.isWrapped && text.isNotEmpty) {
      flush();
      if (found.length == limit) return found;
    }
    final wraps = y + 1 < lines.length && lines[y + 1].isWrapped;
    final length = wraps ? line.length : line.getTrimmedLength(line.length);
    for (var x = 0; x < length;) {
      final code = line.getCodePoint(x);
      final width = code == 0 ? 1 : line.getWidth(x).clamp(1, 2);
      final char = String.fromCharCode(code == 0 ? 32 : code);
      text.write(char);
      // Dart indexes UTF-16; the terminal indexes display cells. Both code
      // units of a supplementary character must point at the same cell.
      for (var i = 0; i < char.length; i++) {
        starts.add(CellOffset(x, y));
        ends.add(CellOffset(x + width, y));
      }
      x += width;
    }
  }
  if (text.isNotEmpty && found.length < limit) flush();
  return found;
}
