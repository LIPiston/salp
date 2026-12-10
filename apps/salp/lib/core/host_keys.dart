import '../l10n/localization.dart';

class HostKeyPolicy {
  HostKeyPolicy(this.known);
  final Map<String, String> known;
  bool matches(String endpoint, String algorithm, String fingerprint) {
    final stored = known[endpoint];
    if (stored == '$algorithm $fingerprint') return true;
    const rsa = {'ssh-rsa', 'rsa-sha2-256', 'rsa-sha2-512'};
    final separator = stored?.indexOf(' ') ?? -1;
    return separator > 0 &&
        rsa.contains(algorithm) &&
        rsa.contains(stored!.substring(0, separator)) &&
        stored.substring(separator + 1) == fingerprint;
  }

  void pin(String endpoint, String algorithm, String fingerprint) {
    if (!fingerprint.startsWith('SHA256:') || algorithm.isEmpty) {
      throw LocalizedFormatException((l10n) => l10n.storageHostKeyInvalid);
    }
    known[endpoint] = '$algorithm $fingerprint';
  }
}
