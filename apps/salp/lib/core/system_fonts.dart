import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/localization.dart';

/// FontLoader opens the first face of a collection. Reorder its offset directory
/// so that the selected face is first, keeping table data and checksums intact.
Uint8List prepareFontBytes(Uint8List bytes, int index) {
  if (index == 0) return bytes;
  if (bytes.length < 16 ||
      ascii.decode(bytes.sublist(0, 4), allowInvalid: true) != 'ttcf') {
    throw LocalizedFormatException(
      (l10n) => l10n.storageFontCollectionInvalid,
    );
  }
  final result = Uint8List.fromList(bytes);
  final data = ByteData.sublistView(result);
  final count = data.getUint32(8);
  if (index < 0 || index >= count || 12 + count * 4 > bytes.length) {
    throw LocalizedFormatException(
      (l10n) => l10n.storageFontCollectionIndexInvalid,
    );
  }
  final first = data.getUint32(12);
  data.setUint32(12, data.getUint32(12 + index * 4));
  data.setUint32(12 + index * 4, first);
  return result;
}

class FontChoice {
  const FontChoice(
    this.family,
    this.path, {
    this.monospace = false,
    this.faceIndex = 0,
  });
  final String family, path;
  final bool monospace;
  final int faceIndex;
}

class SystemFontService {
  static final instance = SystemFontService();
  Future<List<FontChoice>>? _catalog;
  final _loaded = <String, Future<void>>{};
  bool isLoaded(String family) => _loaded.containsKey(family);
  Future<List<FontChoice>> list({bool refresh = false}) {
    if (refresh) _catalog = null;
    return _catalog ??= compute(_scan, null).then(
      (rows) => rows
          .map(
            (r) => FontChoice(
              r['family'] as String,
              r['path'] as String,
              monospace: r['mono'] == true,
              faceIndex: r['index'] as int? ?? 0,
            ),
          )
          .toList(),
    );
  }

  Future<void> load(FontChoice choice) =>
      _loaded.putIfAbsent(choice.family, () async {
        try {
          final file = File(choice.path);
          if (await file.length() > 64 * 1024 * 1024) {
            throw LocalizedFormatException(
              (l10n) => l10n.storageFontFileTooLarge,
            );
          }
          final bytes = prepareFontBytes(
            await file.readAsBytes(),
            choice.faceIndex,
          );
          final loader = FontLoader(choice.family)
            ..addFont(Future.value(ByteData.sublistView(bytes)));
          await loader.load();
        } catch (_) {
          _loaded.remove(choice.family);
          rethrow;
        }
      });
  Future<void> restore(Iterable<String?> families) async {
    final requested = families.whereType<String>().toSet();
    if (requested.isEmpty) return;
    try {
      final choices = await list();
      for (final choice in choices.where((f) => requested.contains(f.family))) {
        await load(choice);
      }
    } catch (_) {
      /* Unavailable fonts fall back without rewriting the preference. */
    }
  }
}

List<Map<String, Object>> _scan(void _) {
  final families = <String, Map<String, Object>>{};
  if (Platform.isLinux) {
    final result = Process.runSync('fc-list', [
      '--format',
      '%{family}\t%{file}\t%{spacing}\t%{slant}\t%{weight}\t%{index}\n',
    ]);
    if (result.exitCode != 0) {
      throw LocalizedStateError((l10n) => l10n.storageFontListFailed);
    }
    for (final line in (result.stdout as String).split('\n')) {
      final values = line.split('\t');
      if (values.length != 6 || values[1].isEmpty) continue;
      final name = values[0].split(',').first.trim();
      if (name.isEmpty) continue;
      final rank =
          (values[3] == '0' ? 0 : 1000) +
          ((int.tryParse(values[4].split(',').first) ?? 80) - 80).abs();
      final key = name.toLowerCase();
      if (rank < (families[key]?['rank'] as int? ?? 99999)) {
        families[key] = {
          'family': name,
          'path': values[1],
          'mono': values[2] == '100' || values[2] == '110',
          'rank': rank,
          'index': (int.tryParse(values[5]) ?? 0) & 0xffff,
        };
      }
    }
  } else {
    final directories = Platform.isWindows
        ? [
            '${Platform.environment['WINDIR'] ?? r'C:\Windows'}\\Fonts',
            if (Platform.environment['LOCALAPPDATA'] != null)
              '${Platform.environment['LOCALAPPDATA']}\\Microsoft\\Windows\\Fonts',
          ]
        : ['/system/fonts', '/product/fonts', '/system_ext/fonts'];
    for (final path in directories) {
      final directory = Directory(path);
      if (!directory.existsSync()) continue;
      for (final entity in directory.listSync(followLinks: false)) {
        if (entity is! File ||
            !RegExp(
              r'\.(ttf|otf|ttc)$',
              caseSensitive: false,
            ).hasMatch(entity.path)) {
          continue;
        }
        try {
          if (entity.lengthSync() > 64 * 1024 * 1024) continue;
          for (final row in readFontMetadata(
            entity.readAsBytesSync(),
            entity.path,
          )) {
            final key = (row['family'] as String).toLowerCase();
            if ((row['rank'] as int) <
                (families[key]?['rank'] as int? ?? 99999)) {
              families[key] = row;
            }
          }
        } catch (_) {
          /* One inaccessible or malformed font does not hide the catalog. */
        }
      }
    }
  }
  final result = families.values.toList()
    ..sort(
      (a, b) => (a['family'] as String).toLowerCase().compareTo(
        (b['family'] as String).toLowerCase(),
      ),
    );
  return result;
}

/// Reads public OpenType name/post tables, including TTC collection members.
List<Map<String, Object>> readFontMetadata(Uint8List bytes, String path) {
  final data = ByteData.sublistView(bytes);
  int u16(int offset) => data.getUint16(offset);
  int u32(int offset) => data.getUint32(offset);
  String tag(int offset) => ascii.decode(bytes.sublist(offset, offset + 4));
  final starts = tag(0) == 'ttcf'
      ? [for (var i = 0; i < u32(8).clamp(0, 128); i++) u32(12 + i * 4)]
      : [0];
  final result = <Map<String, Object>>[];
  for (var index = 0; index < starts.length; index++) {
    final start = starts[index];
    final tables = <String, int>{};
    for (var i = 0; i < u16(start + 4); i++) {
      final row = start + 12 + i * 16;
      tables[tag(row)] = u32(row + 8);
    }
    final names = tables['name'];
    if (names == null) continue;
    String? family;
    var score = -1;
    for (var i = 0; i < u16(names + 2); i++) {
      final row = names + 6 + i * 12;
      final platform = u16(row), language = u16(row + 4), id = u16(row + 6);
      if (id != 1 && id != 16) continue;
      final begin = names + u16(names + 4) + u16(row + 10);
      final length = u16(row + 8);
      if (length > 1024 || begin + length > bytes.length) continue;
      final value = platform == 0 || platform == 3
          ? String.fromCharCodes([
              for (var j = 0; j + 1 < length; j += 2) u16(begin + j),
            ])
          : latin1.decode(bytes.sublist(begin, begin + length));
      final rank =
          (id == 16 ? 4 : 0) +
          (language == 0x409 ? 2 : 0) +
          (platform == 3 ? 1 : 0);
      if (rank > score && value.isNotEmpty) {
        family = value;
        score = rank;
      }
    }
    if (family != null) {
      result.add({
        'family': family,
        'path': path,
        'index': index,
        'mono': tables['post'] != null && u32(tables['post']! + 12) != 0,
        'rank': tables['OS/2'] == null
            ? 100
            : (u16(tables['OS/2']! + 4) - 400).abs() +
                  ((u16(tables['OS/2']! + 62) & 1) == 0 ? 0 : 1000),
      });
    }
  }
  return result;
}
