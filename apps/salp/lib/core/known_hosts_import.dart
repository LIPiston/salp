import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';

/// A literal endpoint and its validated OpenSSH public-key fingerprint.
/// Public key blobs are discarded after hashing; trust remains device-local.
class KnownHostPin {
  const KnownHostPin._(this.endpoint, this.algorithm, this.fingerprint);
  final String endpoint, algorithm, fingerprint;
  String get pin => '$algorithm $fingerprint';
}

enum KnownHostsSkip { comment, pattern, marker, invalid, duplicate }

class KnownHostsIssue {
  const KnownHostsIssue(this.line, this.reason);
  final int line;
  final KnownHostsSkip reason;
}

class KnownHostsImport {
  KnownHostsImport._(this.entries, this.issues);
  static const maxBytes = 2 * 1024 * 1024;
  final List<KnownHostPin> entries;
  final List<KnownHostsIssue> issues;
  int get skipped => issues.length;

  static Future<KnownHostsImport> read(
    Stream<List<int>> stream, {
    void Function()? authorize,
  }) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      authorize?.call();
      if (bytes.length + chunk.length > maxBytes) {
        throw const FormatException('known_hosts exceeds 2 MiB');
      }
      bytes.add(chunk);
    }
    authorize?.call();
    return parse(utf8.decode(bytes.takeBytes()));
  }

  static KnownHostsImport parse(String text) {
    if (utf8.encode(text).length > maxBytes) {
      throw const FormatException('known_hosts exceeds 2 MiB');
    }
    final entries = <KnownHostPin>[];
    final issues = <KnownHostsIssue>[];
    final seen = <String>{};
    final lines = const LineSplitter().convert(text.replaceFirst('\uFEFF', ''));
    if (lines.length > 20000) throw const FormatException('too many lines');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      void skip(KnownHostsSkip reason) =>
          issues.add(KnownHostsIssue(i + 1, reason));
      if (line.startsWith('#')) {
        skip(KnownHostsSkip.comment);
        continue;
      }
      if (line.startsWith('@')) {
        skip(KnownHostsSkip.marker);
        continue;
      }
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length < 3) {
        skip(KnownHostsSkip.invalid);
        continue;
      }
      final hosts = parts[0].split(',');
      // Hashed names, patterns and negations cannot be represented by the
      // app's literal endpoint policy. Never turn them into trusted literals.
      if (hosts.any((host) => host.contains(RegExp(r'[|*!?]')))) {
        skip(KnownHostsSkip.pattern);
        continue;
      }
      try {
        final endpoints = hosts.map(_endpoint).toList();
        final bytes = base64.decode(base64.normalize(parts[2]));
        _validateBlob(parts[1], bytes);
        final fingerprint =
            'SHA256:${base64.encode(SHA256Digest().process(bytes)).replaceAll('=', '')}';
        for (final endpoint in endpoints) {
          final entry = KnownHostPin._(endpoint, parts[1], fingerprint);
          if (seen.add('$endpoint ${entry.pin}')) {
            entries.add(entry);
          } else {
            skip(KnownHostsSkip.duplicate);
          }
        }
        if (entries.length > 10000) {
          throw const FormatException('too many hosts');
        }
      } on FormatException {
        skip(KnownHostsSkip.invalid);
      } on RangeError {
        skip(KnownHostsSkip.invalid);
      }
    }
    if (entries.length > 10000) throw const FormatException('too many hosts');
    return KnownHostsImport._(
      List.unmodifiable(entries),
      List.unmodifiable(issues),
    );
  }

  static String _endpoint(String text) {
    var host = text;
    var port = 22;
    if (text.startsWith('[')) {
      final match = RegExp(r'^\[([^\]]+)\]:([0-9]{1,5})$').firstMatch(text);
      if (match == null) throw const FormatException();
      host = match[1]!;
      port = int.parse(match[2]!);
    }
    if (host.isEmpty ||
        host.length > 253 ||
        port < 1 ||
        port > 65535 ||
        !RegExp(r'^[A-Za-z0-9_.:%-]+$').hasMatch(host) ||
        host.startsWith('.') ||
        host.endsWith('.') ||
        host.startsWith('-')) {
      throw const FormatException();
    }
    if (host.contains(':')) {
      final address = InternetAddress.tryParse(host.split('%').first);
      if (address == null || address.type != InternetAddressType.IPv6) {
        throw const FormatException();
      }
    }
    return '[$host]:$port';
  }

  static void _validateBlob(String algorithm, Uint8List bytes) {
    var offset = 0;
    Uint8List field() {
      if (offset + 4 > bytes.length) throw const FormatException();
      final length = ByteData.sublistView(
        bytes,
        offset,
        offset + 4,
      ).getUint32(0);
      offset += 4;
      if (length > bytes.length - offset) throw const FormatException();
      final value = Uint8List.sublistView(bytes, offset, offset + length);
      offset += length;
      return value;
    }

    if (utf8.decode(field()) != algorithm) throw const FormatException();
    if (algorithm == 'ssh-ed25519') {
      if (field().length != 32) throw const FormatException();
    } else if (algorithm == 'ssh-rsa') {
      final exponent = field(), modulus = field();
      final e = _unsigned(exponent);
      final n = _unsigned(modulus);
      if (e.length > 8 ||
          (e.length == 1 && e.first < 3) ||
          n.length < 128 ||
          n.length > 2048) {
        throw const FormatException();
      }
    } else if (algorithm.startsWith('ecdsa-sha2-')) {
      final curve = utf8.decode(field());
      final point = field();
      final length = {'nistp256': 65, 'nistp384': 97, 'nistp521': 133}[curve];
      if (algorithm != 'ecdsa-sha2-$curve' ||
          length == null ||
          point.length != length ||
          point.first != 4) {
        throw const FormatException();
      }
    } else {
      throw const FormatException();
    }
    if (offset != bytes.length) throw const FormatException();
  }

  static Uint8List _unsigned(Uint8List value) {
    if (value.isEmpty || value.first >= 128) throw const FormatException();
    var offset = 0;
    if (value.length > 1 && value.first == 0) {
      if (value[1] < 128) throw const FormatException();
      offset = 1;
    }
    if (offset < value.length - 1 && value[offset] == 0) {
      throw const FormatException();
    }
    return Uint8List.sublistView(value, offset);
  }
}
