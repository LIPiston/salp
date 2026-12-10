import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/auto_reconnect_policy.dart';

void main() {
  test('uses a bounded exponential retry schedule and stops after the cap', () {
    const policy = AutoReconnectPolicy();

    expect(policy.delayFor(0), const Duration(seconds: 2));
    expect(policy.delayFor(1), const Duration(seconds: 4));
    expect(policy.delayFor(2), const Duration(seconds: 8));
    expect(policy.delayFor(3), const Duration(seconds: 16));
    expect(policy.delayFor(4), const Duration(seconds: 30));
    expect(policy.delayFor(policy.maxAttempts), isNull);
    expect(policy.delayFor(-1), isNull);
  });
}
