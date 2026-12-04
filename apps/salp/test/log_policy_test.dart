import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/log_policy.dart';
import 'package:salp/l10n/localization.dart';

void main() {
  test('defaults to enabled, no regex rules and a 10 MiB per-host limit', () {
    final policy = LogPolicy();
    expect(policy.enabled, true);
    expect(policy.retentionDays, 7);
    expect(policy.maxTotalBytes, 10 * 1024 * 1024);
    expect(policy.redact, false);
    expect(policy.redactRules, isEmpty);
    expect(LogPolicy.sizeChoices.first, 10 * 1024 * 1024);
  });

  test('old policy JSON without an enabled field defaults to enabled', () {
    final policy = LogPolicy.fromJson({
      'retentionDays': 7,
      'maxTotalBytes': 64 * 1024 * 1024,
    });
    expect(policy.enabled, true);
    expect(policy.maxTotalBytes, 64 * 1024 * 1024);
  });

  test('legacy literal secrets are converted into escaped regex rules', () {
    final policy = LogPolicy.fromJson({
      'redact': true,
      'secrets': ['a.b', 'sk-.*'],
    });
    expect(policy.redactRules, [RegExp.escape('a.b'), RegExp.escape('sk-.*')]);
    expect(policy.toJson().containsKey('secrets'), false);
    expect(policy.toJson()['redactRules'], policy.redactRules);
  });

  test('previously saved size choices still parse', () {
    for (final size in [
      10 * 1024 * 1024,
      32 * 1024 * 1024,
      64 * 1024 * 1024,
      128 * 1024 * 1024,
    ]) {
      final policy = LogPolicy.fromJson({'maxTotalBytes': size});
      expect(policy.maxTotalBytes, size);
    }
  });

  test('an explicitly disabled policy stays disabled', () {
    final policy = LogPolicy.fromJson({
      'enabled': false,
      'retentionDays': 7,
      'maxTotalBytes': 10 * 1024 * 1024,
    });
    expect(policy.enabled, false);
    expect(LogPolicy.fromJson(policy.toJson()).enabled, false);
  });

  test('invalid regex rules fail with a localized message', () {
    expect(
      () => LogPolicy(redactRules: ['(unclosed']),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          appStrings.storageLogRuleRegexInvalid(1),
        ),
      ),
    );
  });

  test('rules that match an empty string are rejected', () {
    expect(
      () => LogPolicy(redactRules: ['a*']),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          appStrings.storageLogRuleEmptyMatch(1),
        ),
      ),
    );
  });

  test('more than 32 rules are rejected', () {
    expect(
      () => LogPolicy(redactRules: List.generate(33, (index) => 'rule$index')),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          appStrings.storageLogPolicyInvalid,
        ),
      ),
    );
  });
}
