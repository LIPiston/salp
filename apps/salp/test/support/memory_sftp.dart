import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/sftp_session.dart';

String pathLabel(Object path) =>
    path is String ? path : base64.encode(path as List<int>);

class MemorySftp extends FakeSftpClient {
  final files = <String, Uint8List>{};
  int reads = 0;
  int writes = 0;
  int largestWrite = 0;
  bool ended = false;
  void Function()? afterWrite;
  bool race = false;
  @override
  bool get isClosed => ended;
  @override
  Future<void> close() async {
    ended = true;
  }

  @override
  Future<SftpFileAttrs> stat(Object path, {bool followLink = true}) async {
    final data = files[pathLabel(path)];
    if (data == null) throw SftpStatusError(2, 'missing');
    return SftpFileAttrs(size: data.length, mode: SftpFileMode.value(0x8000));
  }

  @override
  Future<SftpFile> open(
    Object path, {
    SftpFileOpenMode mode = SftpFileOpenMode.read,
  }) async {
    final key = pathLabel(path);
    final writing = mode != SftpFileOpenMode.read;
    if (writing) {
      if (files.containsKey(key)) throw SftpStatusError(4, 'exists');
      files[key] = Uint8List(0);
    } else if (!files.containsKey(key)) {
      throw SftpStatusError(2, 'missing');
    }
    return MemoryFile(this, key);
  }

  @override
  Future<void> remove(Object path) async {
    files.remove(pathLabel(path));
  }

  @override
  Future<void> renameNoReplace(Object oldPath, Object newPath) async {
    final key = pathLabel(newPath);
    if (race) files[key] = Uint8List.fromList([99]);
    if (files.containsKey(key)) throw SftpStatusError(4, 'exists');
    files[key] = files.remove(pathLabel(oldPath))!;
  }
}

// noSuchMethod keeps the fixture limited to the APIs under test.
class FakeSftpClient implements SftpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MemoryFile implements SftpFile {
  MemoryFile(this.owner, this.key);
  final MemorySftp owner;
  final String key;
  @override
  Future<SftpFileAttrs> stat() async => SftpFileAttrs(
    size: owner.files[key]!.length,
    mode: SftpFileMode.value(0x8000),
  );
  @override
  Stream<Uint8List> read({
    int? length,
    int offset = 0,
    void Function(int)? onProgress,
    int chunkSize = 32768,
    int maxPendingRequests = 64,
  }) async* {
    final bytes = owner.files[key]!;
    for (var i = offset; i < bytes.length; i += chunkSize) {
      owner.reads++;
      yield Uint8List.sublistView(
        bytes,
        i,
        (i + chunkSize).clamp(0, bytes.length),
      );
    }
  }

  @override
  Future<void> writeBytes(
    Uint8List data, {
    int offset = 0,
    int chunkSize = 32768,
    int maxPendingRequests = 64,
  }) async {
    owner.writes++;
    if (data.length > owner.largestWrite) owner.largestWrite = data.length;
    owner.files[key] = Uint8List.fromList([...owner.files[key]!, ...data]);
    owner.afterWrite?.call();
  }

  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MemorySession extends SftpSession {
  MemorySession(String id)
    : super(
        Host(id: id, name: id, address: 'local.fixture', username: 'test'),
        local: LocalBrowser()..initialized = true,
      ) {
    client = memory;
    path = Uint8List.fromList(utf8.encode('/$id'));
    directoryReady = true;
  }
  final memory = MemorySftp();
  int refreshes = 0;
  @override
  Future<void> list(Uint8List target) async {
    refreshes++;
  }

  String key(List<int> name) => pathLabel(remoteChild(path, name));
}
