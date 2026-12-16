import 'media_preview.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../l10n/localization.dart';
import 'sftp_browser_state.dart';

enum LocalEntryKind { directory, file, link, other }

/// One entry from the current local directory. Symbolic links are recorded as
/// links and are never resolved while browsing or transferring.
class LocalEntry {
  const LocalEntry({
    required this.path,
    required this.name,
    required this.kind,
    this.size,
    this.modified,
  });

  final String path;
  final String name;
  final LocalEntryKind kind;
  final int? size;
  final DateTime? modified;

  bool get isDirectory => kind == LocalEntryKind.directory;
  bool get isFile => kind == LocalEntryKind.file;
  bool get isLink => kind == LocalEntryKind.link;

  String get typeLabel => switch (kind) {
    LocalEntryKind.directory => appStrings.filesLocalTypeFolder,
    LocalEntryKind.file => appStrings.filesLocalTypeFile,
    LocalEntryKind.link => appStrings.filesLocalTypeLink,
    LocalEntryKind.other => appStrings.filesLocalTypeOther,
  };
}

List<LocalEntry> browseLocalEntries(
  List<LocalEntry> entries, {
  String query = '',
  bool showHidden = true,
  SftpSort sort = SftpSort.name,
  bool ascending = true,
}) {
  final needle = query.toLowerCase();
  final result = entries
      .where(
        (entry) =>
            (showHidden || !entry.name.startsWith('.')) &&
            entry.name.toLowerCase().contains(needle),
      )
      .toList();
  result.sort((a, b) {
    if (a.isDirectory != b.isDirectory) {
      return a.isDirectory ? -1 : 1;
    }
    var order = switch (sort) {
      SftpSort.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      SftpSort.size => (a.size ?? -1).compareTo(b.size ?? -1),
      SftpSort.modified => (a.modified?.millisecondsSinceEpoch ?? -1).compareTo(
        b.modified?.millisecondsSinceEpoch ?? -1,
      ),
    };
    if (order == 0) order = a.name.compareTo(b.name);
    if (order == 0) order = a.path.compareTo(b.path);
    return ascending ? order : -order;
  });
  return result;
}

/// The local half of one SFTP workspace. State lives with the session so a
/// hidden tab or a pane switch never reloads or loses its directory.
class LocalBrowser extends ChangeNotifier {
  LocalBrowser({String? initialDirectory, this.maxEntries = 10000})
    : _home = initialDirectory == null ? null : _canonical(initialDirectory),
      path = initialDirectory == null ? null : _canonical(initialDirectory);

  final int maxEntries;

  String? _home;
  String? get home => _home;

  String? path;
  List<LocalEntry> entries = [];
  Object? error;
  Object? notice;
  String? get errorText => error == null ? null : '$error';
  String? get noticeText => notice == null ? null : '$notice';
  bool loading = false;
  bool initialized = false;
  bool locked = false;
  bool closed = false;

  String query = '';
  bool showHidden = true;
  SftpSort sort = SftpSort.name;
  bool ascending = true;
  final selected = <String>{};
  String? selectionPath;
  String? focused;
  double scrollOffset = 0;
  int revision = 0;

  final _history = <String>[];
  int _historyIndex = -1;
  int _listing = 0;
  int _action = 0;
  bool _disposed = false;

  bool get available => !closed && !locked;
  bool get canGoBack =>
      available && !loading && _historyIndex > 0 && _history.isNotEmpty;
  bool get canGoForward =>
      available &&
      !loading &&
      _historyIndex >= 0 &&
      _historyIndex + 1 < _history.length;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Resolves the system home once and starts browsing it. A missing or
  /// unusable home leaves [path] empty so the UI must ask for a folder.
  Future<void> ensureLoaded() async {
    if (initialized || closed || locked) return;
    initialized = true;
    final home = _home ?? _environmentHome();
    if (home == null) {
      _notify();
      return;
    }
    var resolved = _canonical(home);
    try {
      // Navigation never follows symlinks, but the user's home may itself be a
      // symlink or junction. Resolve only that root once so it can be opened;
      // every path below it stays lexical.
      if (FileSystemEntity.typeSync(resolved, followLinks: false) ==
          FileSystemEntityType.link) {
        resolved = _canonical(await Directory(resolved).resolveSymbolicLinks());
      }
    } on FileSystemException {
      // Let the normal navigation error explain an unusable home.
    }
    _home = resolved;
    await open(resolved);
  }

  /// Lexical path identity. This normalises separators and dot segments only;
  /// it deliberately does not resolve symbolic links or expand 8.3 names, so
  /// browsing keeps the no-follow contract and every stored path is spelled
  /// consistently on Linux and Windows.
  static String _canonical(String value) => p.normalize(value);

  static String? _environmentHome() {
    final value = Platform.isWindows
        ? Platform.environment['USERPROFILE']
        : Platform.environment['HOME'];
    if (value == null || value.trim().isEmpty) return null;
    return value;
  }

  String _absolute(String target) {
    var value = target.trim();
    if (value.isEmpty) {
      throw LocalizedFormatException((l10n) => l10n.filesLocalErrorInvalidPath);
    }
    if (value == '~' || value.startsWith('~/')) {
      final home = _home ?? _environmentHome();
      if (home == null) {
        throw LocalizedStateError((l10n) => l10n.filesLocalErrorHome);
      }
      value = value == '~' ? home : p.join(home, value.substring(2));
    }
    if (!p.isAbsolute(value)) {
      final base = path;
      if (base == null) {
        throw LocalizedStateError((l10n) => l10n.filesLocalErrorAbsolute);
      }
      value = p.join(base, value);
    }
    return _canonical(value);
  }

  Future<void> open(String target) async {
    if (closed || locked) {
      throw LocalizedStateError((l10n) => l10n.filesLocalErrorUnavailable);
    }
    final absolute = _absolute(target);
    initialized = true;
    await _load(absolute);
  }

  Future<void> refresh() async {
    if (closed || locked) {
      throw LocalizedStateError((l10n) => l10n.filesLocalErrorUnavailable);
    }
    final current = path;
    if (current == null) {
      initialized = false;
      await ensureLoaded();
      return;
    }
    await _load(current);
  }

  Future<void> goBack() async {
    if (!canGoBack) return;
    await _load(_history[_historyIndex - 1], historyIndex: _historyIndex - 1);
  }

  Future<void> goForward() async {
    if (!canGoForward) return;
    await _load(_history[_historyIndex + 1], historyIndex: _historyIndex + 1);
  }

  Future<void> goHome() async {
    final home = _home;
    if (home == null) return;
    await open(home);
  }

  Future<void> parent() async {
    final current = path;
    if (current == null) return;
    final up = p.dirname(current);
    if (up == current) return;
    await open(up);
  }

  Future<void> _load(String target, {int? historyIndex}) async {
    if (closed || locked) {
      throw LocalizedStateError((l10n) => l10n.filesLocalErrorUnavailable);
    }
    final request = ++_listing;
    loading = true;
    error = null;
    notice = null;
    _notify();
    try {
      final type = await FileSystemEntity.type(target, followLinks: false);
      if (closed || locked || request != _listing) return;
      if (type == FileSystemEntityType.link) {
        throw FileSystemException(appStrings.filesLocalErrorSymlink, target);
      }
      if (type != FileSystemEntityType.directory) {
        throw FileSystemException(appStrings.filesLocalErrorNotFolder, target);
      }
      final found = <LocalEntry>[];
      var limited = false;
      await for (final entity in Directory(
        target,
      ).list(followLinks: false, recursive: false)) {
        if (closed || locked || request != _listing) return;
        if (found.length >= maxEntries) {
          limited = true;
          break;
        }
        found.add(await _entry(entity));
        if (closed || locked || request != _listing) return;
      }
      if (closed || locked || request != _listing) return;

      final changed = path != target;
      entries = found;
      path = target;
      limited = limited || found.length >= maxEntries;
      notice = limited
          ? LocalizedException((l10n) => l10n.filesLocalLimit(maxEntries))
          : null;
      error = null;
      if (changed) {
        selected.clear();
        focused = null;
        scrollOffset = 0;
        selectionPath = target;
      } else {
        final existing = {
          for (final entry in entries)
            if (entry.isFile) entry.path,
        };
        selected.retainAll(existing);
        if (focused != null && !entries.any((entry) => entry.path == focused)) {
          focused = null;
        }
      }
      if (historyIndex != null) {
        _historyIndex = historyIndex;
      } else if (_historyIndex < 0 || _history[_historyIndex] != path) {
        _history.removeRange(_historyIndex + 1, _history.length);
        _history.add(path!);
        if (_history.length > 100) _history.removeAt(0);
        _historyIndex = _history.length - 1;
      }
      loading = false;
      _notify();
    } catch (_) {
      if (closed || locked || request != _listing) return;
      loading = false;
      error = LocalizedException((l10n) => l10n.filesLocalErrorRead);
      _notify();
    }
  }

  Future<LocalEntry> _entry(FileSystemEntity entity) async {
    final name = p.basename(entity.path);
    var kind = LocalEntryKind.other;
    int? size;
    DateTime? modified;
    try {
      final type = await FileSystemEntity.type(entity.path, followLinks: false);
      kind = switch (type) {
        FileSystemEntityType.directory => LocalEntryKind.directory,
        FileSystemEntityType.file => LocalEntryKind.file,
        FileSystemEntityType.link => LocalEntryKind.link,
        _ => LocalEntryKind.other,
      };
      if (kind == LocalEntryKind.directory || kind == LocalEntryKind.file) {
        final stat = await FileStat.stat(entity.path);
        size = kind == LocalEntryKind.file ? stat.size : null;
        modified = stat.modified;
      }
    } on FileSystemException {
      // A vanished or unreadable entry stays visible without fake metadata.
    }
    return LocalEntry(
      path: _canonical(entity.path),
      name: name,
      kind: kind,
      size: size,
      modified: modified,
    );
  }

  void clear() {
    query = '';
    showHidden = true;
    sort = SftpSort.name;
    ascending = true;
    selected.clear();
    selectionPath = null;
    focused = null;
    scrollOffset = 0;
    revision++;
  }

  void setLocked(bool value) {
    if (closed || locked == value) return;
    locked = value;
    if (value) {
      _listing++;
      _action++;
      loading = false;
      clear();
    }
    _notify();
  }

  void close() {
    if (closed || _disposed) return;
    closed = true;
    _listing++;
    _action++;
    loading = false;
    clear();
    _notify();
  }

  /// Captures a local choice (folder picker) so a lock or close invalidates it.
  void Function() captureAction() {
    if (closed || locked) {
      throw LocalizedStateError((l10n) => l10n.filesLocalErrorUnavailable);
    }
    final generation = _action;
    return () {
      if (closed || locked || generation != _action) {
        throw LocalizedStateError((l10n) => l10n.filesLocalErrorStale);
      }
    };
  }

  Future<Uint8List> preview(LocalEntry entry, {bool media = false}) async {
    final limit = media ? mediaPreviewMaxBytes : 1048576;
    final check = captureAction();
    await verifyLocalTransferSource(entry.path);
    check();
    final file = File(entry.path);
    final length = await file.length();
    check();
    if (length > limit) {
      throw LocalizedStateError(
        (l10n) =>
            media ? l10n.mediaPreviewTooLarge : l10n.filesErrorPreviewLimit,
      );
    }
    final handle = await file.open();
    late final Uint8List bytes;
    try {
      bytes = await handle.read(limit + 1);
    } finally {
      await handle.close();
    }
    check();
    if (bytes.length > limit) {
      throw LocalizedStateError(
        (l10n) =>
            media ? l10n.mediaPreviewTooLarge : l10n.filesErrorPreviewLimit,
      );
    }
    return bytes;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _listing++;
    _action++;
    super.dispose();
  }
}

/// Verifies a queued upload source immediately before it is read. A local file
/// that disappeared or became a symbolic link must fail instead of silently
/// serving different bytes.
Future<void> verifyLocalTransferSource(String path) async {
  final type = await FileSystemEntity.type(path, followLinks: false);
  if (type != FileSystemEntityType.file) {
    throw LocalizedStateError((l10n) => l10n.filesLocalErrorSourceChanged);
  }
}
