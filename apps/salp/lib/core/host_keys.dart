import '../l10n/localization.dart';

class HostKeyPolicy {
  HostKeyPolicy(this.known);
  final Map<String, String> known;
  bool matches(String endpoint, String algorithm, String fingerprint) =>
      known[endpoint] == '$algorithm $fingerprint';
  void pin(String endpoint, String algorithm, String fingerprint) {
    if (!fingerprint.startsWith('SHA256:') || algorithm.isEmpty) {
      throw LocalizedFormatException((l10n) => l10n.storageHostKeyInvalid);
    }
    known[endpoint] = '$algorithm $fingerprint';
  }
}
