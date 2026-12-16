import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import '../l10n/localization.dart';
import 'host.dart';
import 'sftp_session.dart';

/// The trash stays beside its sources, so a server rename never needs a copy
/// across filesystems. Each private slot contains one item under its byte-exact
/// original name; no local database or text path decoding is needed to recover.
abstract interface class SftpTrashStore {
  Future<SftpFileAttrs?> stat(Uint8List path);
  Future<List<SftpName>> list(Uint8List path);
  Future<void> mkdir(Uint8List path);
  Future<void> move(Uint8List source, Uint8List target);
  Future<void> rmdir(Uint8List path);
}

class SftpClientTrashStore implements SftpTrashStore {
  SftpClientTrashStore(this.client);
  final SftpClient client;

  @override
  Future<SftpFileAttrs?> stat(Uint8List path) async {
    try {
      return await client.stat(path, followLink: false);
    } on SftpStatusError catch (e) {
      if (e.code == 2) return null;
      rethrow;
    }
  }

  @override
  Future<List<SftpName>> list(Uint8List path) async {
    final result = <SftpName>[];
    await for (final batch in client.readdir(path)) {
      result.addAll(
        batch.where(
          (e) =>
              !listEquals(e.filenameBytes, [46]) &&
              !listEquals(e.filenameBytes, [46, 46]),
        ),
      );
      if (result.length > 10000) {
        throw LocalizedStateError((l) => l.filesErrorDirectoryTooLarge(10000));
      }
    }
    return result;
  }

  @override
  Future<void> mkdir(Uint8List path) => client.mkdir(
    path,
    SftpFileAttrs(mode: SftpFileMode.value(0x4000 | 0x1c0)),
  );
  @override
  Future<void> move(Uint8List source, Uint8List target) =>
      client.renameNoReplace(source, target);
  @override
  Future<void> rmdir(Uint8List path) => client.rmdir(path);
}

class SftpTrashItem {
  SftpTrashItem(this.slot, this.entry);
  final String slot;
  final SftpName entry;
}

class SftpTrash {
  SftpTrash({
    required this.store,
    required Uint8List directory,
    required this.check,
  }) : directory = Uint8List.fromList(directory);

  static const folder = '.salp-trash';
  final SftpTrashStore store;
  final Uint8List directory;
  final void Function() check;
  Uint8List get _root => remoteChild(directory, utf8.encode(folder));
  static final _slotPattern = RegExp(r'^item-[A-Za-z0-9_-]{16}$');

  void _guard() {
    check();
    // Never recursively trash the recovery area, including from inside it.
    if (directory.splitBytes().any(
      (part) => listEquals(part, utf8.encode(folder)),
    )) {
      throw LocalizedStateError((l) => l.filesTrashUnsafe);
    }
  }

  Future<bool> _privateDirectory(Uint8List path, {bool missing = false}) async {
    _guard();
    final attr = await store.stat(path);
    _guard();
    if (attr == null && missing) return false;
    if (attr == null ||
        !attr.isDirectory ||
        attr.isSymbolicLink ||
        attr.mode == null ||
        (attr.mode!.value & 0x3f) != 0) {
      throw LocalizedStateError((l) => l.filesTrashUnsafe);
    }
    return true;
  }

  Future<void> trash(SftpName entry) async {
    _guard();
    if (listEquals(entry.filenameBytes, utf8.encode(folder))) {
      throw LocalizedStateError((l) => l.filesTrashUnsafe);
    }
    final source = remoteChild(directory, entry.filenameBytes);
    if (!await _privateDirectory(_root, missing: true)) {
      _guard();
      await store.mkdir(_root);
    }
    await _privateDirectory(_root);
    final slot = remoteChild(_root, utf8.encode('item-${Host.newId()}'));
    _guard();
    await store.mkdir(slot); // Exclusive reservation, never reuse a slot.
    await _privateDirectory(slot);
    await _privateDirectory(_root);
    _guard();
    // Failure leaves the source intact. Never fall back to permanent removal.
    await store.move(source, remoteChild(slot, entry.filenameBytes));
    _guard();
  }

  Future<List<SftpTrashItem>> browse() async {
    if (!await _privateDirectory(_root, missing: true)) return [];
    final slots = await store.list(_root);
    _guard();
    final result = <SftpTrashItem>[];
    for (final slot in slots) {
      final name = remoteLabel(slot.filenameBytes);
      if (!_slotPattern.hasMatch(name)) continue;
      final path = remoteChild(_root, slot.filenameBytes);
      await _privateDirectory(path);
      final entries = await store.list(path);
      _guard();
      if (entries.length == 1) {
        remoteChild(
          path,
          entries.single.filenameBytes,
        ); // Validate untrusted names.
        result.add(SftpTrashItem(name, entries.single));
      }
    }
    return result;
  }

  Future<void> restore(SftpTrashItem item, {String? name}) async {
    _guard();
    if (!_slotPattern.hasMatch(item.slot)) {
      throw LocalizedStateError((l) => l.filesTrashUnsafe);
    }
    final bytes = name == null ? item.entry.filenameBytes : utf8.encode(name);
    final target = remoteChild(directory, bytes);
    if (listEquals(bytes, utf8.encode(folder))) {
      throw LocalizedStateError((l) => l.filesTrashUnsafe);
    }
    await _privateDirectory(_root);
    final slot = remoteChild(_root, utf8.encode(item.slot));
    await _privateDirectory(slot);
    final exists = await store.stat(target);
    _guard();
    if (exists != null) {
      throw LocalizedStateError((l) => l.filesTrashConflict);
    }
    await _privateDirectory(_root);
    await _privateDirectory(slot);
    _guard();
    await store.move(remoteChild(slot, item.entry.filenameBytes), target);
    // Empty slots are harmless after interruption and ignored by browse().
    try {
      _guard();
      await store.rmdir(slot);
    } catch (_) {}
    _guard();
  }
}

extension on Uint8List {
  Iterable<List<int>> splitBytes() sync* {
    var start = 0;
    for (var i = 0; i <= length; i++) {
      if (i == length || this[i] == 47) {
        yield sublist(start, i);
        start = i + 1;
      }
    }
  }
}

SftpTrash sftpTrashFor(SftpSession session) {
  final check = session.captureAction();
  final owner = session.client!;
  return SftpTrash(
    store: SftpClientTrashStore(owner),
    directory: session.path,
    check: () {
      check();
      if (!identical(session.client, owner)) {
        throw LocalizedStateError((l) => l.filesErrorOperationContextChanged);
      }
    },
  );
}
