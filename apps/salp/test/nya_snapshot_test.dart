import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';
import 'package:salp/core/nya/nya_snapshot.dart';

const int _maxInputBytes = 64 * 1024 * 1024;
const int _maxSnapshotBytes = 50 * 1024 * 1024;

const String _katPassword = 'correct horse battery staple';
const String _katPlaintext = 'NyaTerm P1 KAT plaintext';

// Fixed v2 NYASNAP vector. The Argon2id key was derived with Node 26
// `crypto.argon2Sync` (which matches the RFC 9106 Argon2id vector) and the
// AES-256-GCM tag was produced with Node's aes-256-gcm: salt 00..0f, nonce
// 10..1b, AAD = the 50-byte header.
const String _katV2Hex =
    '4e5941534e4150000201004c00000200000001000000'
    '000102030405060708090a0b0c0d0e0f101112131415161718191a1b'
    '674cf462b65ed4d9fb3e4b37173b3101dae31d850e8c3b44836e09634f56ca60'
    '93c044f299e690f1';

// Fixed legacy vectors: nonce 10..1b, SHA-256(prefix || password), no AAD.
const String _katLegacyNyaTermHex =
    '101112131415161718191a1b'
    '4eeecc45ef3ca0447f025ca0221df4d71eacfc63f98006a6d2d07e9ad72c39'
    '1501350ac3e5880040';
const String _katLegacyDragonflyHex =
    '101112131415161718191a1b'
    '4f6062a8a6bb7104cc1bbd3eaaed32233115c84252cf556d4cf658e8039f0d04'
    '38346a6b803b2999';

Uint8List _fixture(String name) =>
    File('test/fixtures/nya/$name').readAsBytesSync();

Uint8List _hex(String value) {
  final bytes = Uint8List(value.length ~/ 2);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(value.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}

Uint8List _pattern(int length, [int seed = 11]) => Uint8List.fromList(
  List<int>.generate(length, (i) => (i * 37 + seed) & 0xFF),
);

Matcher _throwsCode(NyaDecodeErrorCode code) =>
    throwsA(isA<NyaDecodeException>().having((e) => e.code, 'code', code));

Uint8List _argon2Key(
  String password,
  Uint8List salt, {
  int memory = 19456,
  int iterations = 2,
  int lanes = 1,
}) {
  final generator = Argon2BytesGenerator()
    ..init(
      Argon2Parameters(
        Argon2Parameters.ARGON2_id,
        salt,
        desiredKeyLength: 32,
        memory: memory,
        iterations: iterations,
        lanes: lanes,
        version: Argon2Parameters.ARGON2_VERSION_13,
      ),
    );
  return generator.process(Uint8List.fromList(utf8.encode(password.trim())));
}

Uint8List _gcmEncrypt(
  Uint8List key,
  Uint8List nonce,
  Uint8List aad,
  Uint8List plaintext,
) {
  final cipher = GCMBlockCipher(AESEngine())
    ..init(true, AEADParameters(KeyParameter(key), 128, nonce, aad));
  return cipher.process(plaintext);
}

Uint8List _v2Envelope(
  Uint8List plaintext,
  String password, {
  Uint8List? salt,
  Uint8List? nonce,
  int memory = 19456,
  int iterations = 2,
  int lanes = 1,
  int version = 2,
  int kdf = 1,
}) {
  salt ??= Uint8List.fromList(List<int>.generate(16, (i) => i));
  nonce ??= Uint8List.fromList(List<int>.generate(12, (i) => 0x10 + i));
  final header = Uint8List(50);
  header.setAll(0, ascii.encode('NYASNAP\u0000'));
  header[8] = version;
  header[9] = kdf;
  ByteData.sublistView(header).setUint32(10, memory, Endian.little);
  ByteData.sublistView(header).setUint32(14, iterations, Endian.little);
  ByteData.sublistView(header).setUint32(18, lanes, Endian.little);
  header.setAll(22, salt);
  header.setAll(38, nonce);
  final key = _argon2Key(
    password,
    salt,
    memory: memory,
    iterations: iterations,
    lanes: lanes,
  );
  try {
    return Uint8List.fromList([
      ...header,
      ..._gcmEncrypt(key, nonce, header, plaintext),
    ]);
  } finally {
    key.fillRange(0, key.length, 0);
  }
}

Uint8List _legacyEnvelope(
  Uint8List plaintext,
  String password,
  String prefix, {
  Uint8List? nonce,
}) {
  nonce ??= Uint8List.fromList(List<int>.generate(12, (i) => 0x10 + i));
  final key = SHA256Digest().process(
    Uint8List.fromList([
      ...utf8.encode(prefix),
      ...utf8.encode(password.trim()),
    ]),
  );
  try {
    return Uint8List.fromList([
      ...nonce,
      ..._gcmEncrypt(key, nonce, Uint8List(0), plaintext),
    ]);
  } finally {
    key.fillRange(0, key.length, 0);
  }
}

String get _manifestJson =>
    '{"format":"nyaterm-portable-snapshot-zip","version":1,'
    '"payload":"snapshot.redb"}';

Uint8List _zip(
  Map<String, Uint8List> files, {
  Map<String, int> declaredSizes = const <String, int>{},
  bool store = false,
}) {
  final archive = Archive();
  for (final entry in files.entries) {
    final declared = declaredSizes[entry.key] ?? entry.value.length;
    final file = store
        ? ArchiveFile.noCompress(entry.key, declared, entry.value)
        : ArchiveFile(entry.key, declared, entry.value);
    archive.addFile(file);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

Uint8List _zipWithPayload(
  Uint8List payload, {
  Map<String, Uint8List> extra = const <String, Uint8List>{},
  Map<String, int> declaredSizes = const <String, int>{},
  bool store = false,
}) => _zip(
  <String, Uint8List>{
    'manifest.json': Uint8List.fromList(utf8.encode(_manifestJson)),
    'snapshot.redb': payload,
    ...extra,
  },
  declaredSizes: declaredSizes,
  store: store,
);

/// Overrides the `snapshot.redb` uncompressed size in the ZIP central
/// directory, modelling an archive whose declared size lies about its payload.
Uint8List _withDeclaredSnapshotSize(Uint8List zip, int declaredSize) {
  final bytes = Uint8List.fromList(zip);
  final data = ByteData.sublistView(bytes);
  for (var offset = 0; offset + 46 <= bytes.length; offset++) {
    if (data.getUint32(offset, Endian.little) != 0x02014B50) continue;
    final nameLength = data.getUint16(offset + 28, Endian.little);
    final name = utf8.decode(
      Uint8List.sublistView(bytes, offset + 46, offset + 46 + nameLength),
    );
    if (name == 'snapshot.redb') {
      data.setUint32(offset + 24, declaredSize, Endian.little);
      return bytes;
    }
  }
  fail('snapshot.redb central directory entry not found');
}

void main() {
  group('known-answer vectors', () {
    test('v2 NYASNAP Argon2id + AES-256-GCM with header AAD', () {
      final decrypted = decryptNyaPayload(_hex(_katV2Hex), _katPassword);
      try {
        expect(decrypted.format, NyaContainerFormat.nyaSnapV2);
        expect(utf8.decode(decrypted.bytes), _katPlaintext);
      } finally {
        decrypted.clear();
      }
    });

    test('legacy NyaTerm SHA-256 prefix', () {
      final decrypted = decryptNyaPayload(
        _hex(_katLegacyNyaTermHex),
        _katPassword,
      );
      try {
        expect(decrypted.format, NyaContainerFormat.legacyNyaTerm);
        expect(utf8.decode(decrypted.bytes), _katPlaintext);
      } finally {
        decrypted.clear();
      }
    });

    test('legacy Dragonfly SHA-256 prefix', () {
      final decrypted = decryptNyaPayload(
        _hex(_katLegacyDragonflyHex),
        _katPassword,
      );
      try {
        expect(decrypted.format, NyaContainerFormat.legacyDragonfly);
        expect(utf8.decode(decrypted.bytes), _katPlaintext);
      } finally {
        decrypted.clear();
      }
    });

    test(
      'a decrypted non-container payload is rejected without leaking it',
      () {
        try {
          decodeNyaPortableSnapshot(_hex(_katV2Hex), _katPassword);
          fail('expected decode to fail');
        } on NyaDecodeException catch (error) {
          expect(error.code, NyaDecodeErrorCode.unsupportedFormat);
          expect(error.toString(), isNot(contains(_katPassword)));
          expect(error.toString(), isNot(contains(_katPlaintext)));
        }
      },
    );
  });

  group('v2 envelope behaviour', () {
    test('decrypts a synthetic portable_v3.redb snapshot', () {
      final envelope = _v2Envelope(_fixture('portable_v3.redb'), 'v2-pass');
      final decoded = decodeNyaPortableSnapshot(envelope, 'v2-pass');
      expect(decoded.format, NyaContainerFormat.nyaSnapV2);
      expect(decoded.snapshot.schemaVersion, 3);
      expect(decoded.snapshot.entityDocs.length, 17);
      expect(decoded.manifestJson, isNull);
    });

    test('decrypts a v2 envelope whose plaintext is a ZIP container', () {
      final zip = _zipWithPayload(_fixture('portable_v3.redb'));
      final decoded = decodeNyaPortableSnapshot(
        _v2Envelope(zip, 'v2-zip-pass'),
        'v2-zip-pass',
      );
      expect(decoded.format, NyaContainerFormat.nyaSnapV2);
      expect(decoded.manifestJson, _manifestJson);
      expect(decoded.snapshot.entityDocs.length, 17);
    });

    test('trims the outer password like NyaTerm', () {
      final envelope = _v2Envelope(_fixture('portable_v3.redb'), 'trimmed');
      for (final password in <String>['trimmed', '  trimmed\t', '\ttrimmed ']) {
        final decoded = decodeNyaPortableSnapshot(envelope, password);
        expect(decoded.snapshot.schemaVersion, 3);
      }
    });

    test('an empty or whitespace-only password is rejected', () {
      final envelope = _v2Envelope(_fixture('portable_v3.redb'), 'v2-pass');
      for (final password in <String>['', '   ', '\t\n']) {
        expect(
          () => decodeNyaPortableSnapshot(envelope, password),
          _throwsCode(NyaDecodeErrorCode.missingPassword),
        );
      }
    });

    test('wrong password fails authentication without leaking secrets', () {
      final envelope = _v2Envelope(_fixture('portable_v3.redb'), 'right-pass');
      try {
        decodeNyaPortableSnapshot(envelope, 'wrong-pass');
        fail('expected authentication failure');
      } on NyaDecodeException catch (error) {
        expect(error.code, NyaDecodeErrorCode.authenticationFailed);
        expect(error.toString(), isNot(contains('right-pass')));
        expect(error.toString(), isNot(contains('wrong-pass')));
      }
    });

    test('tampered tag, ciphertext and AAD fail authentication', () {
      final envelope = _v2Envelope(_fixture('portable_v3.redb'), 'v2-pass');

      final badTag = Uint8List.fromList(envelope);
      badTag[badTag.length - 1] ^= 0xFF;
      expect(
        () => decodeNyaPortableSnapshot(badTag, 'v2-pass'),
        _throwsCode(NyaDecodeErrorCode.authenticationFailed),
      );

      final badCiphertext = Uint8List.fromList(envelope);
      badCiphertext[60] ^= 0x01;
      expect(
        () => decodeNyaPortableSnapshot(badCiphertext, 'v2-pass'),
        _throwsCode(NyaDecodeErrorCode.authenticationFailed),
      );

      final badAad = Uint8List.fromList(envelope);
      badAad[22] ^= 0x01; // salt is covered by the header AAD
      expect(
        () => decodeNyaPortableSnapshot(badAad, 'v2-pass'),
        _throwsCode(NyaDecodeErrorCode.authenticationFailed),
      );
    });

    test('unsupported version and KDF parameters are rejected', () {
      final envelope = _v2Envelope(_fixture('portable_v3.redb'), 'v2-pass');

      final badVersion = Uint8List.fromList(envelope);
      badVersion[8] = 3;
      expect(
        () => decodeNyaPortableSnapshot(badVersion, 'v2-pass'),
        _throwsCode(NyaDecodeErrorCode.unsupportedVersion),
      );

      for (final mutate in <void Function(Uint8List)>[
        (bytes) => bytes[9] = 2,
        (bytes) =>
            ByteData.sublistView(bytes).setUint32(10, 19457, Endian.little),
        (bytes) => ByteData.sublistView(bytes).setUint32(14, 3, Endian.little),
        (bytes) => ByteData.sublistView(bytes).setUint32(18, 2, Endian.little),
      ]) {
        final bad = Uint8List.fromList(envelope);
        mutate(bad);
        expect(
          () => decodeNyaPortableSnapshot(bad, 'v2-pass'),
          _throwsCode(NyaDecodeErrorCode.unsupportedParameters),
        );
      }
    });

    test('truncated header and ciphertext are rejected', () {
      final envelope = _v2Envelope(_fixture('portable_v3.redb'), 'v2-pass');
      expect(
        () => decodeNyaPortableSnapshot(
          Uint8List.sublistView(envelope, 0, 65),
          'v2-pass',
        ),
        _throwsCode(NyaDecodeErrorCode.truncated),
      );
      expect(
        () => decodeNyaPortableSnapshot(
          Uint8List.sublistView(envelope, 0, 10),
          'v2-pass',
        ),
        _throwsCode(NyaDecodeErrorCode.truncated),
      );
    });
  });

  group('legacy envelope behaviour', () {
    const prefixes = <String, NyaContainerFormat>{
      'nyaterm-cloud-snapshot-v1:': NyaContainerFormat.legacyNyaTerm,
      'dragonfly-cloud-snapshot-v1:': NyaContainerFormat.legacyDragonfly,
    };

    for (final entry in prefixes.entries) {
      test('decrypts ${entry.value.name} synthetic snapshot', () {
        final envelope = _legacyEnvelope(
          _fixture('portable_v2.redb'),
          'legacy-pass',
          entry.key,
        );
        final decoded = decodeNyaPortableSnapshot(envelope, 'legacy-pass');
        expect(decoded.format, entry.value);
        expect(decoded.snapshot.schemaVersion, 2);
        expect(decoded.snapshot.legacyJsonDocs['sessions'], isNotNull);
      });

      test('wrong password and tamper fail ${entry.value.name}', () {
        final envelope = _legacyEnvelope(
          _fixture('portable_v2.redb'),
          'legacy-pass',
          entry.key,
        );
        expect(
          () => decodeNyaPortableSnapshot(envelope, 'bad-pass'),
          _throwsCode(NyaDecodeErrorCode.authenticationFailed),
        );
        final tampered = Uint8List.fromList(envelope);
        tampered[tampered.length - 1] ^= 0xFF;
        expect(
          () => decodeNyaPortableSnapshot(tampered, 'legacy-pass'),
          _throwsCode(NyaDecodeErrorCode.authenticationFailed),
        );
      });
    }

    test('a short legacy-looking file is truncated', () {
      expect(
        () => decodeNyaPortableSnapshot(_pattern(27), 'secret'),
        _throwsCode(NyaDecodeErrorCode.truncated),
      );
    });

    test('legacy headers require a password', () {
      final envelope = _legacyEnvelope(
        _fixture('portable_v2.redb'),
        'legacy-pass',
        'nyaterm-cloud-snapshot-v1:',
      );
      expect(
        () => decodeNyaPortableSnapshot(envelope, ' '),
        _throwsCode(NyaDecodeErrorCode.missingPassword),
      );
    });
  });

  group('plain containers', () {
    test('raw redb is decoded without a password', () {
      for (final password in <String>['', 'ignored']) {
        final decoded = decodeNyaPortableSnapshot(
          _fixture('portable_v3.redb'),
          password,
        );
        expect(decoded.format, NyaContainerFormat.rawRedb);
        expect(decoded.snapshot.schemaVersion, 3);
        expect(decoded.snapshot.entityDocs.length, 17);
      }
    });

    test('decryptNyaPayload only accepts encrypted envelopes', () {
      for (final bytes in <Uint8List>[
        _fixture('portable_v3.redb'),
        _zipWithPayload(_fixture('portable_v3.redb')),
      ]) {
        expect(
          () => decryptNyaPayload(bytes, 'ignored'),
          _throwsCode(NyaDecodeErrorCode.unsupportedFormat),
        );
      }
    });

    test('plain ZIP deflate and stored snapshots are decoded', () {
      for (final store in <bool>[false, true]) {
        final zip = _zipWithPayload(_fixture('portable_v3.redb'), store: store);
        final decoded = decodeNyaPortableSnapshot(zip, '');
        expect(decoded.format, NyaContainerFormat.plainZip);
        expect(decoded.manifestJson, _manifestJson);
        expect(decoded.snapshot.entityDocs.length, 17);
      }
    });

    test('missing manifest or snapshot is rejected', () {
      final noManifest = _zip(<String, Uint8List>{
        'snapshot.redb': _fixture('portable_v3.redb'),
      });
      expect(
        () => decodeNyaPortableSnapshot(noManifest, ''),
        _throwsCode(NyaDecodeErrorCode.invalidZip),
      );

      final noSnapshot = _zip(<String, Uint8List>{
        'manifest.json': Uint8List.fromList(utf8.encode(_manifestJson)),
      });
      expect(
        () => decodeNyaPortableSnapshot(noSnapshot, ''),
        _throwsCode(NyaDecodeErrorCode.invalidZip),
      );
    });

    test('an invalid manifest is rejected', () {
      final zip = _zip(<String, Uint8List>{
        'manifest.json': Uint8List.fromList(utf8.encode('{"format":"other"}')),
        'snapshot.redb': _fixture('portable_v3.redb'),
      });
      expect(
        () => decodeNyaPortableSnapshot(zip, ''),
        _throwsCode(NyaDecodeErrorCode.invalidZip),
      );
    });

    test('a nested path does not satisfy the payload name', () {
      final zip = _zip(<String, Uint8List>{
        'manifest.json': Uint8List.fromList(utf8.encode(_manifestJson)),
        'dir/snapshot.redb': _fixture('portable_v3.redb'),
      });
      expect(
        () => decodeNyaPortableSnapshot(zip, ''),
        _throwsCode(NyaDecodeErrorCode.invalidZip),
      );
    });

    test('path traversal and absolute entry names are rejected', () {
      for (final name in <String>[
        '../evil',
        'dir/../../evil',
        '/etc/passwd',
        'C:/windows/evil',
        '..\\evil',
      ]) {
        final zip = _zipWithPayload(
          _fixture('portable_v3.redb'),
          extra: <String, Uint8List>{
            name: Uint8List.fromList(utf8.encode('not used')),
          },
        );
        expect(
          () => decodeNyaPortableSnapshot(zip, ''),
          _throwsCode(NyaDecodeErrorCode.unsafeZipPath),
          reason: name,
        );
      }
    });
  });

  group('size limits', () {
    test('outer input over 64 MiB is rejected before parsing', () {
      expect(
        () => decodeNyaPortableSnapshot(Uint8List(_maxInputBytes + 1), ''),
        _throwsCode(NyaDecodeErrorCode.inputTooLarge),
      );
    });

    test('a declared size that disagrees with the payload is rejected', () {
      // The central directory claims 1024 bytes but the entry really holds the
      // 1 MiB fixture. The reader must measure the inflated output instead of
      // trusting the header.
      final zip = _withDeclaredSnapshotSize(
        _zipWithPayload(_fixture('portable_v3.redb')),
        1024,
      );
      expect(
        () => decodeNyaPortableSnapshot(zip, ''),
        _throwsCode(NyaDecodeErrorCode.invalidZip),
      );
    });

    test('a snapshot.redb entry declared over 50 MiB is rejected', () {
      final zip = _zipWithPayload(
        _pattern(1024),
        declaredSizes: <String, int>{'snapshot.redb': _maxSnapshotBytes + 1},
      );
      expect(
        () => decodeNyaPortableSnapshot(zip, ''),
        _throwsCode(NyaDecodeErrorCode.inputTooLarge),
      );
    });

    test('inflated output that exceeds the entry limit is cut off', () {
      // Declared size is inside the 1 MiB manifest limit, but the deflate
      // stream really expands to 2 MiB. The reader must stop at the limit
      // instead of trusting the header or growing without bound.
      final bomb = Uint8List(2 * 1024 * 1024);
      final zip = _zip(
        <String, Uint8List>{
          'manifest.json': bomb,
          'snapshot.redb': _fixture('portable_v3.redb'),
        },
        declaredSizes: <String, int>{'manifest.json': 512 * 1024},
      );
      expect(
        () => decodeNyaPortableSnapshot(zip, ''),
        _throwsCode(NyaDecodeErrorCode.inputTooLarge),
      );
    });

    test('a ZIP whose declared total exceeds 64 MiB is rejected', () {
      final zip = _zipWithPayload(
        _fixture('portable_v3.redb'),
        extra: <String, Uint8List>{'padding.bin': _pattern(1024)},
        declaredSizes: <String, int>{
          'padding.bin': 60 * 1024 * 1024,
          'snapshot.redb': 10 * 1024 * 1024,
        },
      );
      expect(
        () => decodeNyaPortableSnapshot(zip, ''),
        _throwsCode(NyaDecodeErrorCode.inputTooLarge),
      );
    });
  });
}
