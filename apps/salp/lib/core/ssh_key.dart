import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/ed25519.dart' as ed25519;
import 'package:pointycastle/export.dart';

import '../l10n/localization.dart';

enum SshKeyAlgorithm {
  ed25519('Ed25519', 'ssh-ed25519'),
  rsa3072('RSA 3072', 'ssh-rsa');

  const SshKeyAlgorithm(this.label, this.sshName);
  final String label, sshName;
}

/// An independent vault record. Hosts store its ID, never another PEM copy.
class SavedSshKey {
  const SavedSshKey._({
    required this.id,
    required this.name,
    required this.privateKey,
    required this.passphrase,
    required this.algorithm,
    required this.publicKey,
    required this.fingerprint,
  });
  final String id,
      name,
      privateKey,
      passphrase,
      algorithm,
      publicKey,
      fingerprint;
  static const maxBytes = 1024 * 1024;

  static Future<SavedSshKey> generate({
    required String id,
    required String name,
    SshKeyAlgorithm algorithm = SshKeyAlgorithm.ed25519,
    String passphrase = '',
  }) async {
    _validate(id, name, 'generated', passphrase);
    try {
      final pem = await Isolate.run(() {
        final random = Random.secure();
        final seed = Uint8List.fromList(
          List.generate(32, (_) => random.nextInt(256)),
        );
        final OpenSSHKeyPair pair;
        switch (algorithm) {
          case SshKeyAlgorithm.ed25519:
            final signing = ed25519.SigningKey.fromSeed(seed);
            pair = OpenSSHEd25519KeyPair(
              signing.verifyKey.asTypedList,
              signing.asTypedList,
              name.trim(),
            );
          case SshKeyAlgorithm.rsa3072:
            final generator = RSAKeyGenerator()
              ..init(
                ParametersWithRandom(
                  RSAKeyGeneratorParameters(BigInt.from(65537), 3072, 128),
                  FortunaRandom()..seed(KeyParameter(seed)),
                ),
              );
            final keys = generator.generateKeyPair();
            final private = keys.privateKey;
            pair = OpenSSHRsaKeyPair(
              keys.publicKey.modulus!,
              keys.publicKey.exponent!,
              private.privateExponent!,
              private.q!.modInverse(private.p!),
              private.p!,
              private.q!,
              name.trim(),
            );
        }
        return pair.toPem(passphrase: passphrase);
      });
      return await parse(
        id: id,
        name: name,
        privateKey: pem,
        passphrase: passphrase,
      );
    } catch (_) {
      throw LocalizedFormatException((l10n) => l10n.keyLibraryGenerateFailed);
    }
  }

  static Future<SavedSshKey> parse({
    required String id,
    required String name,
    required String privateKey,
    String passphrase = '',
  }) async {
    try {
      _validate(id, name, privateKey, passphrase);
      return await Isolate.run(() {
        final pairs = SSHKeyPair.fromPem(
          privateKey,
          passphrase.isEmpty ? null : passphrase,
        );
        if (pairs.length != 1) throw const FormatException();
        final pair = pairs.single;
        final bytes = pair.toPublicKey().encode();
        return SavedSshKey._(
          id: id,
          name: name.trim(),
          privateKey: privateKey,
          passphrase: passphrase,
          algorithm: pair.name,
          publicKey: '${pair.name} ${base64.encode(bytes)}',
          fingerprint:
              'SHA256:${base64.encode(SHA256Digest().process(bytes)).replaceAll('=', '')}',
        );
      });
    } catch (_) {
      // Parsers may include material in errors. Never expose their messages.
      throw LocalizedFormatException((l10n) => l10n.keyLibraryInvalid);
    }
  }

  static void _validate(String id, String name, String pem, String passphrase) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(id) ||
        name.trim().isEmpty ||
        name.length > 100 ||
        name.contains(RegExp(r'[\x00-\x1f]')) ||
        pem.isEmpty ||
        utf8.encode(pem).length > maxBytes ||
        passphrase.length > 4096) {
      throw LocalizedFormatException((l10n) => l10n.keyLibraryInvalid);
    }
  }

  SavedSshKey renamed(String label) {
    _validate(id, label, privateKey, passphrase);
    return SavedSshKey._(
      id: id,
      name: label.trim(),
      privateKey: privateKey,
      passphrase: passphrase,
      algorithm: algorithm,
      publicKey: publicKey,
      fingerprint: fingerprint,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'privateKey': privateKey,
    'passphrase': passphrase,
    'algorithm': algorithm,
    'publicKey': publicKey,
    'fingerprint': fingerprint,
  };
  factory SavedSshKey.fromJson(Map<String, dynamic> value) {
    final key = SavedSshKey._(
      id: value['id'] as String,
      name: value['name'] as String,
      privateKey: value['privateKey'] as String,
      passphrase: value['passphrase'] as String? ?? '',
      algorithm: value['algorithm'] as String,
      publicKey: value['publicKey'] as String,
      fingerprint: value['fingerprint'] as String,
    );
    _validate(key.id, key.name, key.privateKey, key.passphrase);
    return key;
  }
}
