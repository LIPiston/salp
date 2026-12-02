// Built-in terminal colour categories ported from NyaTerm.
//
// Source (pinned): https://github.com/nyakang/nyaterm/blob/8b96df3893f9d704b613866081d06dd0b96c6c3f/crates/nyaterm-core/src/keyword_highlight_presets.rs
// Copyright the NyaTerm authors.
// Licensed under the Apache License, Version 2.0
// (https://www.apache.org/licenses/LICENSE-2.0).
//
// Salp ports the stable category ids, matcher metadata, patterns and colours.
// NyaTerm's `BuiltinKeywordMatcher::Structured` categories are colour sources
// for its structured line-role parser. Salp ports that parser in
// `semantic_roles.dart`, so structured categories are active role toggles with
// no invented regex. Literal-word categories are matched with word boundaries;
// the upstream `(?i)` prefix is expressed with Dart's scoped `(?i:...)` group
// because Dart rejects a bare `(?i)`.

import 'highlight.dart';

enum BuiltinHighlightMatcher { literalWords, regex, structured }

/// One stable NyaTerm built-in terminal colour category.
class BuiltinHighlightCategory {
  const BuiltinHighlightCategory({
    required this.id,
    required this.label,
    required this.labelZh,
    required this.matcher,
    required this.specialized,
    required this.patterns,
    required this.darkColor,
    required this.lightColor,
    required this.ansiIndex,
  });

  final String id;
  final String label;
  final String labelZh;
  final BuiltinHighlightMatcher matcher;

  /// Upstream command-output-only colour class (14 of the 36 categories).
  final bool specialized;

  /// Empty for structured categories, exactly as in the pinned source.
  final List<String> patterns;
  final int darkColor;
  final int lightColor;
  final int ansiIndex;

  /// The stable NyaTerm catalog is dark-first in Salp's dark-only UI.
  int get color => darkColor;

  /// Builds one paint rule for this category. Structured categories become
  /// role markers: the isolate resolves them to logical-line spans. Generic
  /// categories carry their compiled source pattern.
  HighlightRule? toRule() {
    if (matcher == BuiltinHighlightMatcher.structured) {
      return HighlightRule(
        id,
        color,
        builtin: true,
        id: id,
        role: id,
      );
    }
    final source = combinedPattern;
    if (source == null) return null;
    return HighlightRule(
      source,
      color,
      regex: true,
      builtin: true,
      id: id,
    );
  }

  String? get combinedPattern {
    if (matcher == BuiltinHighlightMatcher.structured || patterns.isEmpty) {
      return null;
    }
    if (matcher == BuiltinHighlightMatcher.literalWords) {
      final words = patterns.map(RegExp.escape).join('|');
      return '(?i:\\b(?:$words)\\b)';
    }
    return patterns.map(_scopedPattern).join('|');
  }

  static String _scopedPattern(String pattern) {
    if (pattern.startsWith('(?i)')) {
      return '(?i:${pattern.substring(4)})';
    }
    return '(?:$pattern)';
  }
}

const builtinHighlightCatalog = <BuiltinHighlightCategory>[
  BuiltinHighlightCategory(
    id: 'builtin-command',
    label: 'Command',
    labelZh: '命令',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: false,
    patterns: [],
    darkColor: 0xff66d9ef,
    lightColor: 0xff007197,
    ansiIndex: 2,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-path',
    label: 'Path',
    labelZh: '路径',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: false,
    patterns: [],
    darkColor: 0xffe6db74,
    lightColor: 0xff8a6700,
    ansiIndex: 4,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-permissions',
    label: 'Permissions',
    labelZh: '权限',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: false,
    patterns: [],
    darkColor: 0xffb267e6,
    lightColor: 0xff8250df,
    ansiIndex: 14,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-url',
    label: 'URL',
    labelZh: 'URL',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'(?i)\b(?:https?|ftp|wss?)://[-\w+&@#/%?=~_|!:,.;]*[-\w+&@#/%=~_|]',
    ],
    darkColor: 0xff8be9fd,
    lightColor: 0xff2aa198,
    ansiIndex: 14,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-version',
    label: 'Version',
    labelZh: '版本',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'(?i)\bv\d+(?:\.\d+){1,2}(?:-[a-z0-9.-]+)?\b',
      r'(?i)\b\d+(?:\.\d+){2,}(?:-[a-z0-9.-]+)?\b',
      r'(?i)\b(?:latest|release|stable|beta|alpha|revision)\b',
    ],
    darkColor: 0xffff9e64,
    lightColor: 0xffb04a00,
    ansiIndex: 6,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-address',
    label: 'Address',
    labelZh: '地址',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'\b(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\.(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\.(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\.(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\b',
      r'\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b',
    ],
    darkColor: 0xffa6e22e,
    lightColor: 0xff1a7f37,
    ansiIndex: 10,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-size',
    label: 'Size',
    labelZh: '大小',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'(?i)\b\d+(?:\.\d+)?\s*(?:[kmgtep]i?b|b|bytes?|[kmgtep]bps)\b',
    ],
    darkColor: 0xff2ac3de,
    lightColor: 0xff007197,
    ansiIndex: 6,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-string',
    label: 'String',
    labelZh: '字符串',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'"(?:[^"\\]|\\.)*"',
      r"'(?:[^'\\]|\\.)*'",
    ],
    darkColor: 0xffe6db74,
    lightColor: 0xff1a8c8c,
    ansiIndex: 3,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-option',
    label: 'Option',
    labelZh: '选项',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [r'(?i)--?[a-zA-Z][\w-]*'],
    darkColor: 0xfffd971f,
    lightColor: 0xffb04a00,
    ansiIndex: 6,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-uuid',
    label: 'UUID',
    labelZh: 'UUID',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'(?i)\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b',
    ],
    darkColor: 0xffffb86c,
    lightColor: 0xffbc4c00,
    ansiIndex: 13,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-datetime',
    label: 'DateTime',
    labelZh: '日期时间',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'\b\d{4}[-/](?:0[1-9]|1[0-2])[-/](?:0[1-9]|[12]\d|3[01])(?:T(?:[01]\d|2[0-3])[-:][0-5]\d[-:][0-5]\d(?:\.\d{1,9})?(?:Z|[+-](?:[01]\d|2[0-3]):?[0-5]\d)?)?\b',
      r'\b(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d)?(?:\.\d{1,9})?\b',
      r'(?i)\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sept?|Oct|Nov|Dec|Mon|Tues?|Wed|Thu|Thur|Fri|Sat|Sun)\b',
      r'\b(?:0?[1-9]|1[0-2])[-/](?:0?[1-9]|[12]\d|3[01])[-/](?:\d{4}|\d{2})\b',
      r'\b\d{4}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])T(?:[01]\d|2[0-3])[0-5]\d[0-5]\dZ?\b',
    ],
    darkColor: 0xffa6e22e,
    lightColor: 0xffa58900,
    ansiIndex: 2,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-error',
    label: 'Error',
    labelZh: '错误',
    matcher: BuiltinHighlightMatcher.literalWords,
    specialized: false,
    patterns: [
      'access denied',
      'address already in use',
      'authentication failed',
      'broken pipe',
      'cannot allocate memory',
      'command not found',
      'connection refused',
      'connection reset by peer',
      'connection timed out',
      'error',
      'fail',
      'failed',
      'failure',
      'fatal',
      'exception',
      'host key verification failed',
      'module not found',
      'network is unreachable',
      'no route to host',
      'no space left on device',
      'operation timed out',
      'out of memory',
      'panic',
      'permission denied',
      'port already in use',
      'segmentation fault',
      'critical',
      'traceback',
      'unable to connect',
      'bad',
      'denied',
      'disabled',
      'incorrect',
      'invalid',
      'refused',
      'unknown',
      'unsupported',
      'wrong',
    ],
    darkColor: 0xfff44747,
    lightColor: 0xffcf222e,
    ansiIndex: 9,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-warn',
    label: 'Warning',
    labelZh: '警告',
    matcher: BuiltinHighlightMatcher.literalWords,
    specialized: false,
    patterns: ['warn', 'warning', 'deprecated', 'caution'],
    darkColor: 0xffcd9731,
    lightColor: 0xff9a6700,
    ansiIndex: 11,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-success',
    label: 'Success',
    labelZh: '成功',
    matcher: BuiltinHighlightMatcher.literalWords,
    specialized: false,
    patterns: [
      'accepted',
      'active',
      'already up to date',
      'authenticated',
      'authorized',
      'available',
      'backup completed',
      'completed successfully',
      'deployed',
      'enabled',
      'installed',
      'listening',
      'login successful',
      'online',
      'operation completed',
      'reachable',
      'restored',
      'synchronized',
      'synced',
      'updated',
      'upgraded',
      'validated',
      'verified',
      'success',
      'successful',
      'successfully',
      'ok',
      'done',
      'pass',
      'passed',
      'complete',
      'completed',
      'ready',
      'healthy',
      'running',
      'started',
      'connected',
      'uploaded',
      'downloaded',
      'saved',
      'finished',
    ],
    darkColor: 0xff32cd32,
    lightColor: 0xff116329,
    ansiIndex: 10,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-info',
    label: 'Info',
    labelZh: '信息',
    matcher: BuiltinHighlightMatcher.literalWords,
    specialized: false,
    patterns: ['info', 'information', 'notice'],
    darkColor: 0xff6796e6,
    lightColor: 0xff0969da,
    ansiIndex: 12,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-debug',
    label: 'Debug',
    labelZh: '调试',
    matcher: BuiltinHighlightMatcher.literalWords,
    specialized: false,
    patterns: ['debug', 'trace', 'verbose'],
    darkColor: 0xffb267e6,
    lightColor: 0xff8250df,
    ansiIndex: 8,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-duration',
    label: 'Duration',
    labelZh: '时长',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'(?i)[-+]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][-+]?\d+)?[\t\p{Zs}]*(?:ns|us|µs|ms|sec|mins?|minutes|hrs?|hours|days|weeks|months|years)\b',
    ],
    darkColor: 0xffe6db74,
    lightColor: 0xff859900,
    ansiIndex: 3,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-constant',
    label: 'Constant',
    labelZh: '常量',
    matcher: BuiltinHighlightMatcher.literalWords,
    specialized: false,
    patterns: [
      'true',
      'false',
      'null',
      'nil',
      'none',
      'undefined',
      'NaN',
      'Infinity',
      'nullptr',
      'EOF',
      'stop',
      'stopped',
      'exit',
      'exited',
      'exiting',
      'quit',
      'quited',
      'quiting',
      'abort',
      'aborted',
      'aborting',
      'cancel',
      'canceled',
      'canceling',
      'interrupt',
      'interrupted',
      'interrupting',
      'pause',
      'pauseed',
      'pauseing',
      'resume',
      'resumeed',
      'resumeing',
    ],
    darkColor: 0xffffb86c,
    lightColor: 0xffcb4b16,
    ansiIndex: 13,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-number',
    label: 'Number',
    labelZh: '数字',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [
      r'(?i)[-+]?0x[0-9a-f]+',
      r'[-+]?(?:(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][-+]?\d+)?[\t\p{Zs}]*%|(?:\d+\.\d*|\.\d+)(?:[eE][-+]?\d+)?|\d+[eE][-+]?\d+|\d{2,})',
    ],
    darkColor: 0xffae81ff,
    lightColor: 0xff6f42c1,
    ansiIndex: 5,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-prompt',
    label: 'Prompt',
    labelZh: '提示符',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: false,
    patterns: [],
    darkColor: 0xfff92672,
    lightColor: 0xffe00862,
    ansiIndex: 2,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-operator',
    label: 'Operator',
    labelZh: '运算符',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [r'[-:;=+&*()$\[\]<>?|{}]+'],
    darkColor: 0xffa6e22e,
    lightColor: 0xff008573,
    ansiIndex: 11,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-net-keyword',
    label: 'Network keyword',
    labelZh: '网络关键字',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff79c0ff,
    lightColor: 0xff0969da,
    ansiIndex: 2,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-net-port',
    label: 'Network port',
    labelZh: '网络端口',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xffa5d6ff,
    lightColor: 0xff0550ae,
    ansiIndex: 4,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-net-address',
    label: 'Network address',
    labelZh: '网络地址',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff56d4dd,
    lightColor: 0xff0a7d8c,
    ansiIndex: 10,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-net-vlan',
    label: 'Network VLAN',
    labelZh: '网络 VLAN',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff7ee787,
    lightColor: 0xff1a7f37,
    ansiIndex: 10,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-net-secondary',
    label: 'Network secondary',
    labelZh: '网络辅助地址',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff8b949e,
    lightColor: 0xff57606a,
    ansiIndex: 8,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-keyword',
    label: 'Keyword',
    labelZh: '关键字',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xffd2a8ff,
    lightColor: 0xff8250df,
    ansiIndex: 13,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-variable',
    label: 'Variable',
    labelZh: '变量',
    matcher: BuiltinHighlightMatcher.regex,
    specialized: false,
    patterns: [r'\$\{[^}]*\}', r'\$[A-Za-z_][A-Za-z0-9_]*', r'\$[0-9]+'],
    darkColor: 0xff56d4dd,
    lightColor: 0xff0a7d8c,
    ansiIndex: 12,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-comment',
    label: 'Comment',
    labelZh: '注释',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff8b949e,
    lightColor: 0xff57606a,
    ansiIndex: 8,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-link',
    label: 'Link',
    labelZh: '链接',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff79c0ff,
    lightColor: 0xff0969da,
    ansiIndex: 14,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-weekday',
    label: 'Weekday',
    labelZh: '星期',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xffe3b341,
    lightColor: 0xffa58900,
    ansiIndex: 6,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-month',
    label: 'Month',
    labelZh: '月份',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xffe3b341,
    lightColor: 0xffa58900,
    ansiIndex: 3,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-perm-read',
    label: 'Permission read',
    labelZh: '读权限',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff79c0ff,
    lightColor: 0xff0969da,
    ansiIndex: 6,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-perm-write',
    label: 'Permission write',
    labelZh: '写权限',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xffffa657,
    lightColor: 0xffb04a00,
    ansiIndex: 3,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-perm-execute',
    label: 'Permission execute',
    labelZh: '执行权限',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xff7ee787,
    lightColor: 0xff1a7f37,
    ansiIndex: 2,
  ),
  BuiltinHighlightCategory(
    id: 'builtin-perm-special',
    label: 'Permission special',
    labelZh: '特殊权限',
    matcher: BuiltinHighlightMatcher.structured,
    specialized: true,
    patterns: [],
    darkColor: 0xffff7b72,
    lightColor: 0xffcf222e,
    ansiIndex: 5,
  ),
];

/// One rule per enabled category. A missing toggle means the upstream default:
/// enabled. Structured categories become role markers with no pattern.
List<HighlightRule> builtinHighlightRules(Map<String, bool> settings) {
  final rules = <HighlightRule>[];
  for (final category in builtinHighlightCatalog) {
    if (settings[category.id] == false) continue;
    final rule = category.toRule();
    if (rule != null) rules.add(rule);
  }
  return rules;
}
