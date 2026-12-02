// Port of the pinned NyaTerm v2.0.8 structured logical-line parser.
//
// Source (pinned):
// https://github.com/nyakang/nyaterm/blob/8b96df3893f9d704b613866081d06dd0b96c6c3f/crates/nyaterm-terminal-gpui/src/semantic_roles.rs
// Scanners (prompt, permissions, shell command/path):
// https://github.com/nyakang/nyaterm/blob/8b96df3893f9d704b613866081d06dd0b96c6c3f/crates/nyaterm-terminal-gpui/src/semantic.rs
// Copyright the NyaTerm authors. Licensed under the Apache License, Version 2.0
// (https://www.apache.org/licenses/LICENSE-2.0).
//
// All ranges below are UTF-8 *byte* offsets, exactly like the upstream Rust
// implementation. `TerminalHighlighter` converts them to the UTF-16 offsets of
// its snapshot before painting, so wide characters and surrogate pairs can
// never be split.
//
// `builtin-link` and `builtin-weekday` are catalogue entries at the pinned
// upstream commit but have no consumer in `semantic_roles.rs` or
// `semantic.rs`. Salp adapts them transparently: link reuses the exact
// `builtin-url` pattern, weekday reuses the weekday alternatives already
// embedded in the pinned `builtin-datetime` pattern. Both are documented Salp
// adapters, not upstream behaviours.

import 'dart:convert';

const maxLineRoleBytes = 8 * 1024;

/// Exact URL pattern from the `builtin-url` catalogue entry at the pin, reused
/// by the Salp `builtin-link` adapter.
const urlHighlightPattern =
    r'(?i)\b(?:https?|ftp|wss?)://[-\w+&@#/%?=~_|!:,.;]*[-\w+&@#/%=~_|]';

/// Weekday alternatives already present in the pinned `builtin-datetime`
/// generic pattern, reused by the Salp `builtin-weekday` adapter.
const weekdayPattern = 'Mon|Tues?|Wed|Thu|Thur|Fri|Sat|Sun';

enum LineRole {
  ipOutput,
  fileListingOutput,
  psOutput,
  psFullOutput,
  gitDiffOutput,
  gitLogOutput,
  fileStatOutput,
  fileAclOutput,
  testOutput,
  rustToolOutput,
  cCompilerOutput,
  sqlOutput,
  gitStatusOutput,
  containerOutput,
  systemdOutput,
  socketOutput,
  diskUsageOutput,
  memoryUsageOutput,
  buildOutput,
  logOutput,
  networkConfigOutput,
  unknown,
}

/// A parsed field: UTF-8 byte range plus the built-in category id that colours
/// it. Priorities mirror the upstream values (lower wins only on identical
/// bounds).
class RoleField {
  const RoleField(this.start, this.end, this.rule, this.priority);
  final int start;
  final int end;
  final String rule;
  final int priority;
}

/// The substring covered by [field], decoded safely.
String roleFieldText(String line, RoleField field) =>
    utf8.decode(utf8.encode(line).sublist(field.start, field.end));

class _Rune {
  const _Rune(this.cp, this.start, this.end);
  final int cp;
  final int start;
  final int end;
}

class _Line {
  _Line(this.text) : bytes = utf8.encode(text) {
    var offset = 0;
    var index = 0;
    while (index < text.length) {
      final unit = text.codeUnitAt(index);
      int cp;
      int units;
      if (unit >= 0xD800 &&
          unit <= 0xDBFF &&
          index + 1 < text.length &&
          text.codeUnitAt(index + 1) >= 0xDC00 &&
          text.codeUnitAt(index + 1) <= 0xDFFF) {
        cp = 0x10000 +
            ((unit - 0xD800) << 10) +
            (text.codeUnitAt(index + 1) - 0xDC00);
        units = 2;
      } else {
        cp = unit;
        units = 1;
      }
      final width = cp <= 0x7F
          ? 1
          : cp <= 0x7FF
          ? 2
          : cp <= 0xFFFF
          ? 3
          : 4;
      runes.add(_Rune(cp, offset, offset + width));
      offset += width;
      index += units;
    }
  }

  final String text;
  final List<int> bytes;
  final runes = <_Rune>[];

  int get length => bytes.length;
  int byteAt(int index) => bytes[index];

  String sub(int start, int end) => utf8.decode(bytes.sublist(start, end));

  bool startsWith(String value, [int at = 0]) {
    final needle = utf8.encode(value);
    if (at < 0 || at + needle.length > bytes.length) return false;
    for (var i = 0; i < needle.length; i++) {
      if (bytes[at + i] != needle[i]) return false;
    }
    return true;
  }

  int? findText(String needle, [int from = 0]) {
    final pattern = utf8.encode(needle);
    if (pattern.isEmpty) return from;
    for (var i = from; i + pattern.length <= bytes.length; i++) {
      var hit = true;
      for (var j = 0; j < pattern.length; j++) {
        if (bytes[i + j] != pattern[j]) {
          hit = false;
          break;
        }
      }
      if (hit) return i;
    }
    return null;
  }

  int? findByte(int value, [int from = 0]) {
    for (var i = from; i < bytes.length; i++) {
      if (bytes[i] == value) return i;
    }
    return null;
  }

  int? rfindByte(int value, int start, int end) {
    for (var i = (end < bytes.length ? end : bytes.length) - 1;
        i >= start;
        i--) {
      if (bytes[i] == value) return i;
    }
    return null;
  }

  int get trimmedStart {
    for (final rune in runes) {
      if (!_isWhitespace(rune.cp)) return rune.start;
    }
    return bytes.length;
  }

  int get trimmedEnd {
    for (var i = runes.length - 1; i >= 0; i--) {
      if (!_isWhitespace(runes[i].cp)) return runes[i].end;
    }
    return 0;
  }

  _Rune? runeAtStart(int offset) {
    for (final rune in runes) {
      if (rune.start == offset) return rune;
      if (rune.start > offset) return null;
    }
    return null;
  }

  /// End offset of the last whitespace rune strictly before [offset].
  int? lastWhitespaceEndBefore(int offset) {
    int? found;
    for (final rune in runes) {
      if (rune.start >= offset) break;
      if (_isWhitespace(rune.cp)) found = rune.end;
    }
    return found;
  }

  List<(int, int)> words([int start = 0, int? end]) {
    final out = <(int, int)>[];
    final limit = end ?? bytes.length;
    int? wordStart;
    for (final rune in runes) {
      if (rune.start < start || rune.start >= limit) continue;
      if (_isWhitespace(rune.cp)) {
        if (wordStart != null) {
          out.add((wordStart, rune.start));
          wordStart = null;
        }
      } else {
        wordStart ??= rune.start;
      }
    }
    if (wordStart != null && wordStart < limit) out.add((wordStart, limit));
    return out;
  }

  bool isBoundary(int offset) =>
      offset == 0 ||
      offset == bytes.length ||
      (bytes[offset] & 0xC0) != 0x80;

  List<RoleField> validated(List<RoleField> fields) {
    for (final field in fields) {
      if (field.start < 0 ||
          field.end > bytes.length ||
          field.start >= field.end ||
          !isBoundary(field.start) ||
          !isBoundary(field.end)) {
        return const [];
      }
    }
    return fields;
  }
}

bool _isWhitespace(int cp) =>
    cp == 0x20 ||
    (cp >= 0x09 && cp <= 0x0D) ||
    cp == 0x85 ||
    cp == 0xA0 ||
    cp == 0x1680 ||
    (cp >= 0x2000 && cp <= 0x200A) ||
    cp == 0x2028 ||
    cp == 0x2029 ||
    cp == 0x202F ||
    cp == 0x205F ||
    cp == 0x3000;

bool _isAsciiDigit(int b) => b >= 0x30 && b <= 0x39;
bool _isAsciiHex(int b) =>
    _isAsciiDigit(b) || (b >= 0x41 && b <= 0x46) || (b >= 0x61 && b <= 0x66);
bool _isAsciiAlpha(int b) =>
    (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A);
bool _isAsciiAlnum(int b) => _isAsciiDigit(b) || _isAsciiAlpha(b);
bool _isSpaceByte(int b) =>
    b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D || b == 0x0B || b == 0x0C;

bool isUint(String value) =>
    value.isNotEmpty && value.codeUnits.every(_isAsciiDigit);

bool isDecimal(String value) =>
    value.contains('.') &&
    value.codeUnits.every((b) => _isAsciiDigit(b) || b == 0x2E);

bool isTty(String value) =>
    value == '?' ||
    value == 'console' ||
    value.startsWith('pts/') ||
    value.startsWith('tty');

bool looksLikePsState(String value) {
  if (value.isEmpty || value.length > 4) return false;
  final units = value.codeUnits;
  const states = {
    0x52, 0x53, 0x44, 0x54, 0x5A, 0x49, 0x4E, 0x57, 0x58, 0x4B, 0x50,
  };
  if (!states.contains(units.first)) return false;
  const modifiers = {0x3C, 0x3E, 0x4E, 0x4C, 0x73, 0x6C, 0x2B};
  for (final unit in units.skip(1)) {
    if (!modifiers.contains(unit)) return false;
  }
  return true;
}

bool looksLikeClock(String value) {
  final parts = value.split(':');
  if (parts.length < 2 || parts.length > 3) return false;
  if (!isUint(parts[0]) || parts[1].length != 2 || !isUint(parts[1])) {
    return false;
  }
  if (parts.length == 2) return true;
  return parts[2].length == 2 && isUint(parts[2]);
}

bool looksLikeStartTime(String value) {
  if (value.isEmpty) return false;
  if (_isAsciiDigit(value.codeUnitAt(0))) return true;
  return value.length >= 3 && isMonth(value.substring(0, 3));
}

bool isMonth(String token) => const {
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
}.contains(token);

LineRole detectLineRole(String source) => _detect(_Line(source));

LineRole _detect(_Line line) {
  if (line.length > maxLineRoleBytes) return LineRole.unknown;
  final start = line.trimmedStart;
  final end = line.trimmedEnd;
  if (start >= end) return LineRole.unknown;
  final trimmed = line.sub(start, end);

  final words = line.words(start, end);
  final first = words.isEmpty ? '' : line.sub(words[0].$1, words[0].$2);
  final processRow =
      words.length > 1 && isUint(line.sub(words[1].$1, words[1].$2));

  if ((first == 'UID' || first == 'USER') && trimmed.contains('PPID')) {
    return LineRole.psFullOutput;
  }
  if ((first == 'USER' || first == 'UID') &&
      trimmed.contains('PID') &&
      (trimmed.contains('COMMAND') || trimmed.contains('CMD'))) {
    return LineRole.psOutput;
  }
  if (processRow && _looksLikePsAuxRow(trimmed)) return LineRole.psOutput;
  if (processRow && _looksLikePsFullRow(trimmed)) return LineRole.psFullOutput;

  if (trimmed.startsWith('diff --git ') ||
      trimmed.startsWith('@@ ') ||
      trimmed.startsWith('--- a/') ||
      trimmed.startsWith('+++ b/') ||
      (trimmed.startsWith('index ') && trimmed.contains('..'))) {
    return LineRole.gitDiffOutput;
  }
  if (trimmed.startsWith('Author: ') ||
      trimmed.startsWith('Date:   ') ||
      trimmed.startsWith('Merge: ') ||
      (trimmed.startsWith('commit ') &&
          (words.length > 1 &&
              words[1].$2 - words[1].$1 >= 7 &&
              line
                  .sub(words[1].$1, words[1].$2)
                  .codeUnits
                  .every(_isAsciiHex)))) {
    return LineRole.gitLogOutput;
  }

  if (_looksLikeFileListing(trimmed)) return LineRole.fileListingOutput;

  if (_looksLikeIpHeading(trimmed) ||
      trimmed.startsWith('inet ') ||
      trimmed.startsWith('inet6 ')) {
    return LineRole.ipOutput;
  }

  if (_looksLikeGitStatus(line)) return LineRole.gitStatusOutput;
  if (_looksLikeDockerPs(trimmed)) return LineRole.containerOutput;
  if (_looksLikeSystemctl(trimmed)) return LineRole.systemdOutput;

  if ((trimmed.startsWith('File: ') && line.text.startsWith(' ')) ||
      (trimmed.startsWith('Size: ') && trimmed.contains('Blocks:')) ||
      (trimmed.startsWith('Access: (') && trimmed.contains('Uid:')) ||
      (line.text.startsWith(' ') &&
          (trimmed.startsWith('Modify: ') ||
              trimmed.startsWith('Change: ') ||
              trimmed.startsWith('Birth: ')))) {
    return LineRole.fileStatOutput;
  }
  if (trimmed.startsWith('# file: ') ||
      trimmed.startsWith('user::') ||
      trimmed.startsWith('group::') ||
      trimmed.startsWith('other::') ||
      trimmed.startsWith('mask::') ||
      trimmed.startsWith('default:')) {
    return LineRole.fileAclOutput;
  }
  if (_looksLikeTestOutput(trimmed)) return LineRole.testOutput;
  if (_looksLikeSocketTable(trimmed)) return LineRole.socketOutput;

  if (trimmed.startsWith('Mem:') ||
      trimmed.startsWith('Swap:') ||
      (trimmed.startsWith('total') &&
          trimmed.contains('free') &&
          trimmed.contains('buff'))) {
    return LineRole.memoryUsageOutput;
  }
  if (_looksLikeDiskUsage(trimmed)) return LineRole.diskUsageOutput;

  if (first.contains(':') && _looksLikeCompilerLocation(trimmed)) {
    return LineRole.cCompilerOutput;
  }
  if (_looksLikeCargoProgress(line.text, trimmed)) {
    return LineRole.rustToolOutput;
  }
  if (_looksLikeBuildDiagnostic(trimmed)) return LineRole.buildOutput;
  if (_looksLikeSqlStatement(trimmed)) return LineRole.sqlOutput;
  if (_looksLikeLogLine(line.text)) return LineRole.logOutput;
  if (_looksLikeNetworkConfig(line.text)) return LineRole.networkConfigOutput;
  return LineRole.unknown;
}

List<RoleField> roleFields(LineRole role, String source) =>
    _roleFields(role, _Line(source));

List<RoleField> _roleFields(LineRole role, _Line line) {
  if (line.length > maxLineRoleBytes) return const [];
  final fields = switch (role) {
    LineRole.ipOutput => _ipFields(line),
    LineRole.fileListingOutput => _fileListingFields(line),
    LineRole.psOutput => _psFields(line),
    LineRole.psFullOutput => _psFullFields(line),
    LineRole.gitDiffOutput => _gitDiffFields(line),
    LineRole.gitLogOutput => _gitLogFields(line),
    LineRole.fileStatOutput => _fileStatFields(line),
    LineRole.fileAclOutput => _fileAclFields(line),
    LineRole.testOutput => _testFields(line),
    LineRole.rustToolOutput => _rustToolFields(line),
    LineRole.cCompilerOutput => _cCompilerFields(line),
    LineRole.sqlOutput => _sqlFields(line),
    LineRole.gitStatusOutput => _gitStatusFields(line),
    LineRole.containerOutput => _containerFields(line),
    LineRole.systemdOutput => _systemdFields(line),
    LineRole.socketOutput => _socketFields(line),
    LineRole.diskUsageOutput => _diskUsageFields(line),
    LineRole.memoryUsageOutput => _diskUsageFields(line),
    LineRole.buildOutput => _buildFields(line),
    LineRole.logOutput => _logFields(line),
    LineRole.networkConfigOutput => _networkConfigFields(line),
    LineRole.unknown => const <RoleField>[],
  };
  return line.validated(fields);
}

// ── ip addr ──────────────────────────────────────────────────────────────

List<RoleField> _ipFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;
  final colon = line.findText(':', trimmedStart);
  if (colon != null) {
    final index = line.sub(trimmedStart, colon);
    if (index.isNotEmpty && isUint(index)) {
      push(trimmedStart, colon, 'builtin-number', 96);
      final restStart = colon + 1;
      final rest = line.sub(restStart, line.length);
      final restTrim = rest.length - rest.trimLeft().length;
      final nameStart = restStart + restTrim;
      final nameColon = line.findText(':', nameStart);
      if (nameColon != null) {
        push(nameStart, nameColon, 'builtin-address', 96);
        final after = nameColon;
        final open = line.findText('<', after);
        final close = line.findText('>', after);
        if (open != null && close != null) {
          push(open + 1, close, 'builtin-constant', 94);
        }
        for (final (needle, rule) in const [
          ('mtu ', 'builtin-number'),
          ('state ', 'builtin-success'),
          ('qdisc ', 'builtin-constant'),
        ]) {
          final pos = line.findText(needle, nameColon);
          if (pos != null) {
            final valueStart = pos + needle.length;
            final valueEnd = _takeWhile(
              line,
              valueStart,
              (b) => _isAsciiAlnum(b) || b == 0x5F,
            );
            push(valueStart, valueEnd, rule, 95);
          }
        }
      }
    }
  }

  for (final (needle, rule) in const [
    ('inet ', 'builtin-info'),
    ('inet6 ', 'builtin-info'),
  ]) {
    final pos = line.findText(needle);
    if (pos != null) {
      final start = pos + needle.length;
      final end = _takeWhile(
        line,
        start,
        (b) => _isAsciiHex(b) || b == 0x2E || b == 0x3A || b == 0x2F,
      );
      push(start, end, rule, 96);
    }
  }
  for (final needle in const ['brd ', 'scope ', 'valid_lft ']) {
    final pos = line.findText(needle);
    if (pos != null) {
      final start = pos + needle.length;
      final end = _takeWhile(
        line,
        start,
        (b) => _isAsciiAlnum(b) || b == 0x2E || b == 0x3A || b == 0x5F,
      );
      push(start, end, 'builtin-constant', 93);
    }
  }
  return out;
}

// ── ls -l ────────────────────────────────────────────────────────────────

List<RoleField> _fileListingFields(_Line line) {
  final bodyStart = line.trimmedStart;
  final body = _Line(line.sub(bodyStart, line.length));
  if (!_looksLikeFileListing(body.text)) return const [];
  final fields = _fileListingBodyFields(body);
  for (var i = 0; i < fields.length; i++) {
    final field = fields[i];
    fields[i] = RoleField(
      field.start + bodyStart,
      field.end + bodyStart,
      field.rule,
      field.priority,
    );
  }
  return fields;
}

List<RoleField> _fileListingBodyFields(_Line line) {
  final out = <RoleField>[];
  if (line.length >= 10) {
    out.add(const RoleField(0, 1, 'builtin-comment', 97));
    for (var offset = 0; offset < 9; offset++) {
      final byte = line.byteAt(1 + offset);
      final rule = switch (byte) {
        0x72 => 'builtin-perm-read',
        0x77 => 'builtin-perm-write',
        0x78 => 'builtin-perm-execute',
        0x73 || 0x53 || 0x74 || 0x54 => 'builtin-perm-special',
        _ => null,
      };
      if (rule == null) continue;
      out.add(RoleField(1 + offset, 2 + offset, rule, 97));
    }
  }
  var bodyStart = 10 <= line.length ? 10 : line.length;
  if (bodyStart < line.length) {
    final byte = line.byteAt(bodyStart);
    if (byte == 0x2E || byte == 0x2B || byte == 0x40) bodyStart++;
  }
  final words = line.words(bodyStart);
  for (var column = 0; column < words.length && column < 5; column++) {
    final (wordStart, wordEnd) = words[column];
    final token = line.sub(wordStart, wordEnd);
    final rule = switch (column) {
      0 || 3 => 'builtin-number',
      4 => 'builtin-datetime',
      _ => '',
    };
    if (rule.isNotEmpty) {
      out.add(RoleField(wordStart, wordEnd, rule, 92));
    }
    if (column == 4 && isMonth(token)) {
      out.add(RoleField(wordStart, wordEnd, 'builtin-month', 93));
    }
  }
  return out;
}

// ── ps aux / ps -ef ──────────────────────────────────────────────────────

List<RoleField> _psFields(_Line line) {
  final out = <RoleField>[];
  var cursor = 0;
  var column = 0;
  while (cursor < line.length && column < 11) {
    while (cursor < line.length && line.byteAt(cursor) == 0x20) {
      cursor++;
    }
    final start = cursor;
    while (cursor < line.length && line.byteAt(cursor) != 0x20) {
      cursor++;
    }
    if (start == cursor) break;
    final rule = switch (column) {
      1 || 2 || 3 || 9 => 'builtin-number',
      _ => '',
    };
    if (rule.isNotEmpty) {
      out.add(RoleField(start, cursor, rule, 92));
    }
    column++;
  }
  return out;
}

List<RoleField> _psFullFields(_Line line) {
  final out = <RoleField>[];
  var cursor = 0;
  var column = 0;
  while (cursor < line.length && column < 7) {
    while (cursor < line.length && line.byteAt(cursor) == 0x20) {
      cursor++;
    }
    final start = cursor;
    while (cursor < line.length && line.byteAt(cursor) != 0x20) {
      cursor++;
    }
    if (start == cursor) break;
    final rule = switch (column) {
      1 || 2 => 'builtin-number',
      4 => 'builtin-datetime',
      6 => 'builtin-duration',
      _ => '',
    };
    if (rule.isNotEmpty) {
      out.add(RoleField(start, cursor, rule, 92));
    }
    column++;
  }
  if (column >= 7) {
    var start = cursor;
    while (start < line.length && _isSpaceByte(line.byteAt(start))) {
      start++;
    }
    if (start < line.length) {
      out.add(RoleField(start, line.length, 'builtin-command', 90));
    }
  }
  return out;
}

// ── git status ───────────────────────────────────────────────────────────

bool _looksLikeGitStatus(_Line line) {
  final text = line.text;
  return text.startsWith('On branch ') ||
      text.startsWith('Your branch is ') ||
      text.startsWith('Changes to be committed:') ||
      text.startsWith('Changes not staged for commit:') ||
      text.startsWith('Untracked files:') ||
      text.startsWith('nothing to commit') ||
      text.startsWith('no changes added to commit') ||
      (text.startsWith('\t') &&
          (text.contains('modified:') ||
              text.contains('new file:') ||
              text.contains('deleted:') ||
              text.contains('renamed:')));
}

List<RoleField> _gitStatusFields(_Line line) {
  final out = <RoleField>[];
  final trimmedStart = line.trimmedStart;

  if (line.startsWith('On branch ', trimmedStart)) {
    final start = trimmedStart + 'On branch '.length;
    if (start < line.length) {
      out.add(RoleField(start, line.length, 'builtin-success', 94));
    }
    return out;
  }

  for (final header in const [
    'Changes to be committed:',
    'Changes not staged for commit:',
    'Untracked files:',
    'nothing to commit',
    'no changes added to commit',
  ]) {
    if (line.startsWith(header, trimmedStart)) {
      out.add(
        RoleField(trimmedStart, trimmedStart + header.length, 'builtin-warn', 94),
      );
      return out;
    }
  }

  for (final (needle, rule) in const [
    ('modified:', 'builtin-error'),
    ('new file:', 'builtin-success'),
    ('deleted:', 'builtin-error'),
    ('renamed:', 'builtin-warn'),
  ]) {
    final pos = line.findText(needle, trimmedStart);
    if (pos == null) continue;
    out.add(RoleField(pos, pos + needle.length, rule, 95));
    var pathStart = pos + needle.length;
    while (pathStart < line.length && _isSpaceByte(line.byteAt(pathStart))) {
      pathStart++;
    }
    if (pathStart < line.length) {
      out.add(RoleField(pathStart, line.length, 'builtin-path', 93));
    }
    break;
  }
  return out;
}

// ── docker ps ────────────────────────────────────────────────────────────

bool _looksLikeDockerPs(String line) {
  if (line.startsWith('CONTAINER ID')) return true;
  if (line.startsWith('NAME') &&
      line.contains('IMAGE') &&
      line.contains('COMMAND')) {
    return true;
  }
  final bytes = utf8.encode(line);
  if (bytes.length <= 12) return false;
  for (var i = 0; i < 12; i++) {
    if (!_isAsciiHex(bytes[i])) return false;
  }
  return bytes[12] == 0x20;
}

List<RoleField> _containerFields(_Line line) {
  final out = <RoleField>[];
  final text = line.text;
  if (text.startsWith('CONTAINER ID') ||
      (text.startsWith('NAME') &&
          text.contains('IMAGE') &&
          text.contains('COMMAND'))) {
    return out;
  }
  final end = _takeWhile(line, 0, (b) => b != 0x20);
  if (end == 12) {
    out.add(const RoleField(0, 12, 'builtin-uuid', 93));
  }
  for (final (needle, rule) in const [
    ('Up ', 'builtin-success'),
    ('Exited', 'builtin-error'),
    ('Restarting', 'builtin-warn'),
    ('Created', 'builtin-constant'),
    ('Paused', 'builtin-warn'),
    ('(healthy)', 'builtin-success'),
    ('(unhealthy)', 'builtin-error'),
  ]) {
    final pos = line.findText(needle);
    if (pos != null) {
      final visible = needle.trimRight().length;
      out.add(RoleField(pos, pos + visible, rule, 95));
    }
  }
  return out;
}

// ── systemctl status ─────────────────────────────────────────────────────

bool _looksLikeSystemctl(String line) =>
    line.startsWith('●') ||
    line.startsWith('Active:') ||
    line.startsWith('Loaded:') ||
    line.startsWith('Main PID:') ||
    line.startsWith('Tasks:') ||
    line.startsWith('Memory:');

List<RoleField> _systemdFields(_Line line) {
  final out = <RoleField>[];
  for (final (needle, rule) in const [
    ('active (running)', 'builtin-success'),
    ('active (exited)', 'builtin-success'),
    ('active (waiting)', 'builtin-warn'),
    ('inactive (dead)', 'builtin-debug'),
    ('failed', 'builtin-error'),
    ('enabled', 'builtin-success'),
    ('disabled', 'builtin-debug'),
    ('loaded', 'builtin-constant'),
    ('not-found', 'builtin-error'),
  ]) {
    final pos = line.findText(needle);
    if (pos != null) {
      out.add(RoleField(pos, pos + needle.length, rule, 95));
    }
  }
  final since = line.findText(' since ');
  if (since != null) {
    final start = since + ' since '.length;
    if (start < line.length) {
      out.add(RoleField(start, line.length, 'builtin-datetime', 92));
    }
  }
  return out;
}

// ── ss / netstat ─────────────────────────────────────────────────────────

bool _looksLikeSocketTable(String line) {
  if (line.contains('Recv-Q') &&
      (line.contains('State') || line.startsWith('Netid'))) {
    return true;
  }
  if (line.startsWith('Active Internet connections') ||
      line.startsWith('Proto ')) {
    return true;
  }
  final fields = line.split(RegExp(r'\s+')).where((f) => f.isNotEmpty).toList();
  final first = fields.isEmpty ? '' : fields.first;
  const states = {
    'LISTEN',
    'ESTAB',
    'ESTABLISHED',
    'TIME-WAIT',
    'CLOSE-WAIT',
    'SYN-SENT',
    'SYN-RECV',
    'FIN-WAIT-1',
    'FIN-WAIT-2',
    'LAST-ACK',
    'CLOSING',
    'UNCONN',
  };
  if (states.contains(first) && fields.length >= 4) return true;
  return const {'tcp', 'tcp6', 'udp', 'udp6'}.contains(first) &&
      fields.length >= 5;
}

List<RoleField> _socketFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  if (line.startsWith('State') ||
      line.startsWith('Proto') ||
      line.startsWith('Active ') ||
      line.startsWith('Netid')) {
    return out;
  }

  for (final (state, rule) in const [
    ('LISTEN', 'builtin-success'),
    ('ESTAB', 'builtin-success'),
    ('UNCONN', 'builtin-info'),
    ('TIME-WAIT', 'builtin-warn'),
    ('CLOSE-WAIT', 'builtin-warn'),
    ('SYN-SENT', 'builtin-warn'),
    ('SYN-RECV', 'builtin-warn'),
    ('FIN-WAIT', 'builtin-warn'),
    ('LAST-ACK', 'builtin-warn'),
    ('CLOSING', 'builtin-warn'),
  ]) {
    final pos = line.findText(state);
    if (pos != null) {
      push(pos, pos + state.length, rule, 96);
      break;
    }
  }

  var search = 0;
  while (true) {
    final colon = line.findByte(0x3A, search);
    if (colon == null) break;
    final start = colon + 1;
    final end = _takeWhile(line, start, _isAsciiDigit);
    push(start, end, 'builtin-number', 94);
    search = colon + 1;
  }
  return out;
}

// ── df / du / free ───────────────────────────────────────────────────────

bool _looksLikeDiskUsage(String line) {
  if ((line.startsWith('Filesystem') || line.startsWith('文件系统')) &&
      (line.contains('Size') ||
          line.contains('Use%') ||
          line.contains('已用') ||
          line.contains('大小'))) {
    return true;
  }
  if (line.startsWith('Mem:') || line.startsWith('Swap:')) return true;
  final fields = line.split(RegExp(r'\s+')).where((f) => f.isNotEmpty).toList();
  final first = fields.isEmpty ? '' : fields.first;
  if (first == 'total' && line.contains('free')) return true;
  return (first.startsWith('/dev/') ||
          first == 'tmpfs' ||
          first == 'overlay' ||
          first == 'none' ||
          first.startsWith('/')) &&
      fields.any((token) => token.endsWith('%'));
}

List<RoleField> _diskUsageFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;
  final bodyStart = trimmedStart;
  final words = line.words(bodyStart);
  final body = line.sub(bodyStart, line.length);
  if (body.startsWith('Filesystem') ||
      body.startsWith('total') ||
      ((body.startsWith('Mem:') || body.startsWith('Swap:')) &&
          words.length <= 1)) {
    return out;
  }
  if (body.startsWith('Mem:') || body.startsWith('Swap:')) {
    push(trimmedStart, trimmedStart + 4, 'builtin-constant', 95);
  }

  int? lastTokenStart;
  if (words.isNotEmpty) {
    lastTokenStart = words.last.$1;
  }

  for (final (start, end) in words) {
    final token = line.sub(start, end);
    if (token.endsWith('%')) {
      final used = int.tryParse(token.substring(0, token.length - 1)) ?? 0;
      final rule = used >= 90
          ? 'builtin-error'
          : used >= 80
          ? 'builtin-warn'
          : 'builtin-number';
      push(start, end, rule, 96);
    } else if (_isSizeToken(token)) {
      push(start, end, 'builtin-size', 94);
    } else if (start == trimmedStart || start == lastTokenStart) {
      push(start, end, 'builtin-path', 94);
    }
  }
  return out;
}

bool _isSizeToken(String token) {
  var split = 0;
  while (split < token.length) {
    final unit = token.codeUnitAt(split);
    if (!_isAsciiDigit(unit) && unit != 0x2E) break;
    split++;
  }
  if (split == 0 || split == token.length) return false;
  return const {
    'B',
    'K',
    'M',
    'G',
    'T',
    'P',
    'Ki',
    'Mi',
    'Gi',
    'Ti',
    'Pi',
    'KB',
    'MB',
    'GB',
    'TB',
  }.contains(token.substring(split));
}

// ── build diagnostics ────────────────────────────────────────────────────

bool _looksLikeBuildDiagnostic(String line) {
  final trimmed = line.trimLeft();
  return trimmed.startsWith('error[') ||
      trimmed.startsWith('error:') ||
      trimmed.startsWith('warning:') ||
      trimmed.startsWith('note:') ||
      trimmed.startsWith('help:') ||
      trimmed.startsWith('--> ') ||
      trimmed.startsWith('make: ***') ||
      trimmed.startsWith('make[') ||
      trimmed.contains(': error: ') ||
      trimmed.contains(': warning: ') ||
      trimmed.contains(': note: ');
}

List<RoleField> _buildFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;
  for (final (needle, rule) in const [
    ('error', 'builtin-error'),
    ('warning', 'builtin-warn'),
    ('note', 'builtin-info'),
    ('help', 'builtin-constant'),
  ]) {
    final pos = line.findText(needle, trimmedStart);
    if (pos == null) continue;
    final after = pos + needle.length;
    if (line.startsWith('[', after) || line.startsWith(':', after)) {
      push(pos, after, rule, 96);
      break;
    }
  }

  final errorStart = line.findText('error[', trimmedStart);
  if (errorStart != null) {
    final codeStart = errorStart + 'error['.length;
    final close = line.findByte(0x5D, codeStart) ?? codeStart;
    push(codeStart, close, 'builtin-constant', 95);
  }

  final arrow = line.findText('--> ');
  if (arrow != null) {
    final start = arrow + 4;
    var end = line.trimmedEnd;
    if (end < start) end = start;
    var pathEnd = end;
    for (var i = 0; i < 2; i++) {
      final colon = line.rfindByte(0x3A, start, pathEnd);
      if (colon == null) break;
      final digits = line.sub(colon + 1, pathEnd);
      if (digits.isNotEmpty && digits.codeUnits.every(_isAsciiDigit)) {
        pathEnd = colon;
      } else {
        break;
      }
    }
    push(start, pathEnd, 'builtin-path', 95);
    push(pathEnd, end, 'builtin-number', 94);
  }
  return out;
}

// ── nginx / journalctl / syslog ──────────────────────────────────────────

bool _looksLikeLogLine(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length > 20 &&
      bytes[4] == 0x2F &&
      bytes[7] == 0x2F &&
      bytes[10] == 0x20 &&
      bytes[13] == 0x3A) {
    return true;
  }
  if (line.contains(' - - [') && line.contains('"')) return true;
  if (_looksLikeAppLog(line)) return true;
  if (line.startsWith('[GIN] ')) return true;
  final fields = line.split(RegExp(r'\s+')).where((f) => f.isNotEmpty).toList();
  if (fields.isEmpty) return false;
  const months = {
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  };
  if (!months.contains(fields.first)) return false;
  if (fields.length < 2) return false;
  if (fields[1].isEmpty || !fields[1].codeUnits.every(_isAsciiDigit)) {
    return false;
  }
  return fields.length >= 3 && fields[2].contains(':');
}

bool _looksLikeAppLog(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length < 19 ||
      bytes[4] != 0x2D ||
      bytes[7] != 0x2D ||
      bytes[10] != 0x20 ||
      bytes[13] != 0x3A) {
    return false;
  }
  const levels = {
    'DEBUG',
    'INFO',
    'WARN',
    'WARNING',
    'ERROR',
    'TRACE',
    'FATAL',
    'CRIT',
  };
  return levels.any(line.contains);
}

List<RoleField> _logFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  for (final (needle, rule) in const [
    ('[emerg]', 'builtin-error'),
    ('[alert]', 'builtin-error'),
    ('[crit]', 'builtin-error'),
    ('[error]', 'builtin-error'),
    ('[warn]', 'builtin-warn'),
    ('[notice]', 'builtin-info'),
    ('[info]', 'builtin-info'),
    ('[debug]', 'builtin-debug'),
  ]) {
    final pos = line.findText(needle);
    if (pos != null) {
      push(pos, pos + needle.length, rule, 96);
      break;
    }
  }

  final marker = line.findText('] "');
  if (marker != null) {
    final close = line.findText('"', marker + 3);
    if (close != null) {
      final after = close + 1;
      var codeStart = after;
      while (codeStart < line.length && _isSpaceByte(line.byteAt(codeStart))) {
        codeStart++;
      }
      final codeLen = _takeWhile(line, codeStart, _isAsciiDigit);
      if (codeLen - codeStart == 3) {
        final code = int.tryParse(line.sub(codeStart, codeStart + 3)) ?? 0;
        final rule = _statusRule(code);
        push(codeStart, codeStart + 3, rule, 96);
      }
    }
  }

  final trimmedStart = line.trimmedStart;
  if (trimmedStart + 19 <= line.length) {
    final bytes = line.bytes;
    if ((bytes[trimmedStart + 4] == 0x2F &&
            bytes[trimmedStart + 7] == 0x2F) ||
        (bytes[trimmedStart + 4] == 0x2D &&
            bytes[trimmedStart + 7] == 0x2D)) {
      push(trimmedStart, trimmedStart + 19, 'builtin-datetime', 95);
    }
  }

  for (final (level, rule) in const [
    ('DEBUG', 'builtin-debug'),
    ('TRACE', 'builtin-debug'),
    ('INFO', 'builtin-info'),
    ('NOTICE', 'builtin-info'),
    ('WARNING', 'builtin-warn'),
    ('WARN', 'builtin-warn'),
    ('ERROR', 'builtin-error'),
    ('FATAL', 'builtin-error'),
    ('CRIT', 'builtin-error'),
  ]) {
    final pos = _findLevelWord(line, level);
    if (pos != null) {
      push(pos, pos + level.length, rule, 96);
      break;
    }
  }

  for (final extension in const [
    '.go:',
    '.rs:',
    '.py:',
    '.js:',
    '.ts:',
    '.java:',
    '.c:',
    '.cpp:',
  ]) {
    final pos = line.findText(extension);
    if (pos == null) continue;
    final whitespace = line.lastWhitespaceEndBefore(pos);
    final start = whitespace ?? 0;
    final after = pos + extension.length;
    final digits = _takeWhile(line, after, _isAsciiDigit);
    push(start, digits, 'builtin-path', 95);
    break;
  }

  if (line.startsWith('[GIN] ')) {
    push(0, 5, 'builtin-constant', 95);
    var search = 0;
    while (true) {
      final bar = line.findText('| ', search);
      if (bar == null) break;
      final after = bar + 2;
      final digits = _takeWhile(line, after, _isAsciiDigit);
      if (digits - after == 3) {
        final code = int.tryParse(line.sub(after, after + 3)) ?? 0;
        push(after, after + 3, _statusRule(code), 96);
      }
      search = digits;
    }
    for (final method in const [
      'GET',
      'POST',
      'PUT',
      'DELETE',
      'PATCH',
      'HEAD',
      'OPTIONS',
    ]) {
      final pos = _findLevelWord(line, method);
      if (pos != null) {
        push(pos, pos + method.length, 'builtin-command', 95);
        break;
      }
    }
  }
  return out;
}

String _statusRule(int code) => switch (code) {
  >= 200 && <= 299 => 'builtin-success',
  >= 300 && <= 399 => 'builtin-info',
  >= 400 && <= 499 => 'builtin-warn',
  _ => 'builtin-error',
};

int? _findLevelWord(_Line line, String word) {
  var search = 0;
  while (true) {
    final pos = line.findText(word, search);
    if (pos == null) return null;
    final beforeOk = pos == 0 || !_isAsciiAlnum(line.byteAt(pos - 1));
    final end = pos + word.length;
    final afterOk = end >= line.length || !_isAsciiAlnum(line.byteAt(end));
    if (beforeOk && afterOk) return pos;
    search = pos + word.length;
  }
}

// ── network device configuration ─────────────────────────────────────────

bool _looksLikeNetworkConfig(String source) {
  final line = _Line(source);
  final start = line.trimmedStart;
  final end = line.trimmedEnd;
  final trimmed = line.sub(start, end);
  if (trimmed.isEmpty) return false;
  if (trimmed == '#') return true;
  if (trimmed.startsWith('interface ')) {
    final name = trimmed.substring('interface '.length).trim();
    return name.isNotEmpty &&
        (name.codeUnits.any(_isAsciiDigit) || name.contains('/'));
  }
  if (trimmed.startsWith('vlan ')) {
    final value = trimmed.substring('vlan '.length).trim();
    return value.isNotEmpty && value.codeUnits.every(_isAsciiDigit);
  }
  for (final prefix in const ['rule ', 'acl number ']) {
    if (trimmed.startsWith(prefix)) {
      final rest = trimmed.substring(prefix.length).trim();
      return rest.isNotEmpty && _isAsciiDigit(rest.codeUnitAt(0));
    }
  }
  for (final prefix in const [
    'port link-type ',
    'port trunk ',
    'port default vlan ',
    'port access ',
    'port hybrid ',
    'switchport ',
    'ip address ',
    'ip pool ',
    'ip route-static ',
    'dhcp select ',
    'dhcp server ',
    'gateway-list ',
    'dns-list ',
    'sysname ',
    'authentication-mode ',
    'authorization-attribute ',
    'accounting-scheme ',
    'excluded-ip-address ',
    'forbidden-ip ',
    'option ',
    'authorization-mode ',
    'accounting-mode ',
    'password-history ',
    'password-control ',
    'undo ',
    'domain ',
    'radius-server ',
    'local-user ',
    'ntp-service ',
    'info-center ',
    'snmp-agent ',
    'stp ',
    'lldp ',
  ]) {
    if (trimmed.startsWith(prefix)) return true;
  }
  if (const {'aaa', 'quit', 'return'}.contains(trimmed)) return true;
  if (trimmed.startsWith('network ') && trimmed.contains('mask ')) return true;
  return source.startsWith(' ') && trimmed.startsWith('description ');
}

List<RoleField> _networkConfigFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;
  final body = line.sub(trimmedStart, line.length);
  if (body == '#') {
    push(trimmedStart, trimmedStart + 1, 'builtin-net-secondary', 90);
    return out;
  }

  final keywordLength = _takeWhile(
    line,
    trimmedStart,
    (b) => _isAsciiAlpha(b) || b == 0x2D,
  );
  push(trimmedStart, keywordLength, 'builtin-net-keyword', 93);

  if (body.startsWith('interface ')) {
    var start = trimmedStart + 'interface '.length;
    var end = line.trimmedEnd;
    if (end < start) end = start;
    while (end > start && _isSpaceByte(line.byteAt(end - 1))) {
      end--;
    }
    push(start, end, 'builtin-net-port', 95);
  }

  var search = trimmedStart;
  while (true) {
    final vlan = line.findText('vlan ', search);
    if (vlan == null) break;
    var cursor = vlan + 'vlan '.length;
    while (true) {
      while (cursor < line.length && _isSpaceByte(line.byteAt(cursor))) {
        cursor++;
      }
      final digits = _takeWhile(line, cursor, _isAsciiDigit);
      if (digits == cursor) break;
      push(cursor, digits, 'builtin-net-vlan', 94);
      cursor = digits;
    }
    search = cursor > vlan + 'vlan '.length
        ? cursor
        : vlan + 'vlan '.length;
  }

  for (final (start, end) in line.words(trimmedStart)) {
    final token = line.sub(start, end);
    if (_isIpv4(token)) {
      final rule = token.startsWith('255.')
          ? 'builtin-net-secondary'
          : 'builtin-net-address';
      push(start, end, rule, 94);
    }
  }

  for (final needle in const ['link-type ', 'select ']) {
    final pos = line.findText(needle, trimmedStart);
    if (pos == null) continue;
    final start = pos + needle.length;
    final end = _takeWhile(line, start, _isAsciiAlpha);
    push(start, end, 'builtin-net-keyword', 93);
  }

  if (body.startsWith('local-user ')) {
    for (final (start, end) in line.words(trimmedStart)) {
      final token = line.sub(start, end);
      if (token.length > 20 || token.startsWith(r'$')) {
        push(start, end, 'builtin-debug', 91);
      }
    }
  }

  if (body.startsWith('description ')) {
    final start = trimmedStart + 'description '.length;
    var end = line.trimmedEnd;
    if (end < start) end = start;
    while (end > start && _isSpaceByte(line.byteAt(end - 1))) {
      end--;
    }
    push(start, end, 'builtin-net-secondary', 92);
  }
  return out;
}

bool _isIpv4(String token) {
  final parts = token.split('.');
  if (parts.length != 4) return false;
  for (final part in parts) {
    if (part.isEmpty ||
        part.length > 3 ||
        !part.codeUnits.every(_isAsciiDigit)) {
      return false;
    }
    final value = int.tryParse(part);
    if (value == null || value > 255) return false;
  }
  return true;
}

// ── git diff ─────────────────────────────────────────────────────────────

List<RoleField> _gitDiffFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;
  final body = line.sub(trimmedStart, line.length);

  if (body.startsWith('diff --git ')) {
    var search = trimmedStart + 'diff --git '.length;
    for (var i = 0; i < 2; i++) {
      var start = search;
      while (start < line.length && _isSpaceByte(line.byteAt(start))) {
        start++;
      }
      final end = _takeWhile(line, start, (b) => b != 0x20);
      push(start, end, 'builtin-path', 95);
      search = end;
    }
  } else if (body.startsWith('@@ ')) {
    final close = line.findText('@@', trimmedStart + 2);
    final end = close == null ? line.length : close + 2;
    push(trimmedStart, end, 'builtin-number', 93);
  } else if (body.startsWith('--- ') || body.startsWith('+++ ')) {
    final start = trimmedStart + 4;
    final end = _takeWhile(
      line,
      start,
      (b) => b != 0x20 && b != 0x09,
    );
    push(start, end, 'builtin-path', 95);
  } else if (body.startsWith('index ')) {
    final start = trimmedStart + 'index '.length;
    final end = _takeWhile(line, start, (b) => b != 0x20);
    push(start, end, 'builtin-uuid', 92);
  }
  return out;
}

// ── git log ──────────────────────────────────────────────────────────────

List<RoleField> _gitLogFields(_Line line) {
  final out = <RoleField>[];
  final trimmedStart = line.trimmedStart;
  final body = line.sub(trimmedStart, line.length);

  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  if (body.startsWith('commit ')) {
    final start = trimmedStart + 'commit '.length;
    final end = _takeWhile(line, start, _isAsciiHex);
    push(start, end, 'builtin-uuid', 95);
  } else if (body.startsWith('Author: ')) {
    final start = trimmedStart + 'Author: '.length;
    push(start, line.length, 'builtin-variable', 94);
  } else if (body.startsWith('Date:   ')) {
    final start = trimmedStart + 'Date:   '.length;
    push(start, line.length, 'builtin-datetime', 94);
  } else if (body.startsWith('Merge: ')) {
    final start = trimmedStart + 'Merge: '.length;
    push(start, line.length, 'builtin-uuid', 93);
  }
  return out;
}

// ── stat ─────────────────────────────────────────────────────────────────

List<RoleField> _fileStatFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;
  final body = line.sub(trimmedStart, line.length);

  if (body.startsWith('File: ')) {
    final start = trimmedStart + 'File: '.length;
    var end = line.trimmedEnd;
    if (end < start) end = start;
    while (end > start && _isSpaceByte(line.byteAt(end - 1))) {
      end--;
    }
    push(start, end, 'builtin-path', 95);
  }
  if (body.startsWith('Size: ')) {
    final start = trimmedStart + 'Size: '.length;
    final end = _takeWhile(line, start, _isAsciiDigit);
    push(start, end, 'builtin-number', 94);
  }
  final slash = line.findText('/-', trimmedStart);
  if (slash != null) {
    final start = slash + 1;
    final end = line.findByte(0x29, start) ?? line.length;
    final length = end - start;
    if (length >= 9) {
      final permStart = start + (length - 9);
      for (var offset = 0; offset < 9; offset++) {
        final at = permStart + offset;
        final rule = switch (line.byteAt(at)) {
          0x72 => 'builtin-perm-read',
          0x77 => 'builtin-perm-write',
          0x78 => 'builtin-perm-execute',
          0x73 || 0x53 || 0x74 || 0x54 => 'builtin-perm-special',
          _ => null,
        };
        if (rule != null) push(at, at + 1, rule, 95);
      }
    }
  }
  for (final prefix in const ['Modify: ', 'Change: ', 'Birth: ']) {
    if (!body.startsWith(prefix)) continue;
    final start = trimmedStart + prefix.length;
    var end = line.trimmedEnd;
    if (end < start) end = start;
    while (end > start && _isSpaceByte(line.byteAt(end - 1))) {
      end--;
    }
    push(start, end, 'builtin-datetime', 94);
  }
  return out;
}

// ── getfacl ──────────────────────────────────────────────────────────────

List<RoleField> _fileAclFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;
  final body = line.sub(trimmedStart, line.length);

  if (body.startsWith('# file: ')) {
    final start = trimmedStart + '# file: '.length;
    var end = line.trimmedEnd;
    if (end < start) end = start;
    while (end > start && _isSpaceByte(line.byteAt(end - 1))) {
      end--;
    }
    push(start, end, 'builtin-path', 95);
    return out;
  }
  if (body.startsWith('#')) return out;

  final colon = line.findText('::', trimmedStart);
  if (colon != null) {
    final start = colon + 2;
    final end = _takeWhile(line, start, (b) => b != 0x20);
    for (var at = start; at < end; at++) {
      final rule = switch (line.byteAt(at)) {
        0x72 => 'builtin-perm-read',
        0x77 => 'builtin-perm-write',
        0x78 => 'builtin-perm-execute',
        0x73 || 0x53 || 0x74 || 0x54 => 'builtin-perm-special',
        _ => null,
      };
      if (rule != null) push(at, at + 1, rule, 95);
    }
  }
  return out;
}

// ── test runners ─────────────────────────────────────────────────────────

bool _looksLikeTestOutput(String line) {
  if (line.startsWith('running ') && line.contains(' test')) return true;
  if (line.startsWith('test result: ')) return true;
  if (line.startsWith('test ') &&
      (line.endsWith('... ok') ||
          line.endsWith('... FAILED') ||
          line.endsWith('... ignored'))) {
    return true;
  }
  return line.contains(' passed') &&
      (line.contains(' failed') || line.contains(' passed in'));
}

List<RoleField> _testFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  for (final (needle, rule) in const [
    ('FAILED', 'builtin-error'),
    ('ignored', 'builtin-warn'),
    ('ok', 'builtin-success'),
  ]) {
    final pos = _rfindText(line, needle);
    if (pos == null) continue;
    final beforeOk = pos == 0 || line.byteAt(pos - 1) == 0x20;
    final end = pos + needle.length;
    final afterOk = end == line.length || !_isAsciiAlnum(line.byteAt(end));
    if (beforeOk && afterOk) {
      push(pos, end, rule, 96);
      break;
    }
  }

  var cursor = 0;
  while (cursor < line.length) {
    while (cursor < line.length && !_isAsciiDigit(line.byteAt(cursor))) {
      cursor++;
    }
    final start = cursor;
    final end = _takeWhile(line, start, _isAsciiDigit);
    if (start == end) break;
    push(start, end, 'builtin-number', 90);
    cursor = end;
  }
  return out;
}

// ── cargo progress ───────────────────────────────────────────────────────

bool _looksLikeCargoProgress(String source, String trimmed) {
  if (!source.startsWith('   ')) return false;
  const verbs = {
    'Compiling',
    'Finished',
    'Running',
    'Downloading',
    'Downloaded',
    'Updating',
    'Building',
    'Checking',
    'Documenting',
    'Fresh',
    'Blocking',
  };
  return verbs.any(trimmed.startsWith) && trimmed.contains(' ');
}

List<RoleField> _rustToolFields(_Line line) {
  final out = <RoleField>[];
  final trimmedStart = line.trimmedStart;
  final body = line.sub(trimmedStart, line.length);
  for (final (verb, rule) in const [
    ('Finished', 'builtin-success'),
    ('Downloaded', 'builtin-success'),
    ('Fresh', 'builtin-debug'),
    ('Compiling', 'builtin-info'),
    ('Checking', 'builtin-info'),
    ('Building', 'builtin-info'),
    ('Running', 'builtin-info'),
    ('Downloading', 'builtin-info'),
    ('Updating', 'builtin-info'),
    ('Documenting', 'builtin-info'),
    ('Blocking', 'builtin-info'),
  ]) {
    if (body.startsWith(verb)) {
      out.add(RoleField(trimmedStart, trimmedStart + verb.length, rule, 95));
      break;
    }
  }
  return out;
}

// ── C / C++ compiler ─────────────────────────────────────────────────────

bool _looksLikeCompilerLocation(String line) {
  final colon = line.indexOf(':');
  if (colon < 0) return false;
  final path = line.substring(0, colon);
  if (path.isEmpty || !path.contains('.') || path.contains(' ')) return false;
  final rest = line.substring(colon + 1);
  if (rest.startsWith(' In function ')) return true;
  var digits = 0;
  while (digits < rest.length && _isAsciiDigit(rest.codeUnitAt(digits))) {
    digits++;
  }
  return digits > 0 && rest.substring(digits).startsWith(':');
}

List<RoleField> _cCompilerFields(_Line line) {
  final out = <RoleField>[];
  void push(int start, int end, String rule, int priority) {
    if (start < end) out.add(RoleField(start, end, rule, priority));
  }

  final trimmedStart = line.trimmedStart;

  final colon = line.findText(':', trimmedStart);
  if (colon != null) {
    push(trimmedStart, colon, 'builtin-path', 95);
    final cursor = colon + 1;
    final digits = _takeWhile(line, cursor, _isAsciiDigit);
    if (digits > cursor) {
      var end = digits;
      if (end < line.length && line.byteAt(end) == 0x3A) {
        final more = _takeWhile(line, end + 1, _isAsciiDigit);
        if (more > end + 1) end = more;
      }
      push(colon + 1, end, 'builtin-number', 94);
    }
  }

  for (final (needle, rule) in const [
    ('error: ', 'builtin-error'),
    ('warning: ', 'builtin-warn'),
    ('note: ', 'builtin-info'),
  ]) {
    final pos = line.findText(needle, trimmedStart);
    if (pos != null) {
      push(pos, pos + needle.length - 2, rule, 96);
      break;
    }
  }
  return out;
}

// ── SQL ──────────────────────────────────────────────────────────────────

bool _looksLikeSqlStatement(String line) {
  const starters = [
    'SELECT ',
    'INSERT ',
    'UPDATE ',
    'DELETE ',
    'CREATE ',
    'ALTER ',
    'DROP ',
    'WITH ',
  ];
  final lower = line.toLowerCase();
  return starters.any((starter) => lower.startsWith(starter.toLowerCase()));
}

List<RoleField> _sqlFields(_Line line) {
  const keywords = {
    'SELECT',
    'FROM',
    'WHERE',
    'INSERT',
    'INTO',
    'VALUES',
    'UPDATE',
    'SET',
    'DELETE',
    'JOIN',
    'LEFT',
    'RIGHT',
    'INNER',
    'OUTER',
    'ON',
    'GROUP',
    'BY',
    'ORDER',
    'HAVING',
    'LIMIT',
    'OFFSET',
    'AS',
    'AND',
    'OR',
    'NOT',
    'NULL',
    'IS',
    'IN',
    'LIKE',
    'BETWEEN',
    'CREATE',
    'ALTER',
    'DROP',
    'TABLE',
    'INDEX',
    'PRIMARY',
    'KEY',
    'FOREIGN',
    'REFERENCES',
    'DEFAULT',
    'UNIQUE',
    'DISTINCT',
    'CASE',
    'WHEN',
    'THEN',
    'ELSE',
    'END',
    'COUNT',
    'SUM',
    'AVG',
    'MIN',
    'MAX',
  };
  final out = <RoleField>[];
  for (final (start, end) in line.words()) {
    final token = line.sub(start, end);
    var inner = 0;
    var innerEnd = token.length;
    while (inner < innerEnd && const {'(', ')', ',', ';', '*'}.contains(token[inner])) {
      inner++;
    }
    while (innerEnd > inner &&
        const {'(', ')', ',', ';', '*'}.contains(token[innerEnd - 1])) {
      innerEnd--;
    }
    if (inner >= innerEnd) continue;
    final cleaned = token.substring(inner, innerEnd);
    if (keywords.contains(cleaned.toUpperCase())) {
      out.add(
        RoleField(start + inner, start + inner + cleaned.length, 'builtin-keyword', 95),
      );
    }
  }
  return out;
}

// ── row shape helpers ────────────────────────────────────────────────────

bool _looksLikeFileListing(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length < 10) return false;
  const kinds = {0x2D, 0x64, 0x6C, 0x63, 0x62, 0x73, 0x70};
  if (!kinds.contains(bytes[0])) return false;
  var hasPermission = false;
  for (var i = 1; i < 10; i++) {
    final byte = bytes[i];
    if (byte == 0x72 || byte == 0x77 || byte == 0x78 || byte == 0x73) {
      hasPermission = true;
    } else if (!const {0x2D, 0x72, 0x77, 0x78, 0x73, 0x53, 0x74, 0x54}
        .contains(byte)) {
      return false;
    }
  }
  if (!hasPermission) return false;
  var rest = bytes.sublist(10);
  var offset = 0;
  if (rest.isNotEmpty) {
    if (rest[0] == 0x2E || rest[0] == 0x2B || rest[0] == 0x40) {
      offset = 1;
    }
  }
  final after = rest.sublist(offset);
  var firstVisible = 0;
  while (firstVisible < after.length && _isSpaceByte(after[firstVisible])) {
    firstVisible++;
  }
  if (firstVisible == 0) return false;
  var digits = firstVisible;
  while (digits < after.length && _isAsciiDigit(after[digits])) {
    digits++;
  }
  return digits > firstVisible;
}

bool _looksLikePsAuxRow(String line) {
  final fields = line.split(RegExp(r'\s+')).where((f) => f.isNotEmpty).toList();
  if (fields.length < 11) return false;
  for (var column = 0; column < 10; column++) {
    final field = fields[column];
    final ok = switch (column) {
      1 || 4 || 5 => isUint(field),
      2 || 3 => isDecimal(field),
      6 => isTty(field),
      7 => looksLikePsState(field),
      9 => looksLikeClock(field),
      _ => true,
    };
    if (!ok) return false;
  }
  return true;
}

bool _looksLikePsFullRow(String line) {
  final fields = line.split(RegExp(r'\s+')).where((f) => f.isNotEmpty).toList();
  if (fields.length < 8) return false;
  for (var column = 0; column < 7; column++) {
    final field = fields[column];
    final ok = switch (column) {
      1 || 2 || 3 => isUint(field),
      4 => looksLikeStartTime(field),
      5 => isTty(field),
      6 => looksLikeClock(field),
      _ => true,
    };
    if (!ok) return false;
  }
  return true;
}

bool _looksLikeIpHeading(String line) {
  final first = line.indexOf(':');
  if (first < 0) return false;
  final index = line.substring(0, first);
  if (index.isEmpty || !index.codeUnits.every(_isAsciiDigit)) return false;
  final rest = line.substring(first + 1).trimLeft();
  final second = rest.indexOf(':');
  if (second < 0) return false;
  final name = rest.substring(0, second);
  final after = rest.substring(second + 1).trimLeft();
  return name.isNotEmpty && after.startsWith('<');
}

// ── semantic.rs scanners ─────────────────────────────────────────────────

/// Structured spans in paint order (later entries may override earlier ones
/// inside the structured layer). Only categories present in [enabled] emit.
List<RoleField> structuredMatches(
  String source, {
  required Set<String> enabled,
}) {
  if (enabled.isEmpty) return const [];
  final line = _Line(source);
  final out = <RoleField>[];

  if (line.length <= maxLineRoleBytes && enabled.isNotEmpty) {
    final role = _detect(line);
    if (role != LineRole.unknown) {
      for (final field in _roleFields(role, line)) {
        if (enabled.contains(field.rule)) out.add(field);
      }
    }
  }

  if (enabled.any(_isPermissionCategory)) {
    _permissionSpans(line, enabled, out);
  }

  if (enabled.contains('builtin-prompt')) {
    final prompt = _fallbackPrompt(line);
    if (prompt != null) {
      for (final span in _promptSigns(line, 0, prompt.$1 + 1)) {
        if (enabled.contains('builtin-prompt')) out.add(span);
      }
    }
  }

  final fallback = _fallbackPrompt(line);
  if (fallback != null &&
      (enabled.contains('builtin-command') || enabled.contains('builtin-path'))) {
    _shellSpans(line, fallback.$1 + 1, line.length, enabled, out);
  }

  if (enabled.contains('builtin-link')) {
    final caseInsensitive = urlHighlightPattern.startsWith('(?i)');
    final sourcePattern = caseInsensitive
        ? urlHighlightPattern.substring(4)
        : urlHighlightPattern;
    final regex = RegExp(sourcePattern, caseSensitive: !caseInsensitive);
    for (final match in regex.allMatches(source)) {
      if (match.start < match.end) {
        out.add(
          RoleField(
            _utf16ToByte(line, match.start),
            _utf16ToByte(line, match.end),
            'builtin-link',
            25,
          ),
        );
      }
    }
  }

  if (enabled.contains('builtin-weekday')) {
    final regex = RegExp(
      '\\b(?:$weekdayPattern)\\b',
      caseSensitive: false,
    );
    for (final match in regex.allMatches(source)) {
      if (match.start < match.end) {
        out.add(
          RoleField(
            _utf16ToByte(line, match.start),
            _utf16ToByte(line, match.end),
            'builtin-weekday',
            60,
          ),
        );
      }
    }
  }

  return line.validated(out);
}

bool _isPermissionCategory(String id) => const {
  'builtin-permissions',
  'builtin-perm-read',
  'builtin-perm-write',
  'builtin-perm-execute',
  'builtin-perm-special',
  'builtin-operator',
  'builtin-debug',
  'builtin-info',
  'builtin-warn',
  'builtin-error',
}.contains(id);

void _permissionSpans(_Line line, Set<String> enabled, List<RoleField> out) {
  for (final (start, end) in line.words()) {
    final token = line.sub(start, end);
    if (!_validPermissions(token)) continue;
    if (enabled.contains('builtin-permissions')) {
      out.add(RoleField(start, end, 'builtin-permissions', 20));
    }
    final bytes = utf8.encode(token);
    for (var i = 0; i < bytes.length; i++) {
      final byte = bytes[i];
      final String? rule;
      if (byte == 0x2D || byte == 0x2E || byte == 0x2B) {
        rule = 'builtin-operator';
      } else if (i == 0) {
        rule = 'builtin-debug';
      } else if (byte == 0x72) {
        rule = 'builtin-perm-read';
      } else if (byte == 0x77) {
        rule = 'builtin-perm-write';
      } else if (byte == 0x78) {
        rule = 'builtin-perm-execute';
      } else if (byte == 0x73 ||
          byte == 0x53 ||
          byte == 0x74 ||
          byte == 0x54) {
        rule = 'builtin-perm-special';
      } else {
        rule = 'builtin-error';
      }
      if (enabled.contains(rule)) {
        out.add(RoleField(start + i, start + i + 1, rule, 20));
      }
    }
  }
}

bool _validPermissions(String word) {
  final bytes = utf8.encode(word);
  if (!(bytes.length == 10 ||
      (bytes.length == 11 &&
          (bytes[10] == 0x2E || bytes[10] == 0x2B)))) {
    return false;
  }
  const types = {
    0x62,
    0x63,
    0x43,
    0x64,
    0x44,
    0x6C,
    0x4D,
    0x6E,
    0x70,
    0x50,
    0x73,
    0x3F,
    0x2D,
  };
  if (!types.contains(bytes[0])) return false;
  for (var group = 0; group < 3; group++) {
    final start = 1 + group * 3;
    if (!(bytes[start] == 0x72 || bytes[start] == 0x2D)) return false;
    if (!(bytes[start + 1] == 0x77 || bytes[start + 1] == 0x2D)) return false;
    if (!const {0x72, 0x2D, 0x78, 0x73, 0x53, 0x74, 0x54}
        .contains(bytes[start + 2])) {
      return false;
    }
  }
  return true;
}

(int, int)? _fallbackPrompt(_Line line) {
  final start = line.trimmedStart;
  final trimmed = line.sub(start, line.length);
  var firstLength = 0;
  var firstHasAt = false;

  if (trimmed.startsWith('[')) {
    final close = line.findByte(0x5D, start);
    if (close == null) return null;
    final inside = line.sub(start + 1, close);
    final host = inside
        .split(RegExp(r'\s+'))
        .firstWhere((part) => part.isNotEmpty, orElse: () => '');
    if (host.isEmpty) return null;
    final at = host.indexOf('@');
    if (at <= 0 || at == host.length - 1) return null;
    firstHasAt = true;
    // '[' + inside + ']' + sign, all in UTF-8 bytes.
    firstLength = (close - start) + 2;
  } else {
    final words = line.words(start, line.length);
    if (words.isEmpty) return null;
    firstLength = words.first.$2 - words.first.$1;
    firstHasAt = line.sub(words.first.$1, words.first.$2).contains('@');
  }
  final end = start + firstLength;
  if (end <= start || end > line.length) return null;
  final sign = line.byteAt(end - 1);
  if (!const {0x24, 0x23, 0x3E, 0x25}.contains(sign)) return null;
  if (!(firstLength == 1 || firstHasAt)) return null;
  if (end >= line.length) return null;
  final rune = line.runeAtStart(end);
  if (rune == null || !_isWhitespace(rune.cp)) return null;
  return (end - 1, end);
}

List<RoleField> _promptSigns(_Line line, int regionStart, int regionEnd) {
  final out = <RoleField>[];
  _Rune? sign;
  for (final rune in line.runes) {
    if (rune.start < regionStart || rune.start >= regionEnd) continue;
    if (!_isWhitespace(rune.cp)) sign = rune;
  }
  if (sign == null) return out;
  if (!const {0x24, 0x23, 0x3E, 0x25, 0x276F}.contains(sign.cp)) return out;
  final bracketed =
      line.runeAtStart(regionStart)?.cp == 0x5B &&
      sign.start > regionStart &&
      line.byteAt(sign.start - 1) == 0x5D;
  if (bracketed) {
    final close = line.rfindByte(0x5D, regionStart, sign.start);
    if (close != null) {
      out.add(RoleField(close, close + 1, 'builtin-prompt', 20));
    }
    out.add(RoleField(regionStart, regionStart + 1, 'builtin-prompt', 20));
  } else {
    out.add(RoleField(sign.start, sign.end, 'builtin-prompt', 20));
  }
  return out;
}

void _shellSpans(
  _Line line,
  int regionStart,
  int regionEnd,
  Set<String> enabled,
  List<RoleField> out,
) {
  void add(int start, int end, String rule, int priority) {
    if (start < end && enabled.contains(rule)) {
      out.add(RoleField(start, end, rule, priority));
    }
  }

  void shellWord(int start, int end, bool command) {
    final word = line.sub(start, end);
    if (command) add(start, end, 'builtin-command', 22);
    if (!command &&
        (word.startsWith('/') ||
            word.startsWith('./') ||
            word.startsWith('../') ||
            word.startsWith('~/'))) {
      add(start, end, 'builtin-path', 28);
    }
  }

  var cursor = regionStart;
  var command = true;
  while (cursor < regionEnd) {
    final byte = line.byteAt(cursor);
    if (_isSpaceByte(byte)) {
      cursor++;
      continue;
    }
    if (byte == 0x3B || byte == 0x7C || byte == 0x26) {
      final start = cursor;
      cursor++;
      if (cursor < regionEnd && line.byteAt(cursor) == byte) cursor++;
      add(start, cursor, 'builtin-operator', 40);
      command = true;
      continue;
    }
    if (byte == 0x3C || byte == 0x3E) {
      final start = cursor;
      cursor++;
      while (cursor < regionEnd &&
          const {0x3C, 0x3E, 0x26}.contains(line.byteAt(cursor))) {
        cursor++;
      }
      add(start, cursor, 'builtin-operator', 40);
      while (cursor < regionEnd && _isSpaceByte(line.byteAt(cursor))) {
        cursor++;
      }
      final end = _shellWordEnd(line, cursor, regionEnd);
      shellWord(cursor, end, false);
      cursor = end;
      continue;
    }
    if (byte == 0x23) break;
    final start = cursor;
    cursor = _shellWordEnd(line, start, regionEnd);
    final word = line.sub(start, cursor);
    final equals = word.indexOf('=');
    final assignment =
        equals > 0 && _validAssignmentName(word.substring(0, equals));
    shellWord(start, cursor, command && !assignment);
    if (!assignment) command = false;
  }
}

bool _validAssignmentName(String name) {
  if (name.isEmpty) return false;
  final first = name.codeUnitAt(0);
  if (!(_isAsciiAlpha(first) || first == 0x5F)) return false;
  for (final unit in name.codeUnits.skip(1)) {
    if (!(_isAsciiAlnum(unit) || unit == 0x5F)) return false;
  }
  return true;
}

int _shellWordEnd(_Line line, int start, int end) {
  var cursor = start;
  int? quote;
  while (cursor < end) {
    final byte = line.byteAt(cursor);
    if (byte == 0x5C && quote != 0x27) {
      cursor = _escapedEnd(line, cursor, end);
      continue;
    }
    if (quote != null && byte == quote) {
      quote = null;
    } else if (quote == null) {
      if (_isSpaceByte(byte) ||
          const {0x3B, 0x7C, 0x26, 0x3C, 0x3E}.contains(byte)) {
        break;
      }
      if (byte == 0x27 || byte == 0x22) quote = byte;
    }
    cursor += _runeWidthAt(line, cursor);
  }
  return cursor;
}

int _escapedEnd(_Line line, int start, int end) {
  final next = start + 1;
  if (next >= end) return end;
  final byte = line.byteAt(next);
  final digits = switch (byte) {
    0x78 => 2,
    0x75 => 4,
    0x55 => 8,
    _ => 0,
  };
  if (digits > 0 &&
      next + 1 + digits <= end &&
      line.bytes
          .sublist(next + 1, next + 1 + digits)
          .every(_isAsciiHex)) {
    return next + 1 + digits;
  }
  return next + _runeWidthAt(line, next);
}

int _runeWidthAt(_Line line, int offset) {
  final rune = line.runeAtStart(offset);
  if (rune == null) return 1;
  return rune.end - rune.start;
}

// ── small byte helpers ───────────────────────────────────────────────────

int _takeWhile(_Line line, int start, bool Function(int) test) {
  var cursor = start;
  while (cursor < line.length && test(line.byteAt(cursor))) {
    cursor++;
  }
  return cursor;
}

int? _rfindText(_Line line, String needle) {
  final pattern = utf8.encode(needle);
  if (pattern.isEmpty) return line.length;
  for (var i = line.length - pattern.length; i >= 0; i--) {
    var hit = true;
    for (var j = 0; j < pattern.length; j++) {
      if (line.byteAt(i + j) != pattern[j]) {
        hit = false;
        break;
      }
    }
    if (hit) return i;
  }
  return null;
}

int _utf16ToByte(_Line line, int utf16) {
  var bytes = 0;
  var units = 0;
  for (final rune in line.runes) {
    if (units == utf16) return bytes;
    units += rune.cp <= 0xFFFF ? 1 : 2;
    bytes = rune.end;
  }
  return bytes;
}
