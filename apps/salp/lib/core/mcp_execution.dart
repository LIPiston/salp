import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
// Reuse the vendored terminal's cell-width table for copied character frames.
// ignore: implementation_imports
import 'package:xterm/src/core/buffer/buffer.dart'
    show Buffer, DisplayEraseListener;
// ignore: implementation_imports
import 'package:xterm/src/core/buffer/line.dart' show CellAnchor;
// ignore: implementation_imports
import 'package:xterm/src/utils/unicode_v11.dart' show unicodeV11;

import '../l10n/localization.dart';
import 'host.dart';
import 'mcp_identity.dart';

String displayText(String value) => value
    .replaceAll(RegExp(r'\x1b\][^\x07]*(?:\x07|\x1b\\)'), '')
    .replaceAll(RegExp(r'\x1b\[[0-?]*[ -/]*[@-~]'), '')
    .replaceAll(
      RegExp(
        r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]',
      ),
      '',
    )
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll('\t', '    ');

/// The two blank rows reserved above an MCP execution's command, plus anchors
/// that follow the command and its output as the terminal scrolls and reflows.
///
/// A [McpExecutionRegion] never draws its frame into the terminal. It only
/// remembers where the execution starts and ends after [McpExecutionRecord.
/// reserveRegion] wrote two blank separator rows, so a later overlay has room to
/// paint a header without covering the terminal text. The terminal, copy
/// buffer and encrypted log therefore gain only those two empty lines, never a
/// border or a title character.
class McpExecutionRegion {
  McpExecutionRegion._(
    this.buffer,
    this.header,
    this.start,
    this.end,
    this.eraseGeneration,
  ) {
    _eraseListener = _onDisplayErase;
    buffer.addDisplayEraseListener(_eraseListener!);
  }

  /// The main buffer the region was created in.
  final Buffer buffer;

  /// The top-left of the two blank rows reserved for the frame header.
  final CellAnchor header;

  /// The first cell of the command/echo.
  final CellAnchor start;

  /// The cell just past the last successfully written output cell.
  CellAnchor end;

  /// Rows reserved above [start] for the header.
  ///
  /// Always two: a wide pane shows the header on a single row and a narrow
  /// pane wraps it onto both, so a resize never has to add rows.
  int get headerRows => 2;

  /// [Buffer.displayEraseGeneration] when the region was created.
  final int eraseGeneration;

  /// Whether a partial ED 0/ED 1 erase already covered part of the region.
  ///
  /// This is sticky so blank-looking cells written or erased later can never
  /// revive a frame whose content was already cleared.
  bool _erased = false;

  DisplayEraseListener? _eraseListener;

  /// Whether the region still describes visible terminal content.
  ///
  /// Any failed check means an overlay must skip the region: the buffer is the
  /// alt screen, an anchor was detached, the buffer was cleared or the display
  /// erased, a reserved header row was overwritten, or the anchors no longer
  /// describe two blank rows directly above a column-zero command. Validity is
  /// conservative, so a stale frame is hidden rather than drawn over new text.
  ///
  /// This is a structural check: a region that was just reserved (no body yet)
  /// is still [hasBody]-less but [valid]. Overlays draw only
  /// `region.valid && region.hasBody` so a command whose every write was
  /// rejected never shows an empty frame.
  bool get valid {
    if (_erased) return false;
    if (buffer.isAltBuffer) return false;
    if (!_onBuffer(header) || !_onBuffer(start) || !_onBuffer(end)) {
      return false;
    }
    if (eraseGeneration != buffer.displayEraseGeneration) return false;
    final origin = header.offset;
    if (origin.y < 0 || origin.y + headerRows > buffer.lines.length) {
      return false;
    }
    // Two independent blank rows: each is a separate line with no visible cell.
    for (var row = 0; row < headerRows; row++) {
      final line = buffer.lines[origin.y + row];
      if (line.getTrimmedLength(buffer.viewWidth) != 0) return false;
    }
    final from = start.offset, to = end.offset;
    // The command begins on the row directly below the two reserved rows, at
    // column 0, and the end only grows forward from there.
    if (from.y != origin.y + headerRows || from.x != 0) return false;
    if (to.y < from.y) return false;
    if (to.y == from.y && to.x < from.x) return false;
    return true;
  }

  /// Whether at least one command/output cell has been written into the region.
  ///
  /// [reserveRegion] writes the two header rows before the command is written.
  /// If every following write is rejected the region stays empty; drawing it
  /// would show a title-only ghost box, so overlays require this alongside
  /// [valid].
  bool get hasBody =>
      _onBuffer(start) &&
      _onBuffer(end) &&
      (start.offset.y != end.offset.y || start.offset.x != end.offset.x);

  /// [valid] and non-empty; the single check an overlay should use before
  /// painting a frame.
  bool get drawable => valid && hasBody;

  /// Moves [end] to the terminal cursor after a successful write.
  ///
  /// [header] and [start] never move, so the region only grows and the frame
  /// head stays above the command as output scrolls and reflows.
  void extend() {
    if (!valid) return;
    end.dispose();
    end = buffer.createAnchorFromCursor();
  }

  /// Detaches every anchor so a stale region is never drawn again.
  void dispose() {
    final listener = _eraseListener;
    if (listener != null) {
      buffer.removeDisplayEraseListener(listener);
      _eraseListener = null;
    }
    _erased = true;
    header.dispose();
    start.dispose();
    end.dispose();
  }

  /// Invalidates the region when ED 0/ED 1 erased any of its real cells.
  ///
  /// The reserved header rows count as region cells: a partial erase that
  /// clears them leaves blank cells, which the blank-row check in [valid]
  /// cannot detect. Body cells run from [start] to the exclusive [end]; when
  /// [end] sits at column 0 its row is future blank space and is not part of
  /// the region, so an ED 0 starting at the cursor does not erase the region.
  void _onDisplayErase(
    int firstLine,
    int firstColumn,
    int lastLine,
    int lastColumn,
  ) {
    if (_erased) return;
    if (!_onBuffer(header) || !_onBuffer(start) || !_onBuffer(end)) return;
    final origin = header.offset;
    final from = start.offset;
    final to = end.offset;
    final headerHit = _overlaps(
      origin.y,
      0,
      origin.y + headerRows,
      buffer.viewWidth,
      firstLine,
      firstColumn,
      lastLine,
      lastColumn,
    );
    final bodyRowsHit = _overlaps(
      from.y,
      0,
      to.y,
      buffer.viewWidth,
      firstLine,
      firstColumn,
      lastLine,
      lastColumn,
    );
    final endCellHit =
        to.x > 0 &&
        _overlaps(
          to.y,
          0,
          to.y + 1,
          to.x,
          firstLine,
          firstColumn,
          lastLine,
          lastColumn,
        );
    if (!headerHit && !bodyRowsHit && !endCellHit) return;
    _erased = true;
    final listener = _eraseListener;
    if (listener != null) {
      buffer.removeDisplayEraseListener(listener);
      _eraseListener = null;
    }
  }

  /// Whether two half-open `[line, column)` rectangles overlap.
  static bool _overlaps(
    int lineA,
    int columnA,
    int endLineA,
    int endColumnA,
    int lineB,
    int columnB,
    int endLineB,
    int endColumnB,
  ) =>
      lineA < endLineB &&
      lineB < endLineA &&
      columnA < endColumnB &&
      columnB < endColumnA;

  /// Whether [anchor] still sits on a line owned by [buffer].
  bool _onBuffer(CellAnchor anchor) {
    final line = anchor.line;
    if (line == null || !line.attached) return false;
    final index = line.index;
    if (index < 0 || index >= buffer.lines.length) return false;
    return identical(buffer.lines[index], line);
  }
}

class McpExecutionRecord extends ChangeNotifier {
  McpExecutionRecord(
    this.sequence,
    this.command,
    this.client, {
    this.interactive = false,
  }) {
    _outDecoder = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(StringConversionSink.fromStringSink(_out));
    _errDecoder = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(StringConversionSink.fromStringSink(_err));
  }
  final String id = Host.newId();
  final int sequence;
  final String command;
  final McpClientIdentity client;
  final bool interactive;
  final DateTime startedAt = DateTime.now();
  final _clock = Stopwatch()..start();
  final _out = StringBuffer(), _err = StringBuffer();
  late final ByteConversionSink _outDecoder, _errDecoder;
  int byteLength = 0;
  int? exitCode;
  bool finished = false, interrupted = false, sent = false, truncated = false;
  int get memoryBytes => (_out.length + _err.length + command.length) * 2;
  String get stdout => _out.toString();
  String get stderr => _err.toString();
  String get output => '$stdout${stderr.isEmpty ? '' : '\n[stderr]\n$stderr'}';

  McpExecutionRegion? _region;

  /// The visible region reserved for this execution, if any.
  ///
  /// The frame itself is drawn by the UI from this region plus [agentLabel],
  /// [startedAt] and [sequence]; nothing here writes frame characters into the
  /// terminal.
  McpExecutionRegion? get region => _region;

  /// Reserves two blank rows above the current line and anchors the region.
  ///
  /// [write] performs the actual terminal write and reports whether the text
  /// was accepted. When the cursor is not already on a blank line — including a
  /// redrawn prompt sitting at column 0 — the writer first terminates that line
  /// so the reserved rows never overwrite existing text. The header anchor is
  /// created *before* the two blank rows are written, so a write that scrolls
  /// the buffer keeps the header attached to its line instead of trusting a
  /// `cursorY - 2` guess taken afterwards. Only blank separators are written;
  /// the PTY payload is untouched. Returns false and leaves no region (and no
  /// temporary anchors) when [write] rejects the text, the buffer is the alt
  /// screen, or the result cannot hold two blank rows.
  bool reserveRegion(Buffer buffer, bool Function(String text) write) {
    if (_region != null) return _region!.valid;
    if (buffer.isAltBuffer) return false;
    // A non-empty current line, even at column 0 (a prompt redrawn in place),
    // must not become the first reserved header row.
    final cursorLine = buffer.absoluteCursorY < buffer.lines.length
        ? buffer.lines[buffer.absoluteCursorY]
        : null;
    final needsAlign =
        buffer.cursorX != 0 ||
        cursorLine == null ||
        cursorLine.getTrimmedLength(buffer.viewWidth) != 0;
    if (needsAlign && !write('\r\n')) return false;
    final generation = buffer.displayEraseGeneration;
    final header = buffer.createAnchorFromCursor();
    if (!write('\r\n\r\n')) {
      header.dispose();
      return false;
    }
    final start = buffer.createAnchorFromCursor();
    final end = buffer.createAnchorFromCursor();
    _region = McpExecutionRegion._(buffer, header, start, end, generation);
    if (!_region!.valid) {
      _region!.dispose();
      _region = null;
      return false;
    }
    return true;
  }

  /// Grows the region to the cursor after a successful terminal write.
  ///
  /// A no-op when no region was reserved or the region is no longer valid, so
  /// a rejected or erased execution never grows a frame over new text.
  void extendRegion() => _region?.extend();

  /// Detaches and forgets the region, e.g. on eviction, close or send failure.
  void invalidateRegion() {
    _region?.dispose();
    _region = null;
  }

  void append(Uint8List bytes, {bool stderr = false}) {
    if (finished) return;
    final room = 262144 - byteLength;
    if (bytes.length > room) truncated = true;
    if (room > 0) {
      final used = bytes.length.clamp(0, room);
      (stderr ? _errDecoder : _outDecoder).add(
        Uint8List.sublistView(bytes, 0, used),
      );
      byteLength += used;
    }
    notifyListeners();
  }

  void markSent() {
    sent = true;
    notifyListeners();
  }

  void finish({int? exitCode, bool interrupted = false}) {
    if (finished) return;
    this.exitCode = interactive ? null : exitCode;
    this.interrupted = interrupted;
    _outDecoder.close();
    _errDecoder.close();
    _clock.stop();
    finished = true;
    notifyListeners();
  }

  /// Header shared by the clipboard frame and the outer execution frame.
  String get header {
    final name = displayText(client.agentName).replaceAll('\n', ' ').trim();
    return appStrings.mcpExecutionHeader(
      name.isEmpty ? 'AI' : name,
      sequence,
      client.display,
    );
  }

  /// The agent name on its own, without sequence or client identity.
  ///
  /// The outer frame shows this in whatever space is left beside the command
  /// and output, so a narrow pane can drop the client identity and the
  /// sequence instead of losing the box.
  String get agentLabel {
    final name = displayText(client.agentName).replaceAll('\n', ' ').trim();
    return name.isEmpty ? 'AI' : name;
  }

  String get resultLabel {
    if (interactive) {
      final state = interrupted
          ? appStrings.mcpExecutionInterrupted
          : sent
          ? appStrings.mcpExecutionSent
          : appStrings.mcpExecutionSending;
      return '$state · ${appStrings.mcpExecutionInteractiveUnknown}';
    }
    if (!finished) return appStrings.mcpExecutionWaiting;
    final outcome = interrupted
        ? appStrings.mcpExecutionInterruptedUnknown
        : exitCode == null
        ? appStrings.mcpExecutionExitUnknown
        : '${exitCode == 0 ? '✓' : '✗'} ${appStrings.mcpExecutionExit(exitCode!)}';
    return '$outcome · ${_clock.elapsedMilliseconds}ms';
  }

  String framed({int columns = 80}) {
    final width = columns.clamp(24, 140) - 4;
    List<String> wrap(String text) {
      final lines = <String>[];
      for (final source in displayText(text).split('\n')) {
        var line = StringBuffer(), count = 0;
        for (final rune in source.runes) {
          final size = unicodeV11.wcwidth(rune);
          if (count + size > width) {
            lines.add(line.toString());
            line = StringBuffer();
            count = 0;
          }
          line.writeCharCode(rune);
          count += size;
        }
        lines.add(line.toString());
      }
      return lines;
    }

    final headerLines = wrap(header);
    final body = [
      ...headerLines.skip(1),
      ...wrap(output),
      if (truncated) '… ${appStrings.mcpExecutionTruncated}',
    ];
    final label = headerLines.first;
    return '${wrap(command).join('\n')}\n╭─ $label\n'
        '${body.expand(wrap).map((line) => '│ $line').join('\n')}\n'
        '${wrap(resultLabel).map((line) => '╰─ $line').join('\n')}';
  }
}

class McpExecutionLog extends ChangeNotifier {
  final records = <McpExecutionRecord>[];
  McpExecutionRecord? activeInteractive;
  int _sequence = 0;
  McpExecutionRecord begin(
    String command,
    McpClientIdentity client, {
    bool interactive = false,
  }) {
    final record = McpExecutionRecord(
      ++_sequence,
      command,
      client,
      interactive: interactive,
    );
    records.add(record);
    record.addListener(_changed);
    _changed();
    return record;
  }

  McpExecutionRecord beginInteractive(String input, McpClientIdentity client) {
    endInteractive();
    final record = begin(input, client, interactive: true);
    activeInteractive = record;
    notifyListeners();
    return record;
  }

  void appendInteractive(String text) =>
      activeInteractive?.append(Uint8List.fromList(utf8.encode(text)));

  /// Grows the active interactive region to the cursor after remote echo/output.
  ///
  /// Only the agent-owned record extends. Once a human takes the terminal back
  /// [endInteractive] clears [activeInteractive], so later human output never
  /// grows an agent frame while the finished one keeps its historical extent.
  void extendActiveInteractiveRegion() =>
      activeInteractive?.extendRegion();

  void endInteractive({bool interrupted = false}) {
    final record = activeInteractive;
    activeInteractive = null;
    record?.finish(interrupted: interrupted);
    notifyListeners();
  }

  void _changed() {
    var completed = records.where((r) => r.finished).length;
    var bytes = records.fold(0, (sum, r) => sum + r.memoryBytes);
    for (final record in records.toList()) {
      if (completed <= 100 && bytes <= 8 * 1024 * 1024) break;
      if (!record.finished) continue;
      records.remove(record);
      record.removeListener(_changed);
      record.invalidateRegion();
      completed--;
      bytes -= record.memoryBytes;
    }
    notifyListeners();
  }

  void close() {
    endInteractive(interrupted: true);
    for (final record in records.toList()) {
      record.finish(interrupted: true);
      record.invalidateRegion();
    }
  }
}

/// Streams an execution into the visible terminal the way a person would see
/// it typed and run. Output is buffered per line, control sequences are
/// removed, and writes are best effort: [write] may silently reject a closed
/// or locked terminal.
///
/// The mirror never draws a frame. A box built from terminal cells depends on
/// the pane's column count, so a narrow pane wraps the border characters away
/// and the command and its output lose their boundary. The frame is drawn by
/// the widget around the terminal instead, from [McpExecutionRecord] directly.
class McpExecutionMirror {
  McpExecutionMirror({
    required this.record,
    required this.write,
    required int columns,
    this.buffer,
  }) : columns = columns < 1 ? 80 : columns;

  final McpExecutionRecord record;
  final bool Function(String text) write;
  final int columns;

  /// The main buffer the terminal writes into, used to anchor the execution
  /// region. Optional so existing tests and non-terminal callers keep working,
  /// but production callers pass `terminal.mainBuffer`.
  final Buffer? buffer;
  final _stdout = _LineBuffer(), _stderr = _LineBuffer();
  bool _started = false, _finished = false;

  void start({bool atLineStart = true}) {
    if (_started) return;
    _started = true;
    // Move off a mid-line prompt before reserving, so the two blank rows and
    // the header anchor land on fresh lines instead of the prompt.
    if (!atLineStart) _write('\r\n');
    final target = buffer;
    if (target != null) record.reserveRegion(target, write);
    for (final line in _commandLines()) {
      _write('$line\r\n');
    }
  }

  void append(Uint8List bytes, {bool stderr = false}) {
    if (!_started || _finished) return;
    for (final line in (stderr ? _stderr : _stdout).add(bytes)) {
      _writeLine(line);
    }
  }

  void finish() {
    if (!_started || _finished) return;
    _finished = true;
    for (final line in [..._stdout.flush(), ..._stderr.flush()]) {
      _writeLine(line);
    }
  }

  Iterable<String> _commandLines() {
    final lines = <String>[];
    for (final source in displayText(record.command).split('\n')) {
      final wrapped = _wrap(source, columns - 2);
      for (var index = 0; index < wrapped.length; index++) {
        lines.add('${index == 0 ? '\$ ' : '  '}${wrapped[index]}');
      }
    }
    return lines;
  }

  void _writeLine(String text) {
    final cleaned = displayText(text);
    for (final line in cleaned.split('\n')) {
      _write('$line\r\n');
    }
  }

  void _write(String text) {
    // A rejected write (closed/locked terminal) never grows the region, so a
    // frame can only appear around text that actually reached the terminal.
    if (text.isNotEmpty && write(text)) record.extendRegion();
  }
}

/// Splits bytes on LF so only complete lines reach the terminal. A trailing CR
/// belongs to the line ending and is dropped before UTF-8 decoding.
///
/// A partial line is capped at [_maxLineBytes] so a stream without LF cannot
/// grow the buffer without bound or make each chunk copy the whole remainder.
/// Once the cap is reached the capped line is emitted with [_truncatedMarker]
/// and the rest of that line is discarded up to the next LF.
class _LineBuffer {
  static const _maxLineBytes = 262144;
  static const _truncatedMarker = ' … [truncated]';

  final _pending = BytesBuilder(copy: false);
  bool _discarding = false;

  List<String> add(Uint8List bytes) {
    final lines = <String>[];
    var index = 0;
    while (index < bytes.length) {
      if (_discarding) {
        final newline = bytes.indexOf(0x0a, index);
        if (newline < 0) return lines;
        _discarding = false;
        index = newline + 1;
        continue;
      }
      final newline = bytes.indexOf(0x0a, index);
      final end = newline < 0 ? bytes.length : newline;
      final segment = end - index;
      final room = _maxLineBytes - _pending.length;
      if (segment <= room) {
        _pending.add(Uint8List.sublistView(bytes, index, end));
        if (newline < 0) return lines;
        lines.add(_takeLine());
        index = newline + 1;
      } else {
        if (room > 0) {
          _pending.add(Uint8List.sublistView(bytes, index, index + room));
        }
        lines.add('${_takeLine()}$_truncatedMarker');
        if (newline < 0) {
          _discarding = true;
          return lines;
        }
        index = newline + 1;
      }
    }
    return lines;
  }

  List<String> flush() {
    final data = _pending.takeBytes();
    return data.isEmpty ? const [] : [_decode(data, 0, data.length)];
  }

  String _takeLine() {
    final data = _pending.takeBytes();
    return _decode(data, 0, data.length);
  }

  static String _decode(Uint8List data, int start, int end) {
    final stop = end > start && data[end - 1] == 0x0d ? end - 1 : end;
    return utf8.decode(
      Uint8List.sublistView(data, start, stop),
      allowMalformed: true,
    );
  }
}

/// Wraps [source] at [width] display cells, keeping wide characters intact.
List<String> _wrap(String source, int width) {
  final limit = width < 1 ? 1 : width;
  final lines = <String>[];
  var line = StringBuffer(), count = 0;
  for (final rune in source.runes) {
    final size = unicodeV11.wcwidth(rune);
    if (count > 0 && count + size > limit) {
      lines.add(line.toString());
      line = StringBuffer();
      count = 0;
    }
    line.writeCharCode(rune);
    count += size;
  }
  lines.add(line.toString());
  return lines;
}
