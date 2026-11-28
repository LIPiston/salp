import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'bounded_read.dart';

import 'host.dart';

class ImportPreview {
  final hosts = <Host>[];
  final warnings = <String>[];
}

class _Block {
  _Block(this.patterns);
  final List<String> patterns;
  final values = <String, String>{};
}

List<String> _words(String line) {
  final result = <String>[];
  var current = StringBuffer();
  String? quote;
  var escape = false;
  for (final rune in line.runes) {
    final c = String.fromCharCode(rune);
    if (escape) {
      current.write(c);
      escape = false;
      continue;
    }
    if (c == r'\') {
      escape = true;
      continue;
    }
    if (quote != null) {
      if (c == quote) {
        quote = null;
      } else {
        current.write(c);
      }
      continue;
    }
    if (c == '"' || c == "'") {
      quote = c;
      continue;
    }
    if (c == '#') break;
    if (c.trim().isEmpty || c == '=') {
      if (current.isNotEmpty) {
        result.add(current.toString());
        current = StringBuffer();
      }
    } else {
      current.write(c);
    }
  }
  if (quote != null || escape) throw const FormatException('配置引号或转义未结束');
  if (current.isNotEmpty) result.add(current.toString());
  return result;
}

bool _glob(String pattern, String host) => RegExp(
  '^${pattern.split('').map((c) => c == '*'
      ? '.*'
      : c == '?'
      ? '.'
      : RegExp.escape(c)).join()}\$',
  caseSensitive: false,
).hasMatch(host);
bool _matches(List<String> patterns, String host) {
  if (patterns
      .where((p) => p.startsWith('!'))
      .any((p) => _glob(p.substring(1), host))) {
    return false;
  }
  return patterns.where((p) => !p.startsWith('!')).any((p) => _glob(p, host));
}

/// Resolve Include only under an explicitly selected local directory. Relative
/// includes and ~/ are rooted there (select ~/.ssh for normal user configs).
Future<ImportPreview> parseOpenSshFile(
  File source,
  Directory selectedRoot,
  void Function() authorize,
) async {
  authorize();
  final root = await selectedRoot.resolveSymbolicLinks();
  authorize();
  var total = 0, files = 0;
  var conditional = false;
  final warnings = <String>[];
  Future<String> expand(File file, Set<String> stack) async {
    authorize();
    final real = await file.resolveSymbolicLinks();
    authorize();
    if (!p.isWithin(root, real)) throw const FormatException('Include超出所选目录');
    if (stack.contains(real) || stack.length >= 16 || ++files > 128) {
      throw const FormatException('Include循环、深度或文件数量超过限制');
    }
    final bytes = await readBounded(
      File(real).openRead(),
      maxBytes: 4 * 1024 * 1024 - total,
      authorize: authorize,
    );
    total += bytes.length;
    final result = StringBuffer();
    for (final line in const LineSplitter().convert(utf8.decode(bytes))) {
      authorize();
      final words = _words(line);
      if (words.isNotEmpty &&
          {'host', 'match'}.contains(words.first.toLowerCase())) {
        conditional = true;
      }
      if (words.isEmpty || words.first.toLowerCase() != 'include') {
        result.writeln(line);
        continue;
      }
      if (conditional) {
        throw const FormatException(
          '暂不展开Host/Match条件块内的Include，请整理为文件顶部Include后重试',
        );
      }
      if (words.length < 2) throw const FormatException('Include缺少路径');
      for (var pattern in words.skip(1)) {
        if (pattern.contains('%') ||
            pattern.contains(r'$') ||
            pattern.contains('[') ||
            pattern.contains(']')) {
          throw const FormatException('Include暂不支持变量或字符集合匹配');
        }
        if (pattern.startsWith('~/')) pattern = pattern.substring(2);
        if (pattern.startsWith('~')) {
          throw const FormatException('Include用户目录不在所选范围');
        }
        final absolute = p.normalize(
          p.isAbsolute(pattern) ? pattern : p.join(root, pattern),
        );
        if (!p.isWithin(root, absolute)) {
          throw const FormatException('Include超出所选目录');
        }
        var candidates = <String>[root];
        for (final segment in p.split(p.relative(absolute, from: root))) {
          final next = <String>[];
          for (final directory in candidates) {
            authorize();
            if (segment.contains('*') || segment.contains('?')) {
              var seen = 0;
              if (!await Directory(directory).exists()) continue;
              await for (final entry in Directory(
                directory,
              ).list(followLinks: false)) {
                authorize();
                if (++seen > 10000) {
                  throw const FormatException('Include目录条目过多');
                }
                if (_glob(segment, p.basename(entry.path))) {
                  next.add(entry.path);
                }
              }
            } else {
              final path = p.join(directory, segment);
              if (await FileSystemEntity.type(path, followLinks: false) !=
                  FileSystemEntityType.notFound) {
                next.add(path);
              }
            }
          }
          candidates = [];
          for (final candidate in next) {
            final resolved = await File(candidate).resolveSymbolicLinks();
            authorize();
            if (!p.isWithin(root, resolved)) {
              throw const FormatException('Include符号链接超出所选目录');
            }
            candidates.add(resolved);
          }
          if (candidates.length > 128) {
            throw const FormatException('Include匹配文件过多');
          }
        }
        candidates.sort();
        if (candidates.isEmpty) warnings.add('Include $pattern 未匹配文件');
        for (final candidate in candidates) {
          if (await FileSystemEntity.type(candidate) !=
              FileSystemEntityType.file) {
            throw const FormatException('Include目标不是普通文件');
          }
          result.writeln(await expand(File(candidate), {...stack, real}));
        }
      }
    }
    return result.toString();
  }

  final expanded = await expand(source, {});
  authorize();
  final preview = parseOpenSsh(expanded);
  preview.warnings.insertAll(0, warnings);
  preview.warnings.add('Include已在所选目录内展开；相对路径及~/以该目录为根。行号为展开后的行号。未执行任何配置命令。');
  return preview;
}

ImportPreview parseOpenSsh(String source) {
  final preview = ImportPreview();
  final blocks = <_Block>[
    _Block(['*']),
  ];
  final aliases = <String>{};
  var current = blocks.first;
  var ignore = false;
  var lineNo = 0;
  const supported = {'hostname', 'user', 'port', 'proxyjump'};
  for (final line in const LineSplitter().convert(source)) {
    lineNo++;
    List<String> words;
    try {
      words = _words(line);
    } on FormatException {
      preview.warnings.add('第 $lineNo 行语法无效，未导入');
      continue;
    }
    if (words.isEmpty) continue;
    final keyword = words.first;
    final key = keyword.toLowerCase();
    if (key == 'host') {
      current = _Block(words.skip(1).toList());
      blocks.add(current);
      ignore = false;
      aliases.addAll(
        current.patterns.where((p) => !RegExp(r'[*?!]').hasMatch(p)),
      );
    } else if (key == 'match') {
      ignore = true;
      preview.warnings.add('第 $lineNo 行 Match 条件未导入；其后的条件配置跳过');
    } else if (!ignore) {
      if (supported.contains(key) && words.length == 2) {
        current.values.putIfAbsent(key, () => words[1]);
      } else {
        if (key == 'proxycommand' || key == 'include') {
          current.values.putIfAbsent(key, () => words.skip(1).join(' '));
        }
        preview.warnings.add(
          '第 $lineNo 行 $keyword 未导入${key == 'identityfile' ? '：请通过主机编辑器手动选择私钥' : ''}',
        );
      }
    }
  }
  final candidates = <String, Host>{};
  final jumps = <String, List<String>>{};
  for (final alias in aliases) {
    final options = <String, String>{};
    for (final block in blocks.where((b) => _matches(b.patterns, alias))) {
      for (final entry in block.values.entries) {
        options.putIfAbsent(entry.key, () => entry.value);
      }
    }
    if (options.containsKey('include') ||
        (options.containsKey('proxycommand') &&
            options['proxycommand']!.toLowerCase() != 'none')) {
      preview.warnings.add('$alias：包含未解析的路由或 Include，整项跳过；请手动配置');
      continue;
    }
    final host = Host(
      id: Host.newId(),
      name: alias,
      address: options['hostname'] ?? alias,
      username: options['user'] ?? 'root',
      port: int.tryParse(options['port'] ?? '22') ?? 0,
    );
    try {
      host.validate();
    } on FormatException {
      preview.warnings.add('$alias：主机或端口无效，未导入');
      continue;
    }
    if (!options.containsKey('user')) {
      preview.warnings.add('$alias：未指定 User，暂使用 root，请在预览后确认');
    }
    if (host.address.contains('%') || host.username.contains('%')) {
      preview.warnings.add('$alias：配置变量展开未实现，未导入');
      continue;
    }
    candidates[alias] = host;
    final jump = options['proxyjump'];
    jumps[alias] = jump == null || jump.toLowerCase() == 'none'
        ? []
        : jump.split(',');
  }
  List<String> route(String alias, Set<String> seen) {
    if (!seen.add(alias)) throw FormatException('$alias：跳板形成循环');
    final result = <String>[];
    for (final jump in jumps[alias] ?? <String>[]) {
      if (!candidates.containsKey(jump)) {
        throw FormatException('$alias：跳板 $jump 未定义，请手动配置后再导入');
      }
      result.addAll(route(jump, {...seen}));
      result.add(candidates[jump]!.id);
    }
    if (result.length > 8 || result.toSet().length != result.length) {
      throw FormatException('$alias：跳板路径重复或过长');
    }
    return result;
  }

  final rejected = <String>{};
  for (final entry in candidates.entries) {
    try {
      final h = entry.value;
      preview.hosts.add(
        Host(
          id: h.id,
          name: h.name,
          address: h.address,
          port: h.port,
          username: h.username,
          jumpIds: route(entry.key, {}),
        ),
      );
    } on FormatException catch (e) {
      rejected.add(entry.value.id);
      preview.warnings.add(e.message);
    }
  }
  var previous = -1;
  while (previous != rejected.length) {
    previous = rejected.length;
    for (final h in preview.hosts) {
      if (h.jumpIds.any(rejected.contains)) rejected.add(h.id);
    }
  }
  preview.hosts.removeWhere((h) => rejected.contains(h.id));
  return preview;
}

/// Import host metadata from readable JSON. Credentials are never recovered,
/// executed or read from referenced files by this parser.
ImportPreview parseHostJson(String source, String format) {
  if (format != 'WindTerm' && format != 'NyaTerm') {
    throw const FormatException('未支持的导入格式');
  }
  final preview = ImportPreview();
  final data = jsonDecode(source);
  final wind = format == 'WindTerm';
  if (!wind &&
      data is Map &&
      data.containsKey('version') &&
      data['version'] != 1) {
    throw const FormatException(
      '仅支持 NyaTerm JSON version 1；加密 .nya 备份请在来源应用解锁并转换',
    );
  }
  final records = data is List
      ? data
      : data is Map
      ? data['sessions'] ?? data['hosts']
      : null;
  if (records is! List) {
    throw const FormatException('未识别的配置结构；需要 sessions/hosts 数组');
  }
  if (!wind &&
      data is Map &&
      [
        'passwords',
        'ssh_keys',
      ].any((key) => data[key] is List && (data[key] as List).isNotEmpty)) {
    preview.warnings.add('来源中的凭据库和引用未导入；密码、私钥和口令请手动配置。不会读取引用的本地文件。');
  }
  if (data is Map) {
    if (!wind && data['groups'] != null) {
      final groups = data['groups'];
      if (groups is! List || groups.isNotEmpty) {
        preview.warnings.add('根级 groups 独立分组未导入（包括空分组）；仅保留会话中声明的分组路径。');
      }
    }
    final knownRoot = {
      'sessions',
      'hosts',
      if (!wind) ...['version', 'passwords', 'ssh_keys', 'groups'],
    };
    final omitted = data.keys.where((key) => !knownRoot.contains(key)).toList();
    if (omitted.isNotEmpty) {
      preview.warnings.add('根级未导入字段 ${omitted.join(', ')}；不读取字段内容或引用文件。');
    }
  }
  for (final (index, item) in records.indexed) {
    final context = '第 ${index + 1} 项';
    if (item is! Map) {
      preview.warnings.add('$context 格式无效');
      continue;
    }
    final j = Map<String, dynamic>.from(item);
    String? string(String key) => j[key] is String ? j[key] as String : null;
    final marker = wind
        ? 'session.protocol'
        : j.containsKey('type')
        ? 'type'
        : 'protocol';
    final protocolName = string(marker)?.trim().toLowerCase();
    if (!wind &&
        j.containsKey('type') &&
        j.containsKey('protocol') &&
        string('protocol')?.trim().toLowerCase() != protocolName) {
      preview.warnings.add('$context 协议标记冲突，整项跳过');
      continue;
    }
    final protocol = switch (protocolName) {
      'ssh' => Protocol.ssh,
      'telnet' => Protocol.telnet,
      _ => null,
    };
    if (protocol == null) {
      final label =
          {
            'serial',
            'local_terminal',
            'shell',
            'vnc',
            'rdp',
            'mosh',
          }.contains(protocolName)
          ? ' $protocolName'
          : '';
      preview.warnings.add('$context 协议$label 未支持或无效，整项跳过；请手动配置');
      continue;
    }
    // Inspect nested maps/lists as well as dotted keys. NyaTerm's `network`
    // holds proxy refs and host-key identity; dropping it changes semantics.
    if (_hasUnsupportedJsonRoute(j)) {
      preview.warnings.add('$context：存在未支持的路由或网络配置，整项跳过；请手动配置');
      continue;
    }
    var address = wind ? string('session.target') : string('host');
    String? username = wind ? string('session.user') : string('username');
    if (wind && address != null) {
      final separator = address.lastIndexOf('@');
      if (separator > 0 && separator < address.length - 1) {
        username ??= address.substring(0, separator);
        address = address.substring(separator + 1);
      }
      final rawAutoLogin = j['session.autoLogin'];
      if (rawAutoLogin != null && rawAutoLogin != '') {
        dynamic autoLogin;
        if (rawAutoLogin is String && rawAutoLogin.trimLeft().startsWith('{')) {
          try {
            autoLogin = jsonDecode(rawAutoLogin);
          } on FormatException {
            // The payload stays opaque; never echo source credential values.
          }
        } else if (rawAutoLogin is Map) {
          autoLogin = rawAutoLogin;
        }
        if (autoLogin is Map) {
          if (_hasUnsupportedJsonRoute(autoLogin)) {
            preview.warnings.add('$context：登录数据含未支持的路由，整项跳过');
            continue;
          }
          if (autoLogin['session.user'] is String) {
            username = autoLogin['session.user'] as String;
          }
          preview.warnings.add('$context：仅读取明文登录用户名；凭据未导入，请手动配置');
        } else {
          preview.warnings.add('$context：加密或无法读取的登录凭据未导入；请在来源应用解锁，认证信息需手动配置');
        }
      }
      if (j.containsKey('session.oneKey')) {
        preview.warnings.add('$context：来源凭据引用未导入，请手动配置；不会读取其它本地文件');
      }
    } else if (!wind && j['auth'] != null) {
      final auth = j['auth'];
      if (auth is! Map || auth['mode'] != 'none' || auth.length != 1) {
        preview.warnings.add('$context：来源凭据和认证引用未导入，请手动配置');
      }
    }
    var group = wind ? string('session.group') ?? '' : string('group') ?? '';
    if (wind) {
      group = group
          .split('>')
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .join('/');
    } else if (j.containsKey('group_path')) {
      final path = j['group_path'];
      if (path is! List ||
          path.any((part) => part is! String || part.trim().isEmpty)) {
        preview.warnings.add('$context 分组路径无效，整项跳过');
        continue;
      }
      group = path.cast<String>().map((part) => part.trim()).join('/');
    }
    final portValue = j[wind ? 'session.port' : 'port'];
    final h = Host(
      id: Host.newId(),
      name:
          (wind
              ? string('session.label') ?? string('session.name')
              : string('name')) ??
          address ??
          '',
      address: address ?? '',
      username: username ?? (protocol == Protocol.ssh ? 'root' : ''),
      port: portValue == null
          ? (protocol == Protocol.telnet ? 23 : 22)
          : int.tryParse('$portValue') ?? 0,
      group: group,
      protocol: protocol,
    );
    final known = wind
        ? {
            'session.target',
            'session.protocol',
            'session.port',
            'session.label',
            'session.name',
            'session.user',
            'session.group',
            'session.autoLogin',
            'session.oneKey',
          }
        : {
            'host',
            'type',
            'protocol',
            'port',
            'name',
            'username',
            'group',
            'group_path',
            'auth',
            'network',
          };
    final unknown = j.keys.where((k) => !known.contains(k)).toList();
    if (unknown.isNotEmpty) {
      preview.warnings.add('$context：未导入字段 ${unknown.join(', ')}；凭据和命令需手动配置');
    }
    try {
      h.validate();
      preview.hosts.add(h);
      if (protocol == Protocol.ssh && username == null) {
        preview.warnings.add('$context：未指定可读取的用户名，暂使用 root，请在预览后确认');
      }
    } on FormatException {
      preview.warnings.add('$context 地址、用户名或端口无效');
    }
  }
  return preview;
}

bool _hasUnsupportedJsonRoute(dynamic value) {
  final pending = <dynamic>[value];
  final routingKey = RegExp(r'proxy|jump|gateway|tunnel', caseSensitive: false);
  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    if (current is Map) {
      for (final entry in current.entries) {
        final key = entry.key.toString();
        if (routingKey.hasMatch(key)) return true;
        if (key.toLowerCase() == 'network' &&
            entry.value != null &&
            (entry.value is! Map || (entry.value as Map).isNotEmpty)) {
          return true;
        }
        if (entry.value is Map || entry.value is List) pending.add(entry.value);
      }
    } else if (current is List) {
      pending.addAll(current);
    }
  }
  return false;
}
