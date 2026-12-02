// Read-only reader for redb file format version 3 (redb 4.x, the format
// NyaTerm pins at 4.3.0). It intentionally supports only normal
// `&str -> &str` tables, which is what NyaTerm's portable snapshot uses
// (`snapshot_meta` / `entity_docs`, and legacy `json_docs` / `text_docs`).
//
// Anything else - fixed-width values, fixed-width keys, multimap tables,
// unknown type names, unknown file versions - is rejected explicitly instead
// of being guessed at. Errors never contain keys, values or file paths.
import 'dart:convert';
import 'dart:typed_data';

import 'xxh3_128.dart';

enum RedbErrorCode {
  badMagic,
  unsupportedVersion,
  truncated,
  badChecksum,
  badLayout,
  unsupportedTable,
  missingTable,
  unsupportedSnapshotSchema,
  recoveryRequired,
}

class RedbFormatException implements Exception {
  final RedbErrorCode code;
  final String message;

  const RedbFormatException(this.code, this.message);

  @override
  String toString() => 'RedbFormatException(${code.name}): $message';
}

/// A decoded `InternalTableDefinition` from redb's user table tree.
class RedbTableInfo {
  final String name;
  final int tableType;

  /// Number of key/value pairs recorded for the table.
  final int length;

  /// Raw encoded `PageNumber` of the table root, or null for an empty table.
  final int? rootPage;

  final int? fixedKeySize;
  final int? fixedValueSize;
  final int keyAlignment;
  final int valueAlignment;
  final int keyTypeClassification;
  final String keyTypeName;
  final int valueTypeClassification;
  final String valueTypeName;

  const RedbTableInfo({
    required this.name,
    required this.tableType,
    required this.length,
    required this.rootPage,
    required this.fixedKeySize,
    required this.fixedValueSize,
    required this.keyAlignment,
    required this.valueAlignment,
    required this.keyTypeClassification,
    required this.keyTypeName,
    required this.valueTypeClassification,
    required this.valueTypeName,
  });

  /// True only for a normal table with variable-width `&str` keys and values.
  bool get isStringToString =>
      tableType == _tableTypeNormal &&
      fixedKeySize == null &&
      fixedValueSize == null &&
      keyAlignment == 1 &&
      valueAlignment == 1 &&
      keyTypeClassification == _typeInternal &&
      keyTypeName == '&str' &&
      valueTypeClassification == _typeInternal &&
      valueTypeName == '&str';
}

class RedbTable {
  final String name;
  final Map<String, String> rows;

  const RedbTable(this.name, this.rows);

  int get length => rows.length;

  Map<String, String> get asMap => rows;

  String? operator [](String key) => rows[key];
}

/// A decoded NyaTerm portable snapshot (schema 2 or 3).
class PortableSnapshot {
  final int schemaVersion;
  final String metaJson;
  final Map<String, String> entityDocs;
  final Map<String, String> legacyJsonDocs;
  final Map<String, String> legacyTextDocs;

  const PortableSnapshot({
    required this.schemaVersion,
    required this.metaJson,
    required this.entityDocs,
    required this.legacyJsonDocs,
    required this.legacyTextDocs,
  });
}

class RedbDatabase {
  final Uint8List _bytes;

  final int pageSize;
  final int _regionHeaderPages;
  final int _regionMaxDataPages;
  final int _regionSize;
  final int _numRegions;

  /// 0 or 1, the commit slot that was used.
  final int usedSlot;
  final int transactionId;

  final Map<String, RedbTableInfo> tableDefinitions;
  final Map<String, _BtreeHeader> _roots;

  RedbDatabase._(
    this._bytes,
    this._roots, {
    required this.pageSize,
    required int regionHeaderPages,
    required int regionMaxDataPages,
    required int fullRegions,
    required int trailingPages,
    required this.usedSlot,
    required this.transactionId,
    required this.tableDefinitions,
  }) : _regionHeaderPages = regionHeaderPages,
       _regionMaxDataPages = regionMaxDataPages,
       _regionSize = (regionHeaderPages + regionMaxDataPages) * pageSize,
       _numRegions = fullRegions + (trailingPages > 0 ? 1 : 0);

  Iterable<String> get tableNames => tableDefinitions.keys;

  factory RedbDatabase.open(Uint8List bytes) => _parse(bytes);

  static RedbDatabase _parse(Uint8List bytes) {
    if (bytes.length < _dbHeaderSize) {
      throw const RedbFormatException(
        RedbErrorCode.truncated,
        'file is smaller than the redb header',
      );
    }
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) {
        throw const RedbFormatException(
          RedbErrorCode.badMagic,
          'not a redb database',
        );
      }
    }

    final godByte = bytes[_godByteOffset];
    final primaryBit = godByte & 1;
    final recoveryRequired = (godByte & 2) == 2;
    final twoPhaseCommit = (godByte & 4) == 4;

    final pageSize = _u32(bytes, 12);
    if (pageSize < 512 || !_isPowerOfTwo(pageSize)) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'invalid redb page size',
      );
    }
    if (bytes.length < pageSize) {
      throw const RedbFormatException(
        RedbErrorCode.truncated,
        'file is smaller than one page',
      );
    }

    final regionHeaderPages = _u32(bytes, 16);
    final regionMaxDataPages = _u32(bytes, 20);
    final fullRegions = _u32(bytes, 24);
    final trailingPages = _u32(bytes, 28);

    if (regionMaxDataPages == 0 || regionMaxDataPages > _maxPageIndex + 1) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'invalid region data page count',
      );
    }
    if (regionHeaderPages > _maxPageIndex + 1) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'invalid region header page count',
      );
    }
    if (trailingPages > regionMaxDataPages) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'invalid trailing region page count',
      );
    }
    final numRegions = fullRegions + (trailingPages > 0 ? 1 : 0);
    if (numRegions == 0 || numRegions > _maxRegions) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'invalid region count',
      );
    }
    if (recoveryRequired) {
      throw const RedbFormatException(
        RedbErrorCode.recoveryRequired,
        'database requires recovery',
      );
    }

    final fullRegionSize = (regionHeaderPages + regionMaxDataPages) * pageSize;
    final trailingSize = trailingPages > 0
        ? (regionHeaderPages + trailingPages) * pageSize
        : 0;
    final expectedLength =
        pageSize + fullRegions * fullRegionSize + trailingSize;
    if (bytes.length < expectedLength) {
      throw const RedbFormatException(
        RedbErrorCode.truncated,
        'file is shorter than its declared layout',
      );
    }
    if (bytes.length != expectedLength) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'file length does not match its layout',
      );
    }

    final slot0 = _parseSlot(bytes, 0, _slot0Offset);
    final slot1 = _parseSlot(bytes, 1, _slot1Offset);

    if (slot0.version != _fileFormatVersion3 &&
        slot1.version != _fileFormatVersion3) {
      throw const RedbFormatException(
        RedbErrorCode.unsupportedVersion,
        'unsupported redb file format version',
      );
    }

    final _Slot selected;
    if (twoPhaseCommit) {
      final primary = primaryBit == 0 ? slot0 : slot1;
      if (primary.version != _fileFormatVersion3) {
        throw const RedbFormatException(
          RedbErrorCode.unsupportedVersion,
          'unsupported redb file format version',
        );
      }
      if (!primary.checksumValid) {
        throw const RedbFormatException(
          RedbErrorCode.badChecksum,
          'primary commit slot checksum is invalid',
        );
      }
      selected = primary;
    } else {
      final primary = primaryBit == 0 ? slot0 : slot1;
      final secondary = primaryBit == 0 ? slot1 : slot0;
      final primaryUsable =
          primary.version == _fileFormatVersion3 && primary.checksumValid;
      final secondaryUsable =
          secondary.version == _fileFormatVersion3 && secondary.checksumValid;

      if (primaryUsable) {
        selected =
            secondaryUsable && secondary.transactionId > primary.transactionId
            ? secondary
            : primary;
      } else if (secondaryUsable) {
        selected = secondary;
      } else {
        throw const RedbFormatException(
          RedbErrorCode.badChecksum,
          'both commit slots are invalid',
        );
      }
    }

    final roots = <String, _BtreeHeader>{};
    final definitions = <String, RedbTableInfo>{};
    final userRoot = selected.userRoot;
    if (userRoot != null) {
      _collectEntries(
        bytes,
        pageSize,
        regionHeaderPages,
        regionMaxDataPages,
        numRegions,
        userRoot,
        (key, value) {
          final name = _decodeUtf8(key, 0);
          if (definitions.containsKey(name)) {
            throw const RedbFormatException(
              RedbErrorCode.badLayout,
              'duplicate table name in table tree',
            );
          }
          final parsed = _parseTableDefinition(name, value);
          definitions[name] = parsed.$1;
          final root = parsed.$2;
          if (root != null) {
            roots[name] = root;
          }
        },
      );
      if (definitions.length != userRoot.length) {
        throw const RedbFormatException(
          RedbErrorCode.badLayout,
          'table tree entry count does not match',
        );
      }
    }

    return RedbDatabase._(
      bytes,
      roots,
      pageSize: pageSize,
      regionHeaderPages: regionHeaderPages,
      regionMaxDataPages: regionMaxDataPages,
      fullRegions: fullRegions,
      trailingPages: trailingPages,
      usedSlot: selected.index,
      transactionId: selected.transactionId,
      tableDefinitions: definitions,
    );
  }

  /// Byte offset of a raw encoded `PageNumber`, validating the page bounds.
  /// Exposed for diagnostics and tests.
  int pageOffsetFor(int pageNumber) => _pageOffset(pageNumber);

  /// First byte of a page (`1` leaf, `2` branch), validating its bounds.
  int pageTypeFor(int pageNumber) => _readPage(pageNumber)[0];

  Map<String, String> readStringTable(String name) => readTable(name).rows;

  RedbTable readTable(String name) {
    final info = tableDefinitions[name];
    if (info == null) {
      throw const RedbFormatException(
        RedbErrorCode.missingTable,
        'table is not present',
      );
    }
    if (!info.isStringToString) {
      throw const RedbFormatException(
        RedbErrorCode.unsupportedTable,
        'table is not a variable-width &str -> &str table',
      );
    }

    final rows = <String, String>{};
    final root = _roots[name];
    if (root == null) {
      if (info.length != 0) {
        throw const RedbFormatException(
          RedbErrorCode.badLayout,
          'non-empty table has no root page',
        );
      }
      return RedbTable(name, rows);
    }
    if (root.length != info.length) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'table length does not match its root',
      );
    }

    _collectEntries(
      _bytes,
      pageSize,
      _regionHeaderPages,
      _regionMaxDataPages,
      _numRegions,
      root,
      (key, value) {
        rows[_decodeUtf8(key, 0)] = _decodeUtf8(value, 0);
      },
    );
    if (rows.length != info.length) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'table entry count does not match its length',
      );
    }
    return RedbTable(name, rows);
  }

  PortableSnapshot readPortableSnapshot() {
    final metaRows = readStringTable('snapshot_meta');
    final metaJson = metaRows['meta'];
    if (metaJson == null) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'snapshot metadata is missing',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(metaJson);
    } on FormatException {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'snapshot metadata is not valid JSON',
      );
    }
    if (decoded is! Map) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'snapshot metadata is not an object',
      );
    }
    final schemaVersion = decoded['schema_version'];
    if (schemaVersion is! int) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'snapshot schema version is missing',
      );
    }

    if (schemaVersion == 3) {
      return PortableSnapshot(
        schemaVersion: schemaVersion,
        metaJson: metaJson,
        entityDocs: readStringTable('entity_docs'),
        legacyJsonDocs: const <String, String>{},
        legacyTextDocs: const <String, String>{},
      );
    }
    if (schemaVersion == 2) {
      return PortableSnapshot(
        schemaVersion: schemaVersion,
        metaJson: metaJson,
        entityDocs: const <String, String>{},
        legacyJsonDocs: readStringTable('json_docs'),
        legacyTextDocs: readStringTable('text_docs'),
      );
    }
    throw const RedbFormatException(
      RedbErrorCode.unsupportedSnapshotSchema,
      'unsupported portable snapshot schema version',
    );
  }

  // --- paging -------------------------------------------------------------

  int _pageOffset(int pageNumber) {
    final order = (pageNumber >>> 59) & 0x1F;
    if (order > _maxMaxPageOrder) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'page order is too large',
      );
    }
    final index = pageNumber & (_maxPageIndex >> order);
    final region = (pageNumber >>> 20) & _maxPageIndex;
    if (region < 0 || region >= _numRegions) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'page region is outside the database',
      );
    }
    final pageBytes = pageSize * (1 << order);
    final offset =
        pageSize +
        region * _regionSize +
        _regionHeaderPages * pageSize +
        index * pageBytes;
    if (offset < pageSize || offset + pageBytes > _bytes.length) {
      throw const RedbFormatException(
        RedbErrorCode.truncated,
        'page lies outside the file',
      );
    }
    return offset;
  }

  Uint8List _readPage(int pageNumber) {
    final offset = _pageOffset(pageNumber);
    final order = (pageNumber >>> 59) & 0x1F;
    final pageBytes = pageSize * (1 << order);
    return Uint8List.sublistView(_bytes, offset, offset + pageBytes);
  }

  // --- btree walking ------------------------------------------------------

  static void _collectEntries(
    Uint8List bytes,
    int pageSize,
    int regionHeaderPages,
    int regionMaxDataPages,
    int numRegions,
    _BtreeHeader root,
    void Function(Uint8List key, Uint8List value) onEntry,
  ) {
    final reader = _PageReader(
      bytes,
      pageSize,
      regionHeaderPages,
      regionMaxDataPages,
      numRegions,
    );
    final stack = <_PageRef>[_PageRef(root.pageNumber, root.checksum)];
    final visited = <int>{};

    while (stack.isNotEmpty) {
      final ref = stack.removeLast();
      if (!visited.add(ref.pageNumber)) {
        throw const RedbFormatException(
          RedbErrorCode.badLayout,
          'cycle detected in btree',
        );
      }
      final page = reader.read(ref.pageNumber);
      final type = page[0];
      if (type == _pageTypeLeaf) {
        reader.collectLeaf(page, ref.checksum, onEntry);
      } else if (type == _pageTypeBranch) {
        final children = reader.parseBranch(page, ref.checksum);
        for (var i = children.length - 1; i >= 0; i--) {
          stack.add(children[i]);
        }
      } else {
        throw const RedbFormatException(
          RedbErrorCode.badLayout,
          'unknown btree page type',
        );
      }
    }
  }
}

// --- internals -------------------------------------------------------------

const int _dbHeaderSize = 320;
const int _godByteOffset = 9;
const int _slot0Offset = 64;
const int _slot1Offset = 192;
const int _slotChecksumOffset = 112;
const int _fileFormatVersion3 = 3;
const int _pageTypeLeaf = 1;
const int _pageTypeBranch = 2;
const int _tableTypeNormal = 3;
const int _typeInternal = 1;
const int _maxPageIndex = 0xFFFFF;
const int _maxRegions = 0x100000;
const int _maxMaxPageOrder = 20;
const List<int> _magic = <int>[
  0x72,
  0x65,
  0x64,
  0x62,
  0x1A,
  0x0A,
  0xA9,
  0x0D,
  0x0A,
];

bool _isPowerOfTwo(int value) => value > 0 && (value & (value - 1)) == 0;

int _u16(Uint8List data, int offset) => data[offset] | (data[offset + 1] << 8);

int _u32(Uint8List data, int offset) =>
    data[offset] |
    (data[offset + 1] << 8) |
    (data[offset + 2] << 16) |
    (data[offset + 3] << 24);

int _u64(Uint8List data, int offset) =>
    _u32(data, offset) | (_u32(data, offset + 4) << 32);

Uint8List _readChecksum(Uint8List data, int offset) {
  if (offset < 0 || offset + 16 > data.length) {
    throw const RedbFormatException(
      RedbErrorCode.badLayout,
      'truncated checksum',
    );
  }
  return Uint8List.sublistView(data, offset, offset + 16);
}

class _BtreeHeader {
  final int pageNumber;
  final Uint8List checksum;
  final int length;

  const _BtreeHeader(this.pageNumber, this.checksum, this.length);
}

class _PageRef {
  final int pageNumber;
  final Uint8List checksum;

  const _PageRef(this.pageNumber, this.checksum);
}

class _Slot {
  final int index;
  final int version;
  final int transactionId;
  final _BtreeHeader? userRoot;
  final bool checksumValid;

  const _Slot({
    required this.index,
    required this.version,
    required this.transactionId,
    required this.userRoot,
    required this.checksumValid,
  });
}

_Slot _parseSlot(Uint8List bytes, int index, int base) {
  final version = bytes[base];
  final hasUserRoot = bytes[base + 1] != 0;
  final transactionId = _u64(bytes, base + 104);
  final expected = _readChecksum(bytes, base + _slotChecksumOffset);
  final actual = xxh3_128(
    Uint8List.sublistView(bytes, base, base + _slotChecksumOffset),
  );
  final checksumValid = xxh3_128Matches(expected, actual);

  final userRoot = hasUserRoot
      ? _BtreeHeader(
          _u64(bytes, base + 8),
          _readChecksum(bytes, base + 8 + 8),
          _u64(bytes, base + 8 + 24),
        )
      : null;

  return _Slot(
    index: index,
    version: version,
    transactionId: transactionId,
    userRoot: userRoot,
    checksumValid: checksumValid,
  );
}

(RedbTableInfo, _BtreeHeader?) _parseTableDefinition(
  String name,
  Uint8List data,
) {
  var offset = 0;

  void require(int count) {
    if (count < 0 || offset + count > data.length) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'truncated table definition',
      );
    }
  }

  require(1);
  final tableType = data[offset];
  offset += 1;
  if (tableType != _tableTypeNormal && tableType != 4) {
    throw const RedbFormatException(
      RedbErrorCode.badLayout,
      'unknown table type',
    );
  }

  require(8);
  final length = _u64(data, offset);
  offset += 8;

  require(1);
  final hasRoot = data[offset] != 0;
  offset += 1;
  int? rootPage;
  _BtreeHeader? rootHeader;
  require(32);
  if (hasRoot) {
    rootPage = _u64(data, offset);
    rootHeader = _BtreeHeader(
      rootPage,
      _readChecksum(data, offset + 8),
      _u64(data, offset + 24),
    );
  }
  offset += 32;

  require(1);
  final hasFixedKey = data[offset] != 0;
  offset += 1;
  require(4);
  final fixedKeySize = hasFixedKey ? _u32(data, offset) : null;
  offset += 4;

  require(1);
  final hasFixedValue = data[offset] != 0;
  offset += 1;
  require(4);
  final fixedValueSize = hasFixedValue ? _u32(data, offset) : null;
  offset += 4;

  require(4);
  final keyAlignment = _u32(data, offset);
  offset += 4;
  require(4);
  final valueAlignment = _u32(data, offset);
  offset += 4;

  require(4);
  final keyTypeLength = _u32(data, offset);
  offset += 4;
  require(keyTypeLength);
  if (keyTypeLength == 0) {
    throw const RedbFormatException(
      RedbErrorCode.badLayout,
      'empty key type name',
    );
  }
  final keyType = _parseTypeName(
    Uint8List.sublistView(data, offset, offset + keyTypeLength),
  );
  offset += keyTypeLength;

  require(1);
  final valueType = _parseTypeName(
    Uint8List.sublistView(data, offset, data.length),
  );

  return (
    RedbTableInfo(
      name: name,
      tableType: tableType,
      length: length,
      rootPage: rootPage,
      fixedKeySize: fixedKeySize,
      fixedValueSize: fixedValueSize,
      keyAlignment: keyAlignment,
      valueAlignment: valueAlignment,
      keyTypeClassification: keyType.$1,
      keyTypeName: keyType.$2,
      valueTypeClassification: valueType.$1,
      valueTypeName: valueType.$2,
    ),
    rootHeader,
  );
}

(int, String) _parseTypeName(Uint8List data) {
  if (data.isEmpty) {
    throw const RedbFormatException(RedbErrorCode.badLayout, 'empty type name');
  }
  final classification = data[0];
  if (classification < 1 || classification > 4) {
    throw const RedbFormatException(
      RedbErrorCode.badLayout,
      'unknown type classification',
    );
  }
  return (classification, _decodeUtf8(data, 1));
}

String _decodeUtf8(Uint8List data, int offset) {
  try {
    return utf8.decode(Uint8List.sublistView(data, offset));
  } on FormatException {
    throw const RedbFormatException(
      RedbErrorCode.badLayout,
      'invalid UTF-8 in table data',
    );
  }
}

class _PageReader {
  final Uint8List bytes;
  final int pageSize;
  final int regionHeaderPages;
  final int regionMaxDataPages;
  final int regionSize;
  final int numRegions;

  _PageReader(
    this.bytes,
    this.pageSize,
    this.regionHeaderPages,
    this.regionMaxDataPages,
    this.numRegions,
  ) : regionSize = (regionHeaderPages + regionMaxDataPages) * pageSize;

  Uint8List read(int pageNumber) {
    final order = (pageNumber >>> 59) & 0x1F;
    if (order > _maxMaxPageOrder) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'page order is too large',
      );
    }
    final index = pageNumber & (_maxPageIndex >> order);
    final region = (pageNumber >>> 20) & _maxPageIndex;
    if (region < 0 || region >= numRegions) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'page region is outside the database',
      );
    }
    final pageBytes = pageSize * (1 << order);
    final offset =
        pageSize +
        region * regionSize +
        regionHeaderPages * pageSize +
        index * pageBytes;
    if (offset < pageSize || offset + pageBytes > bytes.length) {
      throw const RedbFormatException(
        RedbErrorCode.truncated,
        'page lies outside the file',
      );
    }
    return Uint8List.sublistView(bytes, offset, offset + pageBytes);
  }

  void collectLeaf(
    Uint8List page,
    Uint8List expectedChecksum,
    void Function(Uint8List key, Uint8List value) onEntry,
  ) {
    final count = _u16(page, 2);
    if (count == 0) {
      throw const RedbFormatException(
        RedbErrorCode.badChecksum,
        'leaf page has no entries',
      );
    }
    final keySectionStart = 4 + 8 * count;
    if (keySectionStart > page.length) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'leaf page is too small',
      );
    }

    final keyEnds = List<int>.filled(count, 0);
    var previous = keySectionStart;
    for (var i = 0; i < count; i++) {
      final end = _u32(page, 4 + 4 * i);
      if (end < previous || end > page.length) {
        throw const RedbFormatException(
          RedbErrorCode.badLayout,
          'invalid leaf key offset',
        );
      }
      keyEnds[i] = end;
      previous = end;
    }

    final valueEnds = List<int>.filled(count, 0);
    previous = keyEnds[count - 1];
    for (var i = 0; i < count; i++) {
      final end = _u32(page, 4 + 4 * count + 4 * i);
      if (end < previous || end > page.length) {
        throw const RedbFormatException(
          RedbErrorCode.badLayout,
          'invalid leaf value offset',
        );
      }
      valueEnds[i] = end;
      previous = end;
    }

    final checksumEnd = valueEnds[count - 1];
    if (!xxh3_128Matches(
      expectedChecksum,
      xxh3_128(Uint8List.sublistView(page, 0, checksumEnd)),
    )) {
      throw const RedbFormatException(
        RedbErrorCode.badChecksum,
        'leaf page checksum mismatch',
      );
    }

    for (var i = 0; i < count; i++) {
      final keyStart = i == 0 ? keySectionStart : keyEnds[i - 1];
      final valueStart = i == 0 ? keyEnds[count - 1] : valueEnds[i - 1];
      onEntry(
        Uint8List.sublistView(page, keyStart, keyEnds[i]),
        Uint8List.sublistView(page, valueStart, valueEnds[i]),
      );
    }
  }

  List<_PageRef> parseBranch(Uint8List page, Uint8List expectedChecksum) {
    final count = _u16(page, 2);
    if (count == 0) {
      throw const RedbFormatException(
        RedbErrorCode.badChecksum,
        'branch page has no keys',
      );
    }
    final children = count + 1;
    final keySectionStart = 8 + 24 * children + 4 * count;
    if (keySectionStart > page.length) {
      throw const RedbFormatException(
        RedbErrorCode.badLayout,
        'branch page is too small',
      );
    }

    var previous = keySectionStart;
    for (var i = 0; i < count; i++) {
      final end = _u32(page, 8 + 24 * children + 4 * i);
      if (end < previous || end > page.length) {
        throw const RedbFormatException(
          RedbErrorCode.badLayout,
          'invalid branch key offset',
        );
      }
      previous = end;
    }
    final checksumEnd = previous;

    if (!xxh3_128Matches(
      expectedChecksum,
      xxh3_128(Uint8List.sublistView(page, 0, checksumEnd)),
    )) {
      throw const RedbFormatException(
        RedbErrorCode.badChecksum,
        'branch page checksum mismatch',
      );
    }

    final result = <_PageRef>[];
    for (var i = 0; i < children; i++) {
      final checksum = Uint8List.sublistView(
        page,
        8 + 16 * i,
        8 + 16 * (i + 1),
      );
      final childPage = _u64(page, 8 + 16 * children + 8 * i);
      result.add(_PageRef(childPage, checksum));
    }
    return result;
  }
}
