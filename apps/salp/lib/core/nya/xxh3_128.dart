// Pure-Dart XXH3-128 with seed, used to verify redb 4.3.0 page and commit-slot
// checksums. Ported from the reference implementation embedded in redb 4.3.0
// (`src/tree_store/page_store/xxh3.rs`), which is itself derived from xxHash.
//
// Only the 128-bit variant is implemented. All arithmetic is 64-bit wrapping,
// matching Dart's native `int` on the VM/AOT targets Salp ships for. Bitwise
// `>>>` is used wherever the reference uses an unsigned shift.
import 'dart:typed_data';

/// XXH3-128 hash of [data], returned as 16 little-endian bytes (the low 64-bit
/// word first, then the high 64-bit word), matching redb's `u128::to_le_bytes`.
Uint8List xxh3_128(Uint8List data, {int seed = 0}) {
  final hash = _hash128(data, seed);
  return _toBytes(hash.$1, hash.$2);
}

/// Constant-time-ish comparison of two 16-byte checksums.
bool xxh3_128Matches(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

const List<int> _prime32 = <int>[0x9E3779B1, 0x85EBCA77, 0xC2B2AE3D];

const List<int> _prime64 = <int>[
  0x9E3779B185EBCA87,
  0xC2B2AE3D27D4EB4F,
  0x165667B19E3779F9,
  0x85EBCA77C2B2AE63,
  0x27D4EB2F165667C5,
];

const List<int> _initialAccumulators = <int>[
  0xC2B2AE3D,
  0x9E3779B185EBCA87,
  0xC2B2AE3D27D4EB4F,
  0x165667B19E3779F9,
  0x85EBCA77C2B2AE63,
  0x85EBCA77,
  0x27D4EB2F165667C5,
  0x9E3779B1,
];

const List<int> _defaultSecretBytes = <int>[
  0xb8, 0xfe, 0x6c, 0x39, 0x23, 0xa4, 0x4b, 0xbe, 0x7c, 0x01, 0x81, 0x2c, //
  0xf7, 0x21, 0xad, 0x1c, 0xde, 0xd4, 0x6d, 0xe9, 0x83, 0x90, 0x97, 0xdb,
  0x72, 0x40, 0xa4, 0xa4, 0xb7, 0xb3, 0x67, 0x1f, 0xcb, 0x79, 0xe6, 0x4e,
  0xcc, 0xc0, 0xe5, 0x78, 0x82, 0x5a, 0xd0, 0x7d, 0xcc, 0xff, 0x72, 0x21,
  0xb8, 0x08, 0x46, 0x74, 0xf7, 0x43, 0x24, 0x8e, 0xe0, 0x35, 0x90, 0xe6,
  0x81, 0x3a, 0x26, 0x4c, 0x3c, 0x28, 0x52, 0xbb, 0x91, 0xc3, 0x00, 0xcb,
  0x88, 0xd0, 0x65, 0x8b, 0x1b, 0x53, 0x2e, 0xa3, 0x71, 0x64, 0x48, 0x97,
  0xa2, 0x0d, 0xf9, 0x4e, 0x38, 0x19, 0xef, 0x46, 0xa9, 0xde, 0xac, 0xd8,
  0xa8, 0xfa, 0x76, 0x3f, 0xe3, 0x9c, 0x34, 0x3f, 0xf9, 0xdc, 0xbb, 0xc7,
  0xc7, 0x0b, 0x4f, 0x1d, 0x8a, 0x51, 0xe0, 0x4b, 0xcd, 0xb4, 0x59, 0x31,
  0xc8, 0x9f, 0x7e, 0xc9, 0xd9, 0x78, 0x73, 0x64, 0xea, 0xc5, 0xac, 0x83,
  0x34, 0xd3, 0xeb, 0xc3, 0xc5, 0x81, 0xa0, 0xff, 0xfa, 0x13, 0x63, 0xeb,
  0x17, 0x0d, 0xdd, 0x51, 0xb7, 0xf0, 0xda, 0x49, 0xd3, 0x16, 0x55, 0x26,
  0x29, 0xd4, 0x68, 0x9e, 0x2b, 0x16, 0xbe, 0x58, 0x7d, 0x47, 0xa1, 0xfc,
  0x8f, 0xf8, 0xb8, 0xd1, 0x7a, 0xd0, 0x31, 0xce, 0x45, 0xcb, 0x3a, 0x8f,
  0x95, 0x16, 0x04, 0x28, 0xaf, 0xd7, 0xfb, 0xca, 0xbb, 0x4b, 0x40, 0x7e,
];

final Uint8List _defaultSecret = Uint8List.fromList(_defaultSecretBytes);

int _u32(Uint8List data, int offset) =>
    data[offset] |
    (data[offset + 1] << 8) |
    (data[offset + 2] << 16) |
    (data[offset + 3] << 24);

int _u64(Uint8List data, int offset) =>
    _u32(data, offset) | (_u32(data, offset + 4) << 32);

/// Full 64x64 -> 128-bit product as (low, high).
(int, int) _mul64(int a, int b) {
  final aLow = a & 0xFFFFFFFF;
  final aHigh = (a >>> 32) & 0xFFFFFFFF;
  final bLow = b & 0xFFFFFFFF;
  final bHigh = (b >>> 32) & 0xFFFFFFFF;
  final p0 = aLow * bLow;
  final p1 = aLow * bHigh;
  final p2 = aHigh * bLow;
  final p3 = aHigh * bHigh;
  final mid = (p0 >>> 32) + (p1 & 0xFFFFFFFF) + (p2 & 0xFFFFFFFF);
  final low = (p0 & 0xFFFFFFFF) | (mid << 32);
  final high = p3 + (p1 >>> 32) + (p2 >>> 32) + (mid >>> 32);
  return (low, high);
}

int _mul128AndXor(int x, int y) {
  final product = _mul64(x, y);
  return product.$1 ^ product.$2;
}

int _xorshift(int value, int shift) => value ^ (value >>> shift);

int _xxh64Avalanche(int value) {
  var x = value;
  x ^= x >>> 33;
  x *= _prime64[1];
  x ^= x >>> 29;
  x *= _prime64[2];
  x ^= x >>> 32;
  return x;
}

int _xxh3Avalanche(int value) {
  var x = value;
  x = _xorshift(x, 37);
  x *= 0x165667919E3779F9;
  return _xorshift(x, 32);
}

int _swapBytes32(int value) {
  final v = value & 0xFFFFFFFF;
  return ((v & 0xFF) << 24) |
      ((v & 0xFF00) << 8) |
      ((v >>> 8) & 0xFF00) |
      ((v >>> 24) & 0xFF);
}

int _rotateLeft32(int value, int amount) {
  final v = value & 0xFFFFFFFF;
  return ((v << amount) | (v >>> (32 - amount))) & 0xFFFFFFFF;
}

int _swapBytes64(int value) {
  var result = 0;
  for (var i = 0; i < 8; i++) {
    result = (result << 8) | ((value >>> (8 * i)) & 0xFF);
  }
  return result;
}

int _mix16(
  Uint8List data,
  int dataOffset,
  Uint8List secret,
  int secretOffset,
  int seed,
) {
  final x1 = _u64(data, dataOffset);
  final x2 = _u64(data, dataOffset + 8);
  final s1 = _u64(secret, secretOffset) + seed;
  final s2 = _u64(secret, secretOffset + 8) - seed;
  return _mul128AndXor(x1 ^ s1, x2 ^ s2);
}

(int, int) _mix32(
  (int, int) state,
  Uint8List data,
  int dataOffset1,
  int dataOffset2,
  Uint8List secret,
  int secretOffset,
  int seed,
) {
  var low = state.$1;
  var high = state.$2;
  low += _mix16(data, dataOffset1, secret, secretOffset, seed);
  low ^= _u64(data, dataOffset2) + _u64(data, dataOffset2 + 8);
  high += _mix16(data, dataOffset2, secret, secretOffset + 16, seed);
  high ^= _u64(data, dataOffset1) + _u64(data, dataOffset1 + 8);
  return (low, high);
}

int _hash64Zero(Uint8List secret, int secretOffset, int seed) {
  var result = seed;
  result ^= _u64(secret, secretOffset + 56);
  result ^= _u64(secret, secretOffset + 64);
  return _xxh64Avalanche(result);
}

(int, int) _hash128Zero(Uint8List secret, int seed) =>
    (_hash64Zero(secret, 8, seed), _hash64Zero(secret, 24, seed));

(int, int) _hash128OneToThree(Uint8List data, Uint8List secret, int seed) {
  final length = data.length;
  final x1 = data[0];
  final x2 = data[length >> 1];
  final x3 = data[length - 1];
  final x4 = length;
  final combinedLow = ((x1 << 16) | (x2 << 24) | x3 | (x4 << 8)) & 0xFFFFFFFF;
  final combinedHigh = _rotateLeft32(_swapBytes32(combinedLow), 13);
  final sLow = (_u32(secret, 0) ^ _u32(secret, 4)) + seed;
  final sHigh = (_u32(secret, 8) ^ _u32(secret, 12)) - seed;
  return (
    _xxh64Avalanche(combinedLow ^ sLow),
    _xxh64Avalanche(combinedHigh ^ sHigh),
  );
}

(int, int) _hash128FourToEight(Uint8List data, Uint8List secret, int seed) {
  final length = data.length;
  var adjustedSeed = seed;
  final truncatedSeed = seed & 0xFFFFFFFF;
  adjustedSeed ^= _swapBytes32(truncatedSeed) << 32;
  final xLow = _u32(data, 0);
  final xHigh = _u32(data, length - 4);
  final x = xLow | (xHigh << 32);
  final s = (_u64(secret, 16) ^ _u64(secret, 24)) + adjustedSeed;
  final product = _mul64(x ^ s, _prime64[0] + (length << 2));
  var low = product.$1;
  var high = product.$2;
  high += low << 1;
  low ^= high >>> 3;
  low = _xorshift(low, 35);
  low *= 0x9FB21C651E98DF25;
  low = _xorshift(low, 28);
  high = _xxh3Avalanche(high);
  return (low, high);
}

(int, int) _hash128NineToSixteen(Uint8List data, Uint8List secret, int seed) {
  final length = data.length;
  final sLow = (_u64(secret, 32) ^ _u64(secret, 40)) - seed;
  final sHigh = (_u64(secret, 48) ^ _u64(secret, 56)) + seed;
  final xLow = _u64(data, 0);
  var xHigh = _u64(data, length - 8);
  final mixed = xLow ^ xHigh ^ sLow;
  xHigh ^= sHigh;

  final first = _mul64(mixed, _prime64[0]);
  var low = first.$1;
  var high = first.$2;
  low += (length - 1) << 54;
  high += xHigh;
  high += (xHigh & 0xFFFFFFFF) * (_prime32[1] - 1);
  low ^= _swapBytes64(high);

  final second = _mul64(low, _prime64[1]);
  var resultLow = second.$1;
  var resultHigh = second.$2;
  resultHigh += high * _prime64[1];
  resultLow = _xxh3Avalanche(resultLow);
  resultHigh = _xxh3Avalanche(resultHigh);
  return (resultLow, resultHigh);
}

(int, int) _hash128UpTo16(Uint8List data, Uint8List secret, int seed) {
  final length = data.length;
  if (length == 0) {
    return _hash128Zero(secret, seed);
  }
  if (length < 4) {
    return _hash128OneToThree(data, secret, seed);
  }
  if (length <= 8) {
    return _hash128FourToEight(data, secret, seed);
  }
  return _hash128NineToSixteen(data, secret, seed);
}

(int, int) _hash128SeventeenTo128(Uint8List data, Uint8List secret, int seed) {
  final length = data.length;
  var state = (_prime64[0] * length, 0);
  if (length > 32) {
    if (length > 64) {
      if (length > 96) {
        state = _mix32(state, data, 48, length - 64, secret, 96, seed);
      }
      state = _mix32(state, data, 32, length - 48, secret, 64, seed);
    }
    state = _mix32(state, data, 16, length - 32, secret, 32, seed);
  }
  state = _mix32(state, data, 0, length - 16, secret, 0, seed);

  var low = state.$1 + state.$2;
  var high = state.$1 * _prime64[0];
  high += state.$2 * _prime64[3];
  high += (length - seed) * _prime64[1];
  low = _xxh3Avalanche(low);
  high = 0 - _xxh3Avalanche(high);
  return (low, high);
}

(int, int) _hash128OneTwentyNineTo240(
  Uint8List data,
  Uint8List secret,
  int seed,
) {
  final length = data.length;
  final iterations = length ~/ 32;
  var state = (_prime64[0] * length, 0);

  for (var i = 0; i < 4; i++) {
    state = _mix32(state, data, 32 * i, 32 * i + 16, secret, 32 * i, seed);
  }
  state = (_xxh3Avalanche(state.$1), _xxh3Avalanche(state.$2));
  for (var i = 4; i < iterations; i++) {
    state = _mix32(
      state,
      data,
      32 * i,
      32 * i + 16,
      secret,
      3 + 32 * (i - 4),
      seed,
    );
  }
  state = _mix32(
    state,
    data,
    length - 16,
    length - 32,
    secret,
    136 - 33,
    0 - seed,
  );

  var low = state.$1 + state.$2;
  var high = state.$1 * _prime64[0];
  high += state.$2 * _prime64[3];
  high += (length - seed) * _prime64[1];
  low = _xxh3Avalanche(low);
  high = 0 - _xxh3Avalanche(high);
  return (low, high);
}

Uint8List _generateSecret(int seed) {
  if (seed == 0) return _defaultSecret;
  final secret = Uint8List(_defaultSecret.length);
  for (var i = 0; i < _defaultSecret.length ~/ 16; i++) {
    final x = _u64(_defaultSecret, 16 * i) + seed;
    final y = _u64(_defaultSecret, 16 * i + 8) - seed;
    _writeU64(secret, 16 * i, x);
    _writeU64(secret, 16 * i + 8, y);
  }
  return secret;
}

void _writeU64(Uint8List target, int offset, int value) {
  for (var i = 0; i < 8; i++) {
    target[offset + i] = (value >>> (8 * i)) & 0xFF;
  }
}

void _accumulateStripe(
  List<int> accumulators,
  Uint8List data,
  int dataOffset,
  Uint8List secret,
  int secretOffset,
) {
  for (var i = 0; i < 8; i++) {
    final x = _u64(data, dataOffset + i * 8);
    final y = x ^ _u64(secret, secretOffset + i * 8);
    accumulators[i ^ 1] = accumulators[i ^ 1] + x;
    final z = (y & 0xFFFFFFFF) * (y >>> 32);
    accumulators[i] = accumulators[i] + z;
  }
}

void _scrambleAccumulators(
  List<int> accumulators,
  Uint8List secret,
  int secretOffset,
) {
  for (var i = 0; i < 8; i++) {
    final s = _u64(secret, secretOffset + i * 8);
    var x = _xorshift(accumulators[i], 47);
    x ^= s;
    accumulators[i] = x * _prime32[0];
  }
}

int _mergeAccumulators(
  List<int> accumulators,
  Uint8List secret,
  int secretOffset,
  int initial,
) {
  var result = initial;
  for (var i = 0; i < 4; i++) {
    final a1 = accumulators[2 * i];
    final a2 = accumulators[2 * i + 1];
    final s1 = _u64(secret, secretOffset + 16 * i);
    final s2 = _u64(secret, secretOffset + 16 * i + 8);
    result += _mul128AndXor(a1 ^ s1, a2 ^ s2);
  }
  return _xxh3Avalanche(result);
}

(int, int) _hash128Large(Uint8List data, int seed) {
  final secret = _generateSecret(seed);
  final length = data.length;
  const stripeLength = 64;
  final stripesPerBlock = (secret.length - stripeLength) ~/ 8;
  final blockLength = stripeLength * stripesPerBlock;
  final blocks = (length - 1) ~/ blockLength;

  final accumulators = List<int>.of(_initialAccumulators);
  for (var i = 0; i < blocks; i++) {
    for (var stripe = 0; stripe < stripesPerBlock; stripe++) {
      _accumulateStripe(
        accumulators,
        data,
        i * blockLength + stripe * stripeLength,
        secret,
        stripe * 8,
      );
    }
    _scrambleAccumulators(accumulators, secret, secret.length - stripeLength);
  }

  final trailingStripes = ((length - 1) - blockLength * blocks) ~/ stripeLength;
  for (var stripe = 0; stripe < trailingStripes; stripe++) {
    _accumulateStripe(
      accumulators,
      data,
      blocks * blockLength + stripe * stripeLength,
      secret,
      stripe * 8,
    );
  }

  _accumulateStripe(
    accumulators,
    data,
    length - stripeLength,
    secret,
    secret.length - stripeLength - 7,
  );

  final low = _mergeAccumulators(
    accumulators,
    secret,
    11,
    _prime64[0] * length,
  );
  final high = _mergeAccumulators(
    accumulators,
    secret,
    secret.length - 64 - 11,
    ~(_prime64[1] * length),
  );
  return (low, high);
}

(int, int) _hash128(Uint8List data, int seed) {
  final length = data.length;
  if (length <= 16) {
    return _hash128UpTo16(data, _defaultSecret, seed);
  }
  if (length <= 128) {
    return _hash128SeventeenTo128(data, _defaultSecret, seed);
  }
  if (length <= 240) {
    return _hash128OneTwentyNineTo240(data, _defaultSecret, seed);
  }
  return _hash128Large(data, seed);
}

Uint8List _toBytes(int low, int high) {
  final bytes = Uint8List(16);
  for (var i = 0; i < 8; i++) {
    bytes[i] = (low >>> (8 * i)) & 0xFF;
    bytes[8 + i] = (high >>> (8 * i)) & 0xFF;
  }
  return bytes;
}
