// Pure-Dart decoder for NyaTerm portable snapshots (`.nya`).
//
// Supports the encrypted v2 `NYASNAP\0` envelope, both legacy SHA-256 key
// domains, plaintext ZIP archives and bare redb payloads. The upstream
// reference is nyakang/nyaterm@8b96df3893f9d704b613866081d06dd0b96c6c3f.
//
// Everything here treats the input as hostile: sizes are bounded before
// allocation, ZIP entry names are checked for traversal, deflate output is
// capped while it is produced, and every failure maps to a fixed, non-sensitive
// error. Passwords, derived keys and decrypted payloads never enter errors or
// logs; byte buffers we own are cleared in `finally` where practical.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pointycastle/export.dart';

import 'redb_reader.dart';

/// Maximum accepted size of the file handed to [decodeNyaPortableSnapshot].
const int nyaMaxEnvelopeBytes = 64 * 1024 * 1024;

/// Upstream's per-entry cap for `snapshot.redb` (and for a bare redb payload).
const int nyaMaxSnapshotPayloadBytes = 50 * 1024 * 1024;

const int _maxManifestBytes = 1024 * 1024;

enum NyaContainerFormat {
  nyaSnapV2,
  legacyNyaTerm,
  legacyDragonfly,
  plainZip,
  rawRedb,
}

enum NyaDecodeErrorCode {
  inputTooLarge,
  missingPassword,
  unsupportedFormat,
  unsupportedVersion,
  unsupportedParameters,
  truncated,
  authenticationFailed,
  invalidZip,
  unsafeZipPath,
  corruptSnapshot,
}

const Map<NyaDecodeErrorCode, String> _messages = <NyaDecodeErrorCode, String>{
  NyaDecodeErrorCode.inputTooLarge:
      'NyaTerm snapshot exceeds the supported size limit',
  NyaDecodeErrorCode.missingPassword: 'NyaTerm snapshot password is required',
  NyaDecodeErrorCode.unsupportedFormat: 'Unsupported NyaTerm snapshot format',
  NyaDecodeErrorCode.unsupportedVersion: 'Unsupported NyaTerm snapshot version',
  NyaDecodeErrorCode.unsupportedParameters:
      'Unsupported NyaTerm snapshot encryption parameters',
  NyaDecodeErrorCode.truncated: 'NyaTerm snapshot is truncated',
  NyaDecodeErrorCode.authenticationFailed:
      'NyaTerm snapshot authentication failed',
  NyaDecodeErrorCode.invalidZip: 'NyaTerm snapshot ZIP container is invalid',
  NyaDecodeErrorCode.unsafeZipPath: 'NyaTerm snapshot ZIP entry path is unsafe',
  NyaDecodeErrorCode.corruptSnapshot: 'NyaTerm snapshot payload is corrupt',
};

/// Fixed, non-sensitive failure raised for any rejected `.nya` input.
class NyaDecodeException implements Exception {
  final NyaDecodeErrorCode code;
  final String message;

  const NyaDecodeException(this.code, this.message);

  @override
  String toString() => 'NyaDecodeException(${code.name}): $message';
}

Never _fail(NyaDecodeErrorCode code) =>
    throw NyaDecodeException(code, _messages[code]!);

/// Decrypted payload plus the envelope that produced it.
class NyaDecryptedPayload {
  NyaDecryptedPayload(this.format, this.bytes);

  final NyaContainerFormat format;
  final Uint8List bytes;

  /// Clears the decrypted bytes owned by this object.
  void clear() => bytes.fillRange(0, bytes.length, 0);
}

/// A fully decoded portable snapshot.
class NyaPortableSnapshot {
  const NyaPortableSnapshot({
    required this.format,
    required this.snapshot,
    this.manifestJson,
  });

  /// The outer container that was recognised.
  final NyaContainerFormat format;

  /// Decoded redb tables. Schema 3 uses `entity_docs`; schema 2 uses
  /// `json_docs`/`text_docs`.
  final PortableSnapshot snapshot;

  /// Raw `manifest.json` text when the container was a ZIP archive.
  final String? manifestJson;
}

/// Decrypts a v2 or legacy envelope and returns its plaintext bytes.
///
/// Call [NyaDecryptedPayload.clear] once the bytes are no longer needed.
/// Plaintext ZIP and bare redb inputs are rejected here; use
/// [decodeNyaPortableSnapshot] for those.
NyaDecryptedPayload decryptNyaPayload(Uint8List bytes, String password) {
  if (bytes.length > nyaMaxEnvelopeBytes) {
    _fail(NyaDecodeErrorCode.inputTooLarge);
  }
  if (_hasPrefix(bytes, _v2Magic)) {
    return _decryptV2(bytes, password);
  }
  if (_hasPrefix(bytes, _redbMagic) || _hasPrefix(bytes, _zipMagic)) {
    _fail(NyaDecodeErrorCode.unsupportedFormat);
  }
  return _decryptLegacy(bytes, password);
}

/// Recognises and decodes a NyaTerm portable snapshot.
///
/// Accepts the v2 `NYASNAP\0` envelope, the legacy
/// `nonce[12] || ciphertext+tag` envelope, a plaintext ZIP containing
/// `manifest.json` + `snapshot.redb`, or a bare redb payload. The password is
/// trimmed as NyaTerm does and is ignored for the two plaintext containers.
NyaPortableSnapshot decodeNyaPortableSnapshot(
  Uint8List bytes,
  String password,
) {
  if (bytes.length > nyaMaxEnvelopeBytes) {
    _fail(NyaDecodeErrorCode.inputTooLarge);
  }
  if (_hasPrefix(bytes, _redbMagic)) {
    return _parseRedb(bytes, NyaContainerFormat.rawRedb, null);
  }
  if (_hasPrefix(bytes, _zipMagic)) {
    return _decodeZip(bytes, NyaContainerFormat.plainZip);
  }

  final decrypted = decryptNyaPayload(bytes, password);
  try {
    return _decodePayload(decrypted.bytes, decrypted.format);
  } finally {
    decrypted.clear();
  }
}

NyaPortableSnapshot _decodePayload(
  Uint8List payload,
  NyaContainerFormat format,
) {
  if (_hasPrefix(payload, _redbMagic)) {
    return _parseRedb(payload, format, null);
  }
  if (_hasPrefix(payload, _zipMagic)) {
    return _decodeZip(payload, format);
  }
  _fail(NyaDecodeErrorCode.unsupportedFormat);
}

NyaPortableSnapshot _parseRedb(
  Uint8List payload,
  NyaContainerFormat format,
  String? manifestJson,
) {
  if (payload.length > nyaMaxSnapshotPayloadBytes) {
    _fail(NyaDecodeErrorCode.inputTooLarge);
  }
  try {
    return NyaPortableSnapshot(
      format: format,
      snapshot: RedbDatabase.open(payload).readPortableSnapshot(),
      manifestJson: manifestJson,
    );
  } on RedbFormatException {
    _fail(NyaDecodeErrorCode.corruptSnapshot);
  } on RangeError {
    _fail(NyaDecodeErrorCode.corruptSnapshot);
  } on ArgumentError {
    _fail(NyaDecodeErrorCode.corruptSnapshot);
  } on FormatException {
    _fail(NyaDecodeErrorCode.corruptSnapshot);
  }
}

NyaDecryptedPayload _decryptV2(Uint8List bytes, String password) {
  final passwordBytes = _passwordBytes(password);
  Uint8List? key;
  try {
    if (bytes.length < _v2HeaderBytes + _gcmTagBytes) {
      _fail(NyaDecodeErrorCode.truncated);
    }
    if (bytes[8] != _v2Version) {
      _fail(NyaDecodeErrorCode.unsupportedVersion);
    }
    if (bytes[9] != _v2Argon2Id ||
        _u32le(bytes, 10) != _v2MemoryKiB ||
        _u32le(bytes, 14) != _v2Iterations ||
        _u32le(bytes, 18) != _v2Lanes) {
      _fail(NyaDecodeErrorCode.unsupportedParameters);
    }

    final salt = Uint8List.fromList(Uint8List.sublistView(bytes, 22, 38));
    final nonce = Uint8List.sublistView(bytes, 38, 50);
    final header = Uint8List.sublistView(bytes, 0, _v2HeaderBytes);
    key = _argon2Key(passwordBytes, salt);
    final plaintext = _gcmDecrypt(
      key,
      nonce,
      header,
      Uint8List.sublistView(bytes, _v2HeaderBytes),
    );
    return NyaDecryptedPayload(NyaContainerFormat.nyaSnapV2, plaintext);
  } finally {
    passwordBytes.fillRange(0, passwordBytes.length, 0);
    key?.fillRange(0, key.length, 0);
  }
}

NyaDecryptedPayload _decryptLegacy(Uint8List bytes, String password) {
  final passwordBytes = _passwordBytes(password);
  try {
    if (bytes.length < 12 + _gcmTagBytes) {
      _fail(NyaDecodeErrorCode.truncated);
    }
    final nonce = Uint8List.sublistView(bytes, 0, 12);
    final ciphertext = Uint8List.sublistView(bytes, 12);

    for (var i = 0; i < _legacyPrefixes.length; i++) {
      final key = _legacyKey(_legacyPrefixes[i], passwordBytes);
      try {
        final plaintext = _gcmDecrypt(key, nonce, _emptyBytes, ciphertext);
        return NyaDecryptedPayload(_legacyFormats[i], plaintext);
      } on NyaDecodeException {
        // Try the other historical key domain.
      } finally {
        key.fillRange(0, key.length, 0);
      }
    }
    _fail(NyaDecodeErrorCode.authenticationFailed);
  } finally {
    passwordBytes.fillRange(0, passwordBytes.length, 0);
  }
}

Uint8List _passwordBytes(String password) {
  final trimmed = password.trim();
  if (trimmed.isEmpty) {
    _fail(NyaDecodeErrorCode.missingPassword);
  }
  return Uint8List.fromList(utf8.encode(trimmed));
}

Uint8List _argon2Key(Uint8List password, Uint8List salt) {
  final generator = Argon2BytesGenerator()
    ..init(
      Argon2Parameters(
        Argon2Parameters.ARGON2_id,
        salt,
        desiredKeyLength: 32,
        memory: _v2MemoryKiB,
        iterations: _v2Iterations,
        lanes: _v2Lanes,
        version: Argon2Parameters.ARGON2_VERSION_13,
      ),
    );
  return generator.process(password);
}

Uint8List _legacyKey(Uint8List prefix, Uint8List password) {
  final digest = SHA256Digest()
    ..update(prefix, 0, prefix.length)
    ..update(password, 0, password.length);
  final key = Uint8List(digest.digestSize);
  digest.doFinal(key, 0);
  return key;
}

Uint8List _gcmDecrypt(
  Uint8List key,
  Uint8List nonce,
  Uint8List aad,
  Uint8List ciphertext,
) {
  try {
    final cipher = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(key), 128, nonce, aad));
    return cipher.process(ciphertext);
  } catch (_) {
    // PointyCastle reports tag mismatches as InvalidCipherTextException, but a
    // malformed envelope can also reach its block primitives. Collapse both to
    // one non-sensitive failure instead of exposing library internals.
    _fail(NyaDecodeErrorCode.authenticationFailed);
  }
}

NyaPortableSnapshot _decodeZip(Uint8List bytes, NyaContainerFormat format) {
  final directory = _readZipDirectory(bytes);
  Uint8List? manifestBytes;
  Uint8List? snapshotBytes;
  try {
    ZipFileHeader? manifestHeader;
    ZipFileHeader? snapshotHeader;
    final names = <String>{};
    var declaredTotal = 0;

    for (final header in directory.fileHeaders) {
      final name = header.filename;
      if (_isUnsafeZipName(name)) {
        _fail(NyaDecodeErrorCode.unsafeZipPath);
      }
      if (!names.add(name)) {
        _fail(NyaDecodeErrorCode.invalidZip);
      }
      if ((header.generalPurposeBitFlag & 0x1) != 0) {
        _fail(NyaDecodeErrorCode.invalidZip);
      }
      final file = header.file;
      final size = header.uncompressedSize;
      if (file == null || size == null || size < 0) {
        _fail(NyaDecodeErrorCode.invalidZip);
      }
      declaredTotal += size;
      if (declaredTotal > nyaMaxEnvelopeBytes) {
        _fail(NyaDecodeErrorCode.inputTooLarge);
      }
      if (name == 'manifest.json') {
        if (size > _maxManifestBytes) {
          _fail(NyaDecodeErrorCode.inputTooLarge);
        }
        manifestHeader = header;
      } else if (name == 'snapshot.redb') {
        if (size == 0) {
          _fail(NyaDecodeErrorCode.invalidZip);
        }
        if (size > nyaMaxSnapshotPayloadBytes) {
          _fail(NyaDecodeErrorCode.inputTooLarge);
        }
        snapshotHeader = header;
      }
    }

    if (manifestHeader == null || snapshotHeader == null) {
      _fail(NyaDecodeErrorCode.invalidZip);
    }

    manifestBytes = _extractZipEntry(manifestHeader.file!, _maxManifestBytes);
    final String manifestJson;
    try {
      manifestJson = utf8.decode(manifestBytes);
    } on FormatException {
      _fail(NyaDecodeErrorCode.invalidZip);
    }
    _validateManifest(manifestJson);

    snapshotBytes = _extractZipEntry(
      snapshotHeader.file!,
      nyaMaxSnapshotPayloadBytes,
    );
    return _parseRedb(snapshotBytes, format, manifestJson);
  } finally {
    manifestBytes?.fillRange(0, manifestBytes.length, 0);
    snapshotBytes?.fillRange(0, snapshotBytes.length, 0);
  }
}

ZipDirectory _readZipDirectory(Uint8List bytes) {
  try {
    return ZipDirectory.read(InputStream(bytes));
  } catch (_) {
    _fail(NyaDecodeErrorCode.invalidZip);
  }
}

void _validateManifest(String manifestJson) {
  final Object? decoded;
  try {
    decoded = jsonDecode(manifestJson);
  } on FormatException {
    _fail(NyaDecodeErrorCode.invalidZip);
  }
  if (decoded is! Map ||
      decoded['format'] != 'nyaterm-portable-snapshot-zip' ||
      decoded['version'] != 1 ||
      decoded['payload'] != 'snapshot.redb') {
    _fail(NyaDecodeErrorCode.invalidZip);
  }
}

Uint8List _extractZipEntry(ZipFile file, int limit) {
  final declared = file.uncompressedSize;
  if (declared == null || declared < 0 || declared > limit) {
    _fail(NyaDecodeErrorCode.inputTooLarge);
  }
  final raw = file.rawContent;
  if (raw == null) {
    _fail(NyaDecodeErrorCode.invalidZip);
  }
  raw.reset();

  final Uint8List output;
  if (file.compressionMethod == ZipFile.zipCompressionStore) {
    final rawLength = raw.length;
    if (rawLength > limit) {
      _fail(NyaDecodeErrorCode.inputTooLarge);
    }
    output = Uint8List.fromList(raw.toUint8List());
  } else if (file.compressionMethod == ZipFile.zipCompressionDeflate) {
    final sink = _BoundedOutputStream(limit);
    try {
      Inflate.stream(raw, sink);
    } catch (error) {
      sink.wipe();
      if (error is NyaDecodeException) rethrow;
      _fail(NyaDecodeErrorCode.invalidZip);
    }
    output = sink.takeBytes();
  } else {
    _fail(NyaDecodeErrorCode.unsupportedFormat);
  }

  if (output.length != declared) {
    output.fillRange(0, output.length, 0);
    _fail(NyaDecodeErrorCode.invalidZip);
  }
  final expectedCrc = file.header?.crc32 ?? file.crc32;
  if (expectedCrc == null || getCrc32(output) != expectedCrc) {
    output.fillRange(0, output.length, 0);
    _fail(NyaDecodeErrorCode.invalidZip);
  }
  return output;
}

bool _isUnsafeZipName(String name) {
  if (name.isEmpty || name.contains('\u0000')) return true;
  if (name.startsWith('/') || name.startsWith('\\')) return true;
  if (name.contains('\\')) return true;
  if (RegExp(r'^[A-Za-z]:').hasMatch(name)) return true;
  final parts = name.split('/');
  return parts.any((part) => part.isEmpty || part == '..');
}

bool _hasPrefix(Uint8List bytes, Uint8List prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

int _u32le(Uint8List bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

/// Output sink that aborts decompression as soon as the limit would be
/// exceeded, instead of letting archive grow an unbounded buffer.
///
/// archive's `Inflate.stream` relies on `OutputStream.subset` for LZ77
/// back-references, so this must extend [OutputStream]; the overridden writes
/// reject the next byte before the inherited buffer can grow past [limit].
class _BoundedOutputStream extends OutputStream {
  _BoundedOutputStream(this.limit) : super(size: 0);

  final int limit;

  void _reserve(int count) {
    if (count < 0 || length + count > limit) {
      _fail(NyaDecodeErrorCode.inputTooLarge);
    }
  }

  @override
  void writeByte(int value) {
    _reserve(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, [int? len]) {
    final count = len ?? bytes.length;
    _reserve(count);
    super.writeBytes(bytes, count);
  }

  @override
  void writeInputStream(InputStreamBase stream) {
    _reserve(stream.length);
    super.writeInputStream(stream);
  }

  Uint8List takeBytes() => Uint8List.fromList(getBytes());

  /// Clears the partially inflated buffer after a failed decode.
  void wipe() => getBytes().fillRange(0, length, 0);
}

const int _v2HeaderBytes = 50;
const int _v2Version = 2;
const int _v2Argon2Id = 1;
const int _v2MemoryKiB = 19456;
const int _v2Iterations = 2;
const int _v2Lanes = 1;
const int _gcmTagBytes = 16;

final Uint8List _v2Magic = Uint8List.fromList(ascii.encode('NYASNAP\u0000'));
final Uint8List _redbMagic = Uint8List.fromList(<int>[
  0x72,
  0x65,
  0x64,
  0x62,
  0x1A,
  0x0A,
  0xA9,
  0x0D,
  0x0A,
]);
final Uint8List _zipMagic = Uint8List.fromList(<int>[0x50, 0x4B, 0x03, 0x04]);
final Uint8List _emptyBytes = Uint8List(0);

final List<Uint8List> _legacyPrefixes = <Uint8List>[
  Uint8List.fromList(ascii.encode('nyaterm-cloud-snapshot-v1:')),
  Uint8List.fromList(ascii.encode('dragonfly-cloud-snapshot-v1:')),
];

const List<NyaContainerFormat> _legacyFormats = <NyaContainerFormat>[
  NyaContainerFormat.legacyNyaTerm,
  NyaContainerFormat.legacyDragonfly,
];
