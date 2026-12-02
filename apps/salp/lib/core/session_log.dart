import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../l10n/localization.dart';
import 'vault_cipher.dart';
import 'log_policy.dart';

/// Encrypted, length-delimited records. Crash truncation is reported on read.
/// Nothing is logged until the human explicitly enables it for this session.
class SessionLog {
  SessionLog._(
    this.file,
    this._output,
    this._key,
    this.maxBytes,
    this.policy,
    this._budget,
    this._directoryKey,
  ) : _redactor = policy.redact && policy.secrets.isNotEmpty
          ? _LiteralRedactor(policy.secrets)
          : null;
  final File file;
  final RandomAccessFile _output;
  final Uint8List _key;
  final int maxBytes;
  final LogPolicy policy;
  final _LogBudget _budget;
  final String _directoryKey;
  final _LiteralRedactor? _redactor;
  bool limited = false, _closed = false;
  int _bytes = 0;
  static final _active = <File>[];
  static final _budgets = <String, _LogBudget>{};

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
    final selected = policy ?? LogPolicy();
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
    LogPolicy? policy,
  }) async {
    final selected = policy ?? LogPolicy();
    directory.createSync(recursive: true);
    final keyId = _directoryBudgetKey(directory);
    final budget = _budgets.putIfAbsent(
      keyId,
      () => _LogBudget(selected),
    );
    budget.policy = selected;
    _pruneSync(directory, selected);
    final id = base64Url.encode(VaultCipher.randomBytes(12));
    final file = File(
      p.join(
        directory.path,
        '${DateTime.now().millisecondsSinceEpoch}-$id.salp-log',
      ),
    );
    file.createSync(exclusive: true);
    final output = file.openSync(mode: FileMode.writeOnly);
    _active.add(file);
    budget.writers++;
    return SessionLog._(file, output, key, maxBytes, selected, budget, keyId);
  }

  bool append(String text, {bool flush = false}) {
    if (_closed || limited) return false;
    if (text.length > maxBytes) {
      limited = true;
      return false;
    }
    return _writeRecord(_redactor?.add(text) ?? text, flush: flush);
  }

  bool _writeRecord(String text, {bool flush = false}) {
    if (text.isEmpty) return true;
    final bytes = VaultCipher().seal(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'at': DateTime.now().toUtc().toIso8601String(),
            'text': text,
          }),
        ),
      ),
      _key,
    );
    if (_bytes + bytes.length + 4 > maxBytes) {
      limited = true;
      return false;
    }
    final size = ByteData(4)..setUint32(0, bytes.length);
    try {
      final recordSize = bytes.length + 4;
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
    Uint8List key,
  ) async {
    if (await file.length() > 16 * 1024 * 1024) {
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
      rows.add(
        Map<String, dynamic>.from(jsonDecode(utf8.decode(clear)) as Map),
      );
      offset += length;
    }
    return rows;
  }
}

/// Multi-pattern literal search with failure links. Each source unit advances
/// the automaton once; long shared prefixes cannot cause a full word comparison
/// at every position. At most 32 terminal matches are inspected per unit.
class _LiteralRedactor {
  _LiteralRedactor(List<String> secrets) {
    _root.failure = _root;
    for (final secret in secrets.toSet()) {
      var node = _root;
      for (final unit in secret.codeUnits) {
        final depth = node.depth + 1;
        node = node.next.putIfAbsent(unit, () => _LiteralNode(depth));
      }
      node.lengths.add(secret.length);
    }
    final queue = <_LiteralNode>[];
    for (final child in _root.next.values) {
      child.failure = _root;
      queue.add(child);
    }
    for (var cursor = 0; cursor < queue.length; cursor++) {
      final parent = queue[cursor];
      for (final edge in parent.next.entries) {
        var fallback = parent.failure;
        while (!identical(fallback, _root) &&
            !fallback.next.containsKey(edge.key)) {
          fallback = fallback.failure;
        }
        final child = edge.value;
        child.failure = fallback.next[edge.key] ?? _root;
        child.lengths.addAll(child.failure.lengths);
        queue.add(child);
      }
    }
  }

  final _root = _LiteralNode(0);
  String _pending = '';

  void clear() => _pending = '';

  /// Greedy leftmost/longest matches, retaining only a suffix that could grow
  /// into a longer literal on the next chunk (or an incomplete surrogate pair).
  String add(String text, {bool finalChunk = false}) {
    final source = _pending + text;
    // A literal is at most 256 UTF-16 units; zero means no match at that start.
    final lengths = Uint16List(source.length);
    var state = _root;
    for (var end = 0; end < source.length; end++) {
      final unit = source.codeUnitAt(end);
      while (!identical(state, _root) && !state.next.containsKey(unit)) {
        state = state.failure;
      }
      state = state.next[unit] ?? _root;
      for (final length in state.lengths) {
        final start = end + 1 - length;
        if (length > lengths[start]) lengths[start] = length;
      }
    }
    final incomplete = <int>{};
    if (!finalChunk) {
      for (var node = state; !identical(node, _root); node = node.failure) {
        if (node.next.isNotEmpty) incomplete.add(source.length - node.depth);
      }
    }
    final output = StringBuffer();
    var offset = 0;
    var runStart = 0;
    while (offset < source.length) {
      if (incomplete.contains(offset)) break;
      final length = lengths[offset];
      if (length > 0) {
        output.write(source.substring(runStart, offset));
        output.write('[REDACTED]');
        offset += length;
        runStart = offset;
      } else {
        final unit = source.codeUnitAt(offset);
        if (!finalChunk &&
            offset == source.length - 1 &&
            unit >= 0xd800 &&
            unit <= 0xdbff) {
          break;
        }
        offset++;
      }
    }
    output.write(source.substring(runStart, offset));
    _pending = source.substring(offset);
    return output.toString();
  }
}

class _LiteralNode {
  _LiteralNode(this.depth);
  final int depth;
  final next = <int, _LiteralNode>{};
  final lengths = <int>[];
  late final _LiteralNode failure;
}

class _LogBudget {
  _LogBudget(this.policy);
  LogPolicy policy;
  int total = 0;
  int writers = 0;
}
