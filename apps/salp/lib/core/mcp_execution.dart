import 'dart:convert';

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

    final header = wrap(
      appStrings.mcpExecutionHeader(sequence, client.display),
    );
    final body = [
      ...header.skip(1),
      ...wrap(output),
      if (truncated) '… ${appStrings.mcpExecutionTruncated}',
    ];
    final label = header.first;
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
