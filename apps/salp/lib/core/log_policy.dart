import '../l10n/localization.dart';

/// Local-only policy. It never enables recording automatically.
class LogPolicy {
  LogPolicy({
    this.retentionDays = 7,
    this.maxTotalBytes = 64 * 1024 * 1024,
    this.redact = false,
    List<String> secrets = const [],
  }) : secrets = List.unmodifiable(secrets) {
    if (!retentionChoices.contains(retentionDays) ||
        !sizeChoices.contains(maxTotalBytes) ||
        secrets.length > 32 ||
        secrets.any((s) => s.isEmpty || s.length > 256)) {
      throw LocalizedFormatException((l10n) => l10n.storageLogPolicyInvalid);
    }
  }

  static const retentionChoices = [1, 7, 30];
  static const sizeChoices = [
    32 * 1024 * 1024,
    64 * 1024 * 1024,
    128 * 1024 * 1024,
  ];
  final int retentionDays, maxTotalBytes;
  final bool redact;
  final List<String> secrets;

  factory LogPolicy.fromJson(Map<String, dynamic> data) => LogPolicy(
    retentionDays: data['retentionDays'] as int? ?? 7,
    maxTotalBytes: data['maxTotalBytes'] as int? ?? 64 * 1024 * 1024,
    redact: data['redact'] == true,
    secrets: List<String>.from(data['secrets'] as List? ?? []),
  );

  Map<String, dynamic> toJson() => {
    'retentionDays': retentionDays,
    'maxTotalBytes': maxTotalBytes,
    'redact': redact,
    'secrets': secrets,
  };

  String get description {
    final totalMiB = maxTotalBytes ~/ (1024 * 1024);
    return redact
        ? appStrings.storageLogPolicyDescriptionRedacted(
            secrets.length,
            totalMiB,
            retentionDays,
          )
        : appStrings.storageLogPolicyDescriptionPlain(totalMiB, retentionDays);
  }
}
