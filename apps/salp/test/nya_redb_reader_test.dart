import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/nya/redb_reader.dart';
import 'package:salp/core/nya/xxh3_128.dart';

Uint8List _fixture(String name) =>
    File('test/fixtures/nya/$name').readAsBytesSync();

String _canonicalHex(Uint8List littleEndian) => littleEndian.reversed
    .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
    .join();

Uint8List _pattern(int length) =>
    Uint8List.fromList(List<int>.generate(length, (i) => (i * 37 + 11) & 0xFF));

Matcher _throwsCode(RedbErrorCode code) =>
    throwsA(isA<RedbFormatException>().having((e) => e.code, 'code', code));

void main() {
  group('XXH3-128 (seed 0)', () {
    // Vectors produced by the system `xxh128sum` from xxHash.
    const vectors = <int, String>{
      0: '99aa06d3014798d86001c324468d497f',
      1: '885f487031a569684a4139caf4136257',
      2: '6949c57b72d09b06571a2ebb238829bb',
      3: 'd2f76a3b5388f28b505118c313121c0e',
      4: 'b89f1314ee265fbdad17cf6483bb4f31',
      8: 'acabfc73a36cbcfb2f685e863b34edb1',
      9: '428f8225bc32ed204d47bbb9821d4d08',
      16: '465d964535f22d7aaf8b52bc8abd84af',
      17: 'e0b749d9e42a6e14261ec05370486e62',
      32: '9c925523a19f36393744a5456b09b5e9',
      64: 'ed537e7017e31effda39cd24c80e650a',
      100: '742eb2f9ee1952a18a021348a142ef31',
      128: 'b0adb160b0d7e62efc7e5a4d38ed3773',
      129: 'ca19d202aba3e00afd5fb995ce889f09',
      200: '2b6ef094620d5a883d4c3b7e86bc6958',
      240: '60776a21568c1469e3382cc948003965',
      241: '8fe4da37d29ec7b9859dc8ab6dd85c7c',
      256: 'fd0449abda8617682998c04a18028d12',
      500: '98fdb50111ddef3361934600ec4c195d',
      1000: 'e6a06ffc409ddbe635b90186550dbb50',
      4096: '02f5e20636c8442195e9755b36d83075',
      10000: '9f99ce9c3f8ab0a9643d40c56cc7a033',
    };

    for (final entry in vectors.entries) {
      test('length ${entry.key}', () {
        expect(_canonicalHex(xxh3_128(_pattern(entry.key))), entry.value);
      });
    }

    test('"hello"', () {
      expect(
        _canonicalHex(xxh3_128(Uint8List.fromList(utf8.encode('hello')))),
        'b5e9c1ad071b3e7fc779cfaa5e523818',
      );
    });
  });

  group('redb reader: v3 portable snapshot', () {
    late RedbDatabase db;

    setUp(() {
      db = RedbDatabase.open(_fixture('portable_v3.redb'));
    });

    test('lists supported table definitions', () {
      expect(
        db.tableNames,
        containsAll(<String>['snapshot_meta', 'entity_docs']),
      );

      final entity = db.tableDefinitions['entity_docs']!;
      expect(entity.isStringToString, isTrue);
      expect(entity.fixedKeySize, isNull);
      expect(entity.fixedValueSize, isNull);
      expect(entity.keyTypeName, '&str');
      expect(entity.valueTypeName, '&str');

      final meta = db.tableDefinitions['snapshot_meta']!;
      expect(meta.isStringToString, isTrue);
      expect(meta.length, 1);
    });

    test('reads snapshot_meta/meta', () {
      final rows = db.readStringTable('snapshot_meta');
      final meta = jsonDecode(rows['meta']!) as Map<String, dynamic>;
      expect(meta['schema_version'], 3);
      expect(meta['snapshot_kind'], 'backup');
    });

    test('reads every entity_docs value through the branch root', () {
      // entity_docs is large enough that its root page is a branch.
      final entityInfo = db.tableDefinitions['entity_docs']!;
      final rootPage = entityInfo.rootPage!;
      final rootType = db.pageTypeFor(rootPage);
      expect(rootType, 2, reason: 'fixture must exercise branch traversal');

      final rows = db.readStringTable('entity_docs');
      expect(rows.length, entityInfo.length);
      expect(rows.length, 17);

      final sessions = jsonDecode(rows['sessions']!) as Map<String, dynamic>;
      expect((sessions['groups'] as List).isNotEmpty, isTrue);
      expect((sessions['connections'] as List).isNotEmpty, isTrue);

      final credentials =
          jsonDecode(rows['credentials']!) as Map<String, dynamic>;
      expect((credentials['credentials'] as List).isNotEmpty, isTrue);

      expect(jsonDecode(rows['master_key_token']!), 'fixture-not-a-real-token');
    });

    test('readPortableSnapshot exposes schema 3 entity documents', () {
      final snapshot = db.readPortableSnapshot();
      expect(snapshot.schemaVersion, 3);
      expect(snapshot.metaJson, contains('"schema_version":3'));
      expect(snapshot.entityDocs.length, 17);
      expect(snapshot.legacyJsonDocs, isEmpty);
      expect(snapshot.legacyTextDocs, isEmpty);
    });
  });

  group('redb reader: v2 legacy snapshot', () {
    test('reads json_docs and text_docs', () {
      final db = RedbDatabase.open(_fixture('portable_v2.redb'));
      final snapshot = db.readPortableSnapshot();
      expect(snapshot.schemaVersion, 2);
      expect(
        jsonDecode(snapshot.legacyJsonDocs['sessions']!),
        <String, dynamic>{'groups': <dynamic>[], 'connections': <dynamic>[]},
      );
      expect(snapshot.legacyJsonDocs['settings'], '{"theme":"fixture"}');
      expect(snapshot.legacyTextDocs['notes'], 'fixture note');
      expect(snapshot.legacyTextDocs['quick_commands'], 'echo fixture');
      expect(snapshot.entityDocs, isEmpty);
    });
  });

  group('redb reader: explicit rejection of unsupported tables', () {
    late RedbDatabase db;

    setUp(() {
      db = RedbDatabase.open(_fixture('mixed_tables.redb'));
    });

    test('reads ordinary &str -> &str tables', () {
      expect(db.readStringTable('str_str'), <String, String>{
        'k1': 'v1',
        'k2': 'v2',
      });
    });

    test('rejects fixed-width u64 value table', () {
      final info = db.tableDefinitions['str_u64_fixed']!;
      expect(info.isStringToString, isFalse);
      expect(info.fixedValueSize, 8);
      expect(
        () => db.readStringTable('str_u64_fixed'),
        _throwsCode(RedbErrorCode.unsupportedTable),
      );
    });

    test('rejects fixed-width u64 key table', () {
      final info = db.tableDefinitions['u64_fixed_str']!;
      expect(info.fixedKeySize, 8);
      expect(info.isStringToString, isFalse);
      expect(
        () => db.readStringTable('u64_fixed_str'),
        _throwsCode(RedbErrorCode.unsupportedTable),
      );
    });

    test('rejects multimap tables', () {
      final info = db.tableDefinitions['str_multimap']!;
      expect(info.tableType, 4);
      expect(info.isStringToString, isFalse);
      expect(
        () => db.readStringTable('str_multimap'),
        _throwsCode(RedbErrorCode.unsupportedTable),
      );
    });

    test('missing table is reported without leaking contents', () {
      expect(
        () => db.readStringTable('does_not_exist'),
        _throwsCode(RedbErrorCode.missingTable),
      );
    });
  });

  group('redb reader: corruption and truncation', () {
    late Uint8List bytes;

    setUp(() {
      bytes = _fixture('portable_v3.redb');
    });

    test('bad magic is rejected', () {
      final copy = Uint8List.fromList(bytes);
      copy[0] ^= 0xFF;
      expect(
        () => RedbDatabase.open(copy),
        _throwsCode(RedbErrorCode.badMagic),
      );
    });

    test('unsupported file format version is rejected', () {
      final copy = Uint8List.fromList(bytes);
      copy[64] = 2; // slot 0 version
      copy[192] = 2; // slot 1 version
      expect(
        () => RedbDatabase.open(copy),
        _throwsCode(RedbErrorCode.unsupportedVersion),
      );
    });

    test('invalid page geometry is rejected', () {
      final copy = Uint8List.fromList(bytes);
      ByteData.sublistView(copy).setUint32(12, 3000, Endian.little);
      expect(
        () => RedbDatabase.open(copy),
        _throwsCode(RedbErrorCode.badLayout),
      );

      final zeroRegions = Uint8List.fromList(bytes);
      ByteData.sublistView(zeroRegions).setUint32(20, 0, Endian.little);
      expect(
        () => RedbDatabase.open(zeroRegions),
        _throwsCode(RedbErrorCode.badLayout),
      );
    });

    test('truncated file is rejected', () {
      final truncated = Uint8List.sublistView(bytes, 0, bytes.length - 4096);
      expect(
        () => RedbDatabase.open(truncated),
        _throwsCode(RedbErrorCode.truncated),
      );
    });

    test(
      'page references outside the file or with a bad order are rejected',
      () {
        final db = RedbDatabase.open(bytes);
        expect(
          () => db.pageOffsetFor(0xFFFFF),
          _throwsCode(RedbErrorCode.truncated),
        );
        expect(
          () => db.pageOffsetFor(21 << 59),
          _throwsCode(RedbErrorCode.badLayout),
        );
      },
    );

    test('both corrupt slot checksums are rejected', () {
      final copy = Uint8List.fromList(bytes);
      copy[64 + 112] ^= 0xFF;
      copy[192 + 112] ^= 0xFF;
      expect(
        () => RedbDatabase.open(copy),
        _throwsCode(RedbErrorCode.badChecksum),
      );
    });

    test('corrupt primary slot is rejected when two-phase commit is set', () {
      // Fixture's god byte selects slot 1 as primary and sets TWO_PHASE_COMMIT.
      final copy = Uint8List.fromList(bytes);
      copy[192 + 112] ^= 0xFF;
      expect(
        () => RedbDatabase.open(copy),
        _throwsCode(RedbErrorCode.badChecksum),
      );
    });

    test('falls back to valid secondary when two-phase commit is not set', () {
      // The god byte is not checksummed; clearing TWO_PHASE_COMMIT models a
      // database written with redb's non-two-phase commit path.
      final copy = Uint8List.fromList(bytes);
      copy[9] &= ~4;
      copy[192 + 112] ^= 0xFF;
      final db = RedbDatabase.open(copy);
      expect(db.usedSlot, 0);
      expect(db.readStringTable('entity_docs').length, 17);
    });

    test('bad leaf checksum is rejected', () {
      final clean = RedbDatabase.open(bytes);
      final info = clean.tableDefinitions['snapshot_meta']!;
      final offset = clean.pageOffsetFor(info.rootPage!);
      final copy = Uint8List.fromList(bytes);
      copy[offset + 20] ^= 0xFF; // inside the single leaf's value region
      final db = RedbDatabase.open(copy);
      expect(
        () => db.readStringTable('snapshot_meta'),
        _throwsCode(RedbErrorCode.badChecksum),
      );
    });

    test('bad branch checksum is rejected', () {
      final clean = RedbDatabase.open(bytes);
      final info = clean.tableDefinitions['entity_docs']!;
      final offset = clean.pageOffsetFor(info.rootPage!);
      expect(clean.pageTypeFor(info.rootPage!), 2);
      final copy = Uint8List.fromList(bytes);
      copy[offset + 8] ^=
          0xFF; // first child checksum, covered by branch checksum
      final db = RedbDatabase.open(copy);
      expect(
        () => db.readStringTable('entity_docs'),
        _throwsCode(RedbErrorCode.badChecksum),
      );
    });
  });
}
