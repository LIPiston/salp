import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import '../l10n/localization.dart';
import 'host.dart';

const sftpEditorLimit = 1048576;

class SftpEditorSnapshot {
  SftpEditorSnapshot(this.bytes, this.attributes);
  final Uint8List bytes;
  final SftpFileAttrs attributes;

  bool sameRevision(SftpEditorSnapshot other) =>
      attributes.size == other.attributes.size &&
      attributes.modifyTime == other.attributes.modifyTime &&
      attributes.mode?.value == other.attributes.mode?.value &&
      attributes.userID == other.attributes.userID &&
      attributes.groupID == other.attributes.groupID &&
      listEquals(bytes, other.bytes);

  String get text {
    final decoded = utf8.decode(bytes);
    if (decoded.codeUnits.any((c) => c < 32 && c != 9 && c != 10 && c != 13)) {
      throw const FormatException('Binary file');
    }
    // Dart's UTF-8 decoder consumes the leading BOM. Keep it on save.
    return bytes.length >= 3 &&
            bytes[0] == 0xef &&
            bytes[1] == 0xbb &&
            bytes[2] == 0xbf
        ? '\ufeff$decoded'
        : decoded;
  }
}

class SftpEditorConflict implements Exception {
  SftpEditorConflict(this.remote);
  final SftpEditorSnapshot remote;
}

/// The editor stays bound to its original directory, transport and authority.
/// SFTP has no compare-and-swap: checking immediately before atomic replacement
/// narrows, but cannot eliminate, a concurrent writer's final rename window.
class SftpEditorFile {
  SftpEditorFile(this.client, Uint8List path, this.check)
    : path = Uint8List.fromList(path);
  final SftpClient client;
  final Uint8List path;
  final void Function() check;

  Future<SftpEditorSnapshot> read() async {
    check();
    final attr = await client.stat(path, followLink: false);
    check();
    if (attr.mode?.type != SftpFileType.regularFile) {
      throw LocalizedStateError((l) => l.filesEditorRegularOnly);
    }
    if ((attr.size ?? 0) > sftpEditorLimit) {
      throw LocalizedStateError((l) => l.filesErrorPreviewLimit);
    }
    final file = await client.open(path);
    try {
      check();
      final before = await file.stat();
      check();
      final bytes = await file.readBytes(length: sftpEditorLimit + 1);
      check();
      if (bytes.length > sftpEditorLimit) {
        throw LocalizedStateError((l) => l.filesErrorPreviewLimit);
      }
      final after = await file.stat();
      final current = await client.stat(path, followLink: false);
      check();
      final result = SftpEditorSnapshot(bytes, after);
      if (!SftpEditorSnapshot(bytes, attr).sameRevision(result) ||
          !SftpEditorSnapshot(bytes, before).sameRevision(result) ||
          !SftpEditorSnapshot(bytes, current).sameRevision(result)) {
        throw LocalizedStateError((l) => l.filesEditorReadChanged);
      }
      return result;
    } finally {
      await file.close();
    }
  }

  Future<SftpEditorSnapshot> save(
    SftpEditorSnapshot expected,
    Uint8List bytes,
  ) async {
    check();
    if (bytes.length > sftpEditorLimit) {
      throw LocalizedStateError((l) => l.filesErrorPreviewLimit);
    }
    final current = await read();
    if (!expected.sameRevision(current)) throw SftpEditorConflict(current);
    final slash = path.lastIndexOf(47);
    final temporary = Uint8List.fromList([
      ...path.sublist(0, slash + 1),
      ...utf8.encode('.salp-editor-${Host.newId()}.part'),
    ]);
    check();
    final output = await client.open(
      temporary,
      mode:
          SftpFileOpenMode.write |
          SftpFileOpenMode.create |
          SftpFileOpenMode.exclusive,
    );
    var committed = false;
    try {
      check();
      // Restrict the staged file before sending any contents.
      await output.setStat(SftpFileAttrs(mode: SftpFileMode.value(0x180)));
      check();
      await output.writeBytes(bytes, maxPendingRequests: 2);
      check();
      await output.setStat(
        SftpFileAttrs(
          mode: current.attributes.mode,
          userID: current.attributes.userID,
          groupID: current.attributes.groupID,
        ),
      );
      final written = await output.stat();
      await output.close();
      final latest = await read();
      if (!expected.sameRevision(latest)) throw SftpEditorConflict(latest);
      check();
      // No destructive truncate fallback when the server lacks this extension.
      await client.renameAtomic(temporary, path);
      committed = true;
      check();
      return SftpEditorSnapshot(Uint8List.fromList(bytes), written);
    } finally {
      try {
        await output.close();
      } catch (_) {}
      if (!committed) {
        try {
          await client.remove(temporary);
        } catch (_) {}
      }
    }
  }
}

bool isSftpImage(Uint8List bytes) =>
    (bytes.length >= 8 &&
        listEquals(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10])) ||
    (bytes.length >= 3 &&
        bytes[0] == 255 &&
        bytes[1] == 216 &&
        bytes[2] == 255) ||
    (bytes.length >= 6 &&
        (ascii.decode(bytes.sublist(0, 6), allowInvalid: true) == 'GIF87a' ||
            ascii.decode(bytes.sublist(0, 6), allowInvalid: true) ==
                'GIF89a')) ||
    (bytes.length >= 12 &&
        ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
        ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP');
