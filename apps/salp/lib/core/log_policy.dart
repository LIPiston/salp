import '../l10n/localization.dart';

/// Local-only policy. Recording starts automatically by default, but the user
/// can turn it off; the policy itself is never synchronized.
class LogPolicy {
  LogPolicy({
    this.enabled = true,
    this.retentionDays = 7,
    this.maxTotalBytes = 10 * 1024 * 1024,
    this.redact = false,
    List<String> redactRules = const [],
  }) : redactRules = List.unmodifiable(redactRules) {
    if (!retentionChoices.contains(retentionDays) ||
        !sizeChoices.contains(maxTotalBytes) ||
        redactRules.length > 32 ||
        redactRules.any((rule) => rule.isEmpty || rule.length > 256)) {
      throw LocalizedFormatException((l10n) => l10n.storageLogPolicyInvalid);
    }
    for (var index = 0; index < redactRules.length; index++) {
      final RegExp expression;
      try {
        expression = RegExp(redactRules[index]);
      } on FormatException {
        throw LocalizedFormatException(
          (l10n) => l10n.storageLogRuleRegexInvalid(index + 1),
        );
      }
      if (expression.hasMatch('')) {
        throw LocalizedFormatException(
          (l10n) => l10n.storageLogRuleEmptyMatch(index + 1),
        );
      }
    }
  }

  static const retentionChoices = [1, 7, 30];
  static const sizeChoices = [
    10 * 1024 * 1024,
    32 * 1024 * 1024,
    64 * 1024 * 1024,
    128 * 1024 * 1024,
  ];
  final bool enabled;
  final int retentionDays, maxTotalBytes;
  final bool redact;
  final List<String> redactRules;

  factory LogPolicy.fromJson(Map<String, dynamic> data) {
    final current = data['redactRules'];
    final legacy = data['secrets'];
    // Vaults written before regex rules stored literal sensitive words. Keep
    // those old entries working by turning each one into an escaped regex.
    final rules = current is List
        ? List<String>.from(current)
        : legacy is List
        ? legacy.whereType<String>().map(RegExp.escape).toList()
        : const <String>[];
    return LogPolicy(
      // Existing vaults predate the switch; they keep the new default (on).
      enabled: data['enabled'] as bool? ?? true,
      retentionDays: data['retentionDays'] as int? ?? 7,
      maxTotalBytes: data['maxTotalBytes'] as int? ?? 10 * 1024 * 1024,
      redact: data['redact'] == true,
      redactRules: rules,
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'retentionDays': retentionDays,
    'maxTotalBytes': maxTotalBytes,
    'redact': redact,
    'redactRules': redactRules,
  };

  String get description {
    final totalMiB = maxTotalBytes ~/ (1024 * 1024);
    return redact && redactRules.isNotEmpty
        ? appStrings.storageLogPolicyDescriptionRedacted(
            redactRules.length,
            totalMiB,
            retentionDays,
          )
        : appStrings.storageLogPolicyDescriptionPlain(totalMiB, retentionDays);
  }
}
