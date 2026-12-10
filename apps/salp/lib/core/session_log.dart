import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../l10n/localization.dart';
import 'vault_cipher.dart';
import 'log_policy.dart';
import 'log_text.dart' show validLogSize;

/// Connection-time values, kept inside the log encryption rather than a
/// plaintext index. Older files simply have no session metadata.
class LogMetadata {
  const LogMetadata({
    required this.title,
    required this.startedAt,
    this.host = '',
    this.username = '',
    this.address = '',
    this.port,
  });
  final String title, host, username, address;
  final int? port;
  final DateTime startedAt;

  Map<String, dynamic> toJson() => {
    'type': 'session',
    'version': 1,
    'at': startedAt.toUtc().toIso8601String(),
    'text': '',
    'title': title,
    'host': host,
    'username': username,
    'address': address,
    'port': port,
  };

  factory LogMetadata.fromJson(Map<String, dynamic> row) => LogMetadata(
    title: row['title'] as String,
    host: row['host'] as String,
    username: row['username'] as String,
    address: row['address'] as String,
    port: row['port'] as int?,
    startedAt: DateTime.parse(row['at'] as String),
  );
}

/// Encrypted, length-delimited records. Crash truncation is reported on read.
/// Recording follows [LogPolicy] and can be stopped for an individual session.
class SessionLog {
  SessionLog._(
    this.file,
    this._output,
    this._key,
    this.maxBytes,
    this.policy,
    this._budget,
    this._directoryKey,
    this.rolling,
    this._header,
    Random? random,
  ) : _redactor = policy.redact && policy.redactRules.isNotEmpty
          ? _RegexRedactor(policy.redactRules, random ?? Random.secure())
          : null;
  File file;
  RandomAccessFile _output;
  final Uint8List _key;
  final int maxBytes;
  final bool rolling;
  final Uint8List? _header;
  final LogPolicy policy;
  final _LogBudget _budget;
  final String _directoryKey;
  final _RegexRedactor? _redactor;
  bool limited = false, _closed = false;
  int _bytes = 0;
  int? _columns, _rows;
  static final _active = <File>[];
  static final _budgets = <String, _LogBudget>{};

  /// Largest file the viewer accepts. New logs roll before reaching the
  /// per-host policy cap, whose largest choice is this size.
  static const int maxFileBytes = 128 * 1024 * 1024;

  /// Host-specific directory under `logs`. Host ids normally use URL-safe
  /// base64, but imported or older ids may contain separators or reserved
  /// characters, so every non-portable character is replaced.
  static Directory directoryForHost(Directory root, String? hostId) {
    final raw = hostId?.trim() ?? '';
    final safe = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final name = safe.isEmpty || safe == '.' || safe == '..' ? 'local' : safe;
    return Directory(p.join(root.path, name));
  }

  /// Prunes the legacy flat `logs` directory and every per-host subdirectory
  /// with its own independent budget.
  static Future<bool> pruneTree(Directory root, {LogPolicy? policy}) async {
    final selected = policy ?? LogPolicy();
    var withinBudget = true;
    if (root.existsSync()) {
      withinBudget = _pruneSync(root, selected);
      for (final entry in root.listSync(followLinks: false)) {
        if (entry is! Directory) continue;
        if (!_pruneSync(entry, selected)) withinBudget = false;
      }
    }
    return withinBudget;
  }

  /// Stable key for the shared budget map. This is only a map key: file
  /// identity is decided by [isActive], never by this string.
  static String _directoryBudgetKey(Directory directory) {
    final normalized = p.normalize(directory.absolute.path);
    // Windows paths are case-insensitive; a case-folded map key keeps the same
    // directory from creating separate budgets even if callers spell it
    // differently. This does not claim to equal a filesystem identity.
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  /// Lexical comparison for cases where one path no longer exists.
  static bool _samePath(String a, String b) =>
      p.equals(p.normalize(a), p.normalize(b));

  /// True when [file] refers to a log this isolate still keeps open.
  ///
  /// The filesystem object identity is authoritative: Windows may report the
  /// same file through different separators, casing, or 8.3/long names. A
  /// lexical fallback keeps expired active entries recognisable after an
  /// external delete.
  static bool isActive(File file) {
    for (final active in _active) {
      if (identical(active, file) || _samePath(active.path, file.path)) {
        return true;
      }
      try {
        if (FileSystemEntity.identicalSync(active.path, file.path)) return true;
      } on FileSystemException {
        // One side does not exist; the lexical check above already ran.
      }
    }
    return false;
  }

  static Future<bool> prune(Directory directory, {LogPolicy? policy}) async {
    // The only production caller without a policy is the MCP audit log, which
    // predates the per-host policy and keeps its historical 64 MiB cap.
    final selected = policy ?? LogPolicy(maxTotalBytes: 64 * 1024 * 1024);
    final budget = _budgets[_directoryBudgetKey(directory)];
    if (budget != null) budget.policy = selected;
    return _pruneSync(directory, selected);
  }

  /// Deletes one inactive log. A Windows handle held elsewhere (errno 32)
  /// must not abort the whole prune; `false` means the file still exists and
  /// its bytes stay charged to the budget.
  static bool _delete(File file) {
    try {
      file.deleteSync();
      return true;
    } on FileSystemException {
      return !file.existsSync();
    }
  }

  // Kept synchronous with append: cleanup and allocation cannot race another
  // session's write on this isolate. Active files count toward the same budget.
  static bool _pruneSync(
    Directory directory,
    LogPolicy policy, {
    int reserve = 0,
  }) {
    if (!directory.existsSync()) return true;
    final cutoff = DateTime.now().subtract(
      Duration(days: policy.retentionDays),
    );
    final files = <({File file, FileStat stat})>[];
    var total = 0;
    for (final entry in directory.listSync(followLinks: false)) {
      if (entry is! File || !entry.path.endsWith('.salp-log')) continue;
      final active = isActive(entry);
      final FileStat stat;
      try {
        stat = entry.statSync();
      } on FileSystemException {
        // Vanished between listing and stat: nothing to charge or delete.
        continue;
      }
      if (!active && stat.modified.isBefore(cutoff)) {
        if (!_delete(entry)) total += stat.size;
        continue;
      }
      total += stat.size;
      if (!active) files.add((file: entry, stat: stat));
    }
    files.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    for (final entry in files) {
      if (total + reserve <= policy.maxTotalBytes) break;
      if (_delete(entry.file)) total -= entry.stat.size;
      // A failed delete leaves the size counted, so the returned limit stays
      // conservative instead of pretending capacity was reclaimed.
    }
    final budget = _budgets[_directoryBudgetKey(directory)];
    if (budget != null) budget.total = total;
    return total + reserve <= policy.maxTotalBytes;
  }

  static Future<SessionLog> start(
    Directory directory,
    Uint8List key, {
    int maxBytes = 16 * 1024 * 1024,
    bool rolling = false,
    LogPolicy? policy,
    Random? random,
    LogMetadata? metadata,
  }) async {
    final clear = metadata == null
        ? null
        : utf8.encode(jsonEncode(metadata.toJson()));
    if (clear != null && clear.length > 32 * 1024) {
      throw const FormatException('Log metadata is too large');
    }
    final header = clear == null
        ? null
        : VaultCipher().seal(Uint8List.fromList(clear), key);
    final selected = policy ?? LogPolicy();
    directory.createSync(recursive: true);
    final keyId = _directoryBudgetKey(directory);
    final budget = _budgets.putIfAbsent(keyId, () => _LogBudget(selected));
    budget.policy = selected;
    _pruneSync(directory, selected);
    final file = _createFile(directory);
    final output = file.openSync(mode: FileMode.writeOnly);
    _active.add(file);
    budget.writers++;
    final log = SessionLog._(
      file,
      output,
      key,
      maxBytes,
      selected,
      budget,
      keyId,
      rolling,
      header,
      random,
    );
    try {
      if (!log._writeHeader()) {
        throw const FormatException('Log metadata exceeds the log budget');
      }
      return log;
    } catch (_) {
      try {
        await log.close();
      } finally {
        _delete(file);
      }
      rethrow;
    }
  }

  bool _writeHeader() {
    final header = _header;
    if (header == null) return true;
    final size = header.length + 4;
    if (size > maxBytes ||
        !_pruneSync(file.parent, _budget.policy, reserve: size)) {
      limited = true;
      return false;
    }
    final length = ByteData(4)..setUint32(0, header.length);
    _output.writeFromSync(length.buffer.asUint8List());
    _output.writeFromSync(header);
    _output.flushSync();
    _bytes += size;
    _budget.total += size;
    return true;
  }

  static File _createFile(Directory directory) {
    final id = base64Url.encode(VaultCipher.randomBytes(12));
    final file = File(
      p.join(
        directory.path,
        '${DateTime.now().millisecondsSinceEpoch}-$id.salp-log',
      ),
    );
    file.createSync(exclusive: true);
    return file;
  }

  bool append(String text, {bool flush = false}) {
    if (_closed || limited) return false;
    if (text.length > maxBytes) {
      limited = true;
      return false;
    }
    return _writeRecord(_redactor?.add(text) ?? text, flush: flush);
  }

  /// No redactor flush: a secret may still be split across network chunks.
  bool resize(int columns, int rows) {
    if (_closed || limited) return false;
    if (!validLogSize(columns, rows) ||
        (_columns == columns && _rows == rows)) {
      return true;
    }
    _columns = columns;
    _rows = rows;
    return _writeRecord('', event: 'resize', flush: true);
  }

  /// Emits any line-buffered text without closing the log. Used when a
  /// transport disconnects so redacted output is not left only in memory.
  void flush() {
    if (_closed || limited) return;
    _writeRecord(_redactor?.add('', finalChunk: true) ?? '', flush: true);
  }

  bool _writeRecord(String text, {bool flush = false, String? event}) {
    if (text.isEmpty && event == null) return true;
    final bytes = VaultCipher().seal(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'at': DateTime.now().toUtc().toIso8601String(),
            'text': text,
            'event': ?event,
            // Each output is independently sized, including in rolled files.
            if (_columns != null) 'columns': _columns,
            if (_rows != null) 'rows': _rows,
          }),
        ),
      ),
      _key,
    );
    final recordSize = bytes.length + 4;
    if (recordSize + (_header == null ? 0 : _header.length + 4) > maxBytes) {
      limited = true;
      return false;
    }
    final size = ByteData(4)..setUint32(0, bytes.length);
    try {
      if (_bytes + recordSize > maxBytes) {
        if (!rolling || !_roll()) {
          limited = true;
          return false;
        }
      }
      if (_budget.total + recordSize > _budget.policy.maxTotalBytes &&
          !_pruneSync(file.parent, _budget.policy, reserve: recordSize)) {
        limited = true;
        return false;
      }
      _output.writeFromSync(size.buffer.asUint8List());
      _output.writeFromSync(bytes);
      if (flush) _output.flushSync();
      _bytes += bytes.length + 4;
      _budget.total += bytes.length + 4;
    } catch (_) {
      limited = true;
      // A failed write can have partially advanced the file. Refresh all sizes
      // before another writer can allocate against the shared budget.
      _pruneSync(file.parent, _budget.policy);
      rethrow;
    }
    return true;
  }

  /// Starts a fresh file in the same host directory. The finished file stops
  /// being active before the budget check runs, so the ordinary oldest-first
  /// prune can reclaim it when the host total would exceed the cap.
  bool _roll() {
    final next = _createFile(file.parent);
    RandomAccessFile? output;
    try {
      output = next.openSync(mode: FileMode.writeOnly);
      _output.closeSync();
    } catch (_) {
      try {
        output?.closeSync();
      } catch (_) {
        // The original failure is the one that matters.
      }
      try {
        next.deleteSync();
      } catch (_) {
        // A leftover empty file is still charged by the next prune.
      }
      rethrow;
    }
    _active.removeWhere((active) => identical(active, file));
    file = next;
    _output = output;
    _active.add(next);
    _bytes = 0;
    return _writeHeader();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      if (!limited) {
        _writeRecord(_redactor?.add('', finalChunk: true) ?? '');
      }
      await _output.flush();
    } finally {
      _redactor?.clear();
      try {
        await _output.close();
      } finally {
        _active.removeWhere((active) => identical(active, file));
        _budget.writers--;
        if (_budget.writers == 0) _budgets.remove(_directoryKey);
      }
    }
  }

  static Future<List<Map<String, dynamic>>> read(
    File file,
    Uint8List key, {
    bool includeEvents = false,
  }) async {
    if (await file.length() > maxFileBytes) {
      throw LocalizedFormatException((l10n) => l10n.storageSessionLogTooLarge);
    }
    final bytes = await file.readAsBytes();
    final rows = <Map<String, dynamic>>[];
    var offset = 0;
    while (offset < bytes.length) {
      if (bytes.length - offset < 4) {
        throw LocalizedFormatException(
          (l10n) => l10n.storageSessionLogTruncated,
        );
      }
      final length = ByteData.sublistView(
        bytes,
        offset,
        offset + 4,
      ).getUint32(0);
      offset += 4;
      if (length < 33 || length > bytes.length - offset) {
        throw LocalizedFormatException(
          (l10n) => l10n.storageSessionLogRecordTruncated,
        );
      }
      final clear = VaultCipher().open(
        Uint8List.sublistView(bytes, offset, offset + length),
        key,
      );
      final row = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(clear)) as Map,
      );
      if ((row['type'] != 'session' || row['version'] != 1) &&
          (includeEvents || row['event'] != 'resize')) {
        rows.add(row);
      }
      offset += length;
    }
    return rows;
  }

  /// Reads at most one bounded encrypted record, never the terminal body.
  static Future<LogMetadata?> readMetadata(File file, Uint8List key) async {
    final input = await file.open();
    try {
      final prefix = await input.read(4);
      if (prefix.isEmpty) return null;
      if (prefix.length != 4) {
        throw const FormatException('Incomplete log header');
      }
      final length = ByteData.sublistView(prefix).getUint32(0);
      // Legacy first output records can be larger; they cannot be a metadata
      // header emitted by this writer and need not be loaded for the listing.
      if (length > 64 * 1024) return null;
      if (length < 33) throw const FormatException('Invalid log header');
      final bytes = await input.read(length);
      if (bytes.length != length) {
        throw const FormatException('Incomplete log header');
      }
      final row = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(VaultCipher().open(bytes, key))) as Map,
      );
      return row['type'] == 'session' && row['version'] == 1
          ? LogMetadata.fromJson(row)
          : null;
    } finally {
      await input.close();
    }
  }
}

/// Applies each regex to a complete line. A line is emitted only after its LF
/// arrives, the log closes, or the pending buffer exceeds [_maxPending]. A
/// match never spans lines, and a forced flush keeps a tail overlap so a match
/// cut by the flush is completed with later text instead of leaking a half.
///
/// Every rule runs against the original line. All matches are pooled before
/// any replacement, so no rule can ever match text produced by another rule.
class _RegexRedactor {
  _RegexRedactor(List<String> rules, this._random) {
    for (final rule in rules) {
      try {
        _rules.add(RegExp(rule));
      } on FormatException {
        // LogPolicy validates before construction; keep the log writable even
        // if a caller bypasses that check.
      }
    }
  }

  static const _maxPending = 4096;

  /// A forced flush cuts this far from the end and keeps the rest buffered.
  /// Typical secrets are much shorter, so a match straddling the cut is kept
  /// whole (or, when longer than this window, emitted as one token). The
  /// retained tail stays below [_maxPending]: at most 2 * [_overlap] - 1.
  static const _overlap = 1024;

  /// Emitted instead of the original text when redaction itself fails. It has
  /// no relation to the input, so a failing rule cannot leak the line.
  static const _failedToken = '<redaction-failed>';
  static const _alphabet = '0123456789!@#\$%^&*()-_=+[]{};:,.?/（）！＠＃＆＊￥';

  final Random _random;
  final _rules = <RegExp>[];
  String _pending = '';

  void clear() => _pending = '';

  String add(String text, {bool finalChunk = false}) {
    _pending += text;
    final output = StringBuffer();
    var start = 0;
    while (true) {
      final newline = _pending.indexOf('\n', start);
      if (newline < 0) break;
      // Anchors apply to the line body, not its terminator. Keep the original
      // `\n` or `\r\n` so the logged bytes are unchanged.
      var end = newline;
      if (end > start && _pending.codeUnitAt(end - 1) == 0x0d) end--;
      output.write(_redact(_pending.substring(start, end)));
      output.write(_pending.substring(end, newline + 1));
      start = newline + 1;
    }
    if (start > 0) _pending = _pending.substring(start);
    if (_pending.isNotEmpty) {
      if (finalChunk) {
        output.write(_redact(_pending));
        _pending = '';
      } else if (_pending.length > _maxPending) {
        output.write(_flushPending());
      }
    }
    return output.toString();
  }

  /// Emits the safe prefix of an over-long buffer and keeps the tail for the
  /// next chunk. The cut never falls inside a match: a short straddling match
  /// stays whole in the tail, while one longer than [_overlap] is emitted as a
  /// single token so the buffer cannot grow without bound.
  String _flushPending() {
    final total = _pending.length;
    var cut = total - _overlap;
    try {
      for (final match in _matches(_pending)) {
        if (match.start < cut && cut < match.end) {
          cut = match.end - match.start > _overlap ? match.end : match.start;
          break;
        }
      }
    } catch (_) {
      // Fail closed: the buffer may hold anything, so never echo it.
      _pending = '';
      return _failedToken;
    }
    final output = _redact(_pending.substring(0, cut));
    _pending = _pending.substring(cut);
    return output;
  }

  /// Chosen, non-overlapping intervals for [line]. Every rule runs against the
  /// untouched line, so a later rule never sees a token an earlier rule emitted.
  List<({int start, int end})> _matches(String line) {
    final matches = <({int start, int end})>[];
    for (final rule in _rules) {
      for (final match in rule.allMatches(line)) {
        if (match.start == match.end) continue;
        matches.add((start: match.start, end: match.end));
      }
    }
    if (matches.isEmpty) return matches;
    // Earlier starts win; at the same start the longer match is kept. A match
    // overlapping one already chosen is dropped, so each interval yields one
    // independent token.
    matches.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : b.end.compareTo(a.end);
    });
    final chosen = <({int start, int end})>[];
    var consumed = 0;
    var lastStart = -1;
    for (final match in matches) {
      if (match.start == lastStart || match.start < consumed) continue;
      chosen.add(match);
      lastStart = match.start;
      consumed = match.end;
    }
    return chosen;
  }

  String _redact(String line) {
    if (_rules.isEmpty) return line;
    try {
      final chosen = _matches(line);
      if (chosen.isEmpty) return line;
      final result = StringBuffer();
      var cursor = 0;
      for (final match in chosen) {
        result.write(line.substring(cursor, match.start));
        result.write(_token());
        cursor = match.end;
      }
      result.write(line.substring(cursor));
      return result.toString();
    } catch (_) {
      // Fail closed: never echo a line that could not be fully redacted.
      return _failedToken;
    }
  }

  String _token() {
    final length = 6 + _random.nextInt(7);
    final token = StringBuffer('<');
    for (var index = 0; index < length; index++) {
      token.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    token.write('>');
    return token.toString();
  }
}

class _LogBudget {
  _LogBudget(this.policy);
  LogPolicy policy;
  int total = 0;
  int writers = 0;
}
