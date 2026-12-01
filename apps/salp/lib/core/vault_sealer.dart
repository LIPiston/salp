import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'vault_cipher.dart';

typedef VaultSeal = Future<Uint8List> Function(Uint8List clear, Uint8List key);

/// Replaces the short-lived worker in tests so failures and lock races can be
/// injected at a deterministic barrier instead of relying on timing.
@visibleForTesting
VaultSeal? debugVaultSealOverride;

/// Seals [clear] with AES-GCM in a short-lived isolate, keeping the CPU-heavy
/// encryption off the UI isolate. The worker generates its own nonce, so every
/// call returns a distinct envelope that [VaultCipher.open] authenticates.
Future<Uint8List> sealVaultInBackground(Uint8List clear, Uint8List key) {
  final override = debugVaultSealOverride;
  if (override != null) return override(clear, key);
  return Isolate.run(() => VaultCipher().seal(clear, key));
}
