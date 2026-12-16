import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

import '../l10n/localization.dart';

enum RemoteFileProtocol { ftp, webdav, smb }

class RemoteFileEntry {
  const RemoteFileEntry(this.name, {required this.directory, this.size});
  final String name;
  final bool directory;
  final int? size;
}

/// Credentials remain in memory and are never included in process arguments.
class RemoteFileConnection {
  RemoteFileConnection(
    this.protocol,
    String endpoint,
    this.username,
    this.password,
  ) : root = Uri.parse(endpoint) {
    final schemes = switch (protocol) {
      RemoteFileProtocol.ftp => ['ftp', 'ftps'],
      RemoteFileProtocol.webdav => ['http', 'https'],
      RemoteFileProtocol.smb => ['smb'],
    };
    if (!schemes.contains(root.scheme) ||
        root.host.isEmpty ||
        root.userInfo.isNotEmpty ||
        root.hasQuery ||
        root.hasFragment ||
        username.contains(':') ||
        _controls.hasMatch(username) ||
        _controls.hasMatch(password) ||
        (protocol == RemoteFileProtocol.smb &&
            (root.pathSegments.where((s) => s.isNotEmpty).isEmpty ||
                root.hasPort))) {
      throw LocalizedFormatException((l) => l.remoteFilesInvalidConnection);
    }
    for (final part in root.pathSegments.where((s) => s.isNotEmpty)) {
      validateRemoteName(part);
    }
  }
  final RemoteFileProtocol protocol;
  final Uri root;
  final String username, password;
}

final _controls = RegExp(r'[\x00-\x1f\x7f]');
void validateRemoteName(String name) {
  // Also exclude smbclient's command language metacharacters. Never pass a
  // server supplied name back to a command interpreter without validation.
  if (name.isEmpty ||
      name == '.' ||
      name == '..' ||
      RegExp(r'''[/\\";*?]''').hasMatch(name) ||
      _controls.hasMatch(name)) {
    throw LocalizedFormatException((l) => l.remoteFilesInvalidName);
  }
}

abstract interface class RemoteFileClient {
  Future<List<RemoteFileEntry>> list(List<String> path);
  Future<void> upload(List<String> path, String name, String localPath);
  Future<void> download(List<String> path, String name, String localPath);
  Future<void> rename(List<String> path, String name, String newName);
  Future<void> mkdir(List<String> path, String name);
  Future<void> delete(List<String> path, RemoteFileEntry entry);
}

typedef RemoteProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
  String input,
);

Future<ProcessResult> runRemoteFileProcess(
  String executable,
  List<String> arguments,
  String input,
) async {
  final process = await Process.start(executable, arguments, runInShell: false);
  final stdout = process.stdout.transform(utf8.decoder).join();
  final stderr = process.stderr
      .transform(const Utf8Decoder(allowMalformed: true))
      .join();
  final timer = Timer(const Duration(minutes: 5), () => process.kill());
  try {
    process.stdin.write(input);
    await process.stdin.close();
    final code = await process.exitCode;
    return ProcessResult(process.pid, code, await stdout, await stderr);
  } finally {
    timer.cancel();
  }
}

class ProcessRemoteFileClient implements RemoteFileClient {
  ProcessRemoteFileClient(
    this.connection, {
    this.runner = runRemoteFileProcess,
  });
  final RemoteFileConnection connection;
  final RemoteProcessRunner runner;
  bool get _smb => connection.protocol == RemoteFileProtocol.smb;
  bool get _ftp => connection.protocol == RemoteFileProtocol.ftp;

  List<String> _parts(List<String> path) {
    for (final part in path) {
      validateRemoteName(part);
    }
    return [
      ...connection.root.pathSegments.where((s) => s.isNotEmpty),
      ...path,
    ];
  }

  Uri _url(List<String> path, {bool directory = false}) => connection.root
      .replace(pathSegments: [..._parts(path), if (directory) '']);
  String _ftpPath(List<String> path) => '/${_parts(path).join('/')}';
  String _quote(String value) =>
      '"${value.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n').replaceAll('\r', '\\r')}"';

  Future<String> _curl(
    List<String> path,
    List<String> options, {
    bool directory = false,
  }) async {
    final config = [
      'silent',
      'show-error',
      'fail',
      'globoff',
      'path-as-is',
      'connect-timeout = 20',
      'max-time = 280',
      'proto = ${_quote('=${connection.root.scheme}')}',
      'user = ${_quote('${connection.username}:${connection.password}')}',
      'url = ${_quote(_url(path, directory: directory).toString())}',
      ...options,
    ].join('\n');
    return _run('curl', ['--disable', '--config', '-'], '$config\n');
  }

  Future<String> _run(
    String executable,
    List<String> args,
    String input,
  ) async {
    try {
      final result = await runner(executable, args, input);
      if (result.exitCode != 0 ||
          (_smb &&
              RegExp(r'\bNT_STATUS_[A-Z_]+')
                  .hasMatch('${result.stdout} ${result.stderr}'))) {
        // Tool stderr can contain credentials, URLs or server controlled text.
        throw LocalizedException(
          (l) => l.remoteFilesCommandFailed(executable, result.exitCode),
        );
      }
      return result.stdout as String;
    } on ProcessException {
      throw LocalizedException((l) => l.remoteFilesToolMissing(executable));
    }
  }

  String _smbPath(List<String> path) {
    final parts = _parts(path).skip(1).join('\\');
    return '\\$parts';
  }

  Future<String> _smbCommand(String command) {
    final root = connection.root;
    final share = root.pathSegments.firstWhere((s) => s.isNotEmpty);
    // smbclient reads its authentication file from stdin on POSIX. No secret
    // file is left on disk; commands are separate argv, never shell text.
    if (Platform.isWindows) {
      throw LocalizedException(
        (l) => l.remoteFilesToolMissing('smbclient (POSIX)'),
      );
    }
    return _run(
      'smbclient',
      [
        '//${root.host}/$share',
        '-A',
        '/dev/stdin',
        '-g',
        '-t',
        '20',
        '-c',
        command,
      ],
      'username = ${connection.username}\npassword = ${connection.password}\n',
    );
  }

  @override
  Future<List<RemoteFileEntry>> list(List<String> path) async {
    final entries = <RemoteFileEntry>[];
    if (_smb) {
      final text = await _smbCommand('ls "${_smbPath(path)}\\*"');
      for (final line in const LineSplitter().convert(text)) {
        final match = RegExp(r'^\s{2}(.+?)\s+([A-Z]+)\s+(\d+)\s+\w{3}\s')
            .firstMatch(line);
        if (match == null) continue;
        final name = match[1]!;
        if (name == '.' || name == '..') continue;
        validateRemoteName(name);
        entries.add(
          RemoteFileEntry(
            name,
            directory: match[2]!.contains('D'),
            size: int.parse(match[3]!),
          ),
        );
      }
    } else if (_ftp) {
      final text = await _curl(path, ['request = "MLSD"'], directory: true);
      for (final line in const LineSplitter().convert(text)) {
        if (line.isEmpty) continue;
        final match = RegExp(r'^(.+?;) (.+)$').firstMatch(line);
        if (match == null) {
          throw LocalizedFormatException((l) => l.remoteFilesInvalidListing);
        }
        final facts = <String, String>{};
        for (final fact in match[1]!.split(';')) {
          final index = fact.indexOf('=');
          if (index > 0) {
            facts[fact.substring(0, index).toLowerCase()] = fact.substring(
              index + 1,
            );
          }
        }
        final type = facts['type']?.toLowerCase();
        if (type == 'cdir' || type == 'pdir') continue;
        if (type != 'dir' && type != 'file') continue;
        validateRemoteName(match[2]!);
        entries.add(
          RemoteFileEntry(
            match[2]!,
            directory: type == 'dir',
            size: int.tryParse(facts['size'] ?? ''),
          ),
        );
      }
    } else {
      final text = await _curl(path, [
        'request = "PROPFIND"',
        'header = "Depth: 1"',
        'header = "Content-Type: application/xml"',
        'data = ${_quote('<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getcontentlength/></d:prop></d:propfind>')}',
      ], directory: true);
      final document = XmlDocument.parse(text);
      if (document.rootElement.name.local != 'multistatus') {
        throw LocalizedFormatException((l) => l.remoteFilesInvalidListing);
      }
      final base = _url(path, directory: true);
      for (final response in document.descendants.whereType<XmlElement>().where(
        (e) => e.name.local == 'response',
      )) {
        final href = response.childElements
            .where((e) => e.name.local == 'href')
            .firstOrNull
            ?.innerText;
        if (href == null) continue;
        final uri = base.resolve(href);
        if (uri.origin != base.origin) continue;
        final parts = uri.pathSegments.where((s) => s.isNotEmpty).toList();
        final parent = _parts(path);
        if (parts.length != parent.length + 1 ||
            !List.generate(
              parent.length,
              (i) => parts[i] == parent[i],
            ).every((v) => v)) {
          continue;
        }
        final props = response.childElements
            .where((e) => e.name.local == 'propstat')
            .where(
              (e) => e.childElements.any(
                (s) =>
                    s.name.local == 'status' &&
                    RegExp(r'\s200\s').hasMatch(s.innerText),
              ),
            )
            .expand((e) => e.descendants.whereType<XmlElement>())
            .toList();
        if (props.isEmpty) continue;
        validateRemoteName(parts.last);
        entries.add(
          RemoteFileEntry(
            parts.last,
            directory: props.any((e) => e.name.local == 'collection'),
            size: int.tryParse(
              props
                      .where((e) => e.name.local == 'getcontentlength')
                      .firstOrNull
                      ?.innerText ??
                  '',
            ),
          ),
        );
      }
    }
    entries.sort(
      (a, b) => a.directory == b.directory
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : a.directory
          ? -1
          : 1,
    );
    return entries;
  }

  Future<void> _ftpCommand(List<String> path, List<String> commands) async {
    await _curl(path, [
      for (final command in commands) 'quote = ${_quote(command)}',
      'list-only',
    ], directory: true);
  }

  @override
  Future<void> mkdir(List<String> path, String name) async {
    validateRemoteName(name);
    if (_smb) {
      await _smbCommand('mkdir "${_smbPath([...path, name])}"');
    } else if (_ftp) {
      await _ftpCommand(path, [
        'MKD ${_ftpPath([...path, name])}',
      ]);
    } else {
      await _curl([...path, name], ['request = "MKCOL"'], directory: true);
    }
  }

  @override
  Future<void> rename(List<String> path, String name, String newName) async {
    validateRemoteName(name);
    validateRemoteName(newName);
    if (_smb) {
      await _smbCommand(
        'rename "${_smbPath([...path, name])}" "${_smbPath([...path, newName])}"',
      );
    } else if (_ftp) {
      await _ftpCommand(path, [
        'RNFR ${_ftpPath([...path, name])}',
        'RNTO ${_ftpPath([...path, newName])}',
      ]);
    } else {
      await _curl(
        [...path, name],
        [
          'request = "MOVE"',
          'header = ${_quote('Destination: ${_url([...path, newName])}')}',
          'header = "Overwrite: F"',
        ],
      );
    }
  }

  @override
  Future<void> delete(List<String> path, RemoteFileEntry entry) async {
    validateRemoteName(entry.name);
    if (_smb) {
      await _smbCommand(
        '${entry.directory ? 'rmdir' : 'del'} "${_smbPath([...path, entry.name])}"',
      );
    } else if (_ftp) {
      await _ftpCommand(path, [
        '${entry.directory ? 'RMD' : 'DELE'} ${_ftpPath([...path, entry.name])}',
      ]);
    } else {
      final body = await _curl(
        [...path, entry.name],
        ['request = "DELETE"'],
        directory: entry.directory,
      );
      if (body.contains('multistatus')) {
        final doc = XmlDocument.parse(body);
        if (doc.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'status')
            .any((e) => !RegExp(r'\s2\d\d\s').hasMatch(e.innerText))) {
          throw LocalizedException((l) => l.remoteFilesPartialDelete);
        }
      }
    }
  }

  void _localPath(String path) {
    if (!File(path).isAbsolute ||
        _controls.hasMatch(path) ||
        path.contains('"') ||
        (_smb && path.contains(';'))) {
      throw LocalizedFormatException((l) => l.remoteFilesInvalidName);
    }
  }

  @override
  Future<void> upload(List<String> path, String name, String localPath) async {
    validateRemoteName(name);
    _localPath(localPath);
    if (_smb) {
      await _smbCommand('put "$localPath" "${_smbPath([...path, name])}"');
    } else {
      await _curl([...path, name], ['upload-file = ${_quote(localPath)}']);
    }
  }

  @override
  Future<void> download(
    List<String> path,
    String name,
    String localPath,
  ) async {
    validateRemoteName(name);
    _localPath(localPath);
    // Failed transfers must never replace an existing local file.
    final staging = await Directory(File(localPath).parent.path)
        .createTemp('.salp-download-');
    final temporary = '${staging.path}/content';
    try {
      if (_smb) {
        await _smbCommand('get "${_smbPath([...path, name])}" "$temporary"');
      } else {
        await _curl([...path, name], ['output = ${_quote(temporary)}']);
      }
      await File(temporary).rename(localPath);
    } finally {
      await staging.delete(recursive: true);
    }
  }
}
