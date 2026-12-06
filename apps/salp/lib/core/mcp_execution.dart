import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
// Reuse the vendored terminal's cell-width table for copied character frames.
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
      completed--;
      bytes -= record.memoryBytes;
    }
    notifyListeners();
  }

  void close() {
    endInteractive(interrupted: true);
    for (final record in records.toList()) {
      record.finish(interrupted: true);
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
  }) : columns = columns < 1 ? 80 : columns;

  final McpExecutionRecord record;
  final bool Function(String text) write;
  final int columns;
  final _stdout = _LineBuffer(), _stderr = _LineBuffer();
  bool _started = false, _finished = false;

  void start({bool atLineStart = true}) {
    if (_started) return;
    _started = true;
    final buffer = StringBuffer();
    if (!atLineStart) buffer.write('\r\n');
    for (final line in _commandLines()) {
      buffer
        ..write(line)
        ..write('\r\n');
    }
    _write(buffer.toString());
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
    if (text.isNotEmpty) write(text);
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
