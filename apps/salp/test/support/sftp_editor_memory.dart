import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:salp/core/sftp_editor.dart';

/// In-process file protocol fixture; production read/save code runs unchanged.
class EditorMemoryClient implements SftpClient {
  EditorMemoryClient(String text) {
    replace(text);
  }
  final files = <String, MemoryEditorNode>{};
  bool failRename = false;
  bool failWrite = false;
  void Function()? afterWrite;
  int renameCount = 0;
  String key(Object path) =>
      path is String ? path : utf8.decode(path as List<int>);
  MemoryEditorNode get remote => files['/remote/code.dart']!;
  void replace(String text) {
    files['/remote/code.dart'] = MemoryEditorNode(
      Uint8List.fromList(utf8.encode(text)),
    );
  }

  SftpEditorFile editor({void Function()? check}) => SftpEditorFile(
    this,
    Uint8List.fromList(utf8.encode('/remote/code.dart')),
    check ?? () {},
  );
  @override
  Future<SftpFileAttrs> stat(Object path, {bool followLink = true}) async =>
      files[key(path)]!.attributes;
  @override
  Future<SftpFile> open(
    Object path, {
    SftpFileOpenMode mode = SftpFileOpenMode.read,
  }) async {
    final name = key(path);
    if (mode != SftpFileOpenMode.read) {
      if (files.containsKey(name)) throw StateError('exists');
      files[name] = MemoryEditorNode(Uint8List(0));
    }
    return _MemoryHandle(this, files[name]!);
  }

  @override
  Future<void> renameAtomic(Object oldPath, Object newPath) async {
    if (failRename) throw StateError('unsupported');
    files[key(newPath)] = files.remove(key(oldPath))!;
    renameCount++;
  }

  @override
  Future<void> remove(Object path) async {
    files.remove(key(path));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MemoryEditorNode {
  MemoryEditorNode(this.bytes);
  Uint8List bytes;
  int mode = 0x81a0; // regular, 0640
  int modified = 100;
  SftpFileAttrs get attributes => SftpFileAttrs(
    size: bytes.length,
    mode: SftpFileMode.value(mode),
    modifyTime: modified,
    userID: 1000,
    groupID: 1000,
  );
}

class _MemoryHandle implements SftpFile {
  _MemoryHandle(this.client, this.node);
  final EditorMemoryClient client;
  final MemoryEditorNode node;
  @override
  Future<SftpFileAttrs> stat() async => node.attributes;
  @override
  Future<Uint8List> readBytes({int? length, int offset = 0}) async =>
      Uint8List.fromList(
        node.bytes.skip(offset).take(length ?? node.bytes.length).toList(),
      );
  @override
  Future<void> setStat(SftpFileAttrs attrs) async {
    if (attrs.mode != null) node.mode = attrs.mode!.value;
  }

  @override
  Future<void> writeBytes(
    Uint8List data, {
    int offset = 0,
    int chunkSize = 32768,
    int maxPendingRequests = 64,
  }) async {
    if (client.failWrite) throw StateError('write denied');
    // The staged file is private before any file contents are sent.
    if (node.mode != 0x180) throw StateError('staging permissions');
    node.bytes = Uint8List.fromList(data);
    client.afterWrite?.call();
  }

  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
