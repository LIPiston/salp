import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:integration_test/integration_test.dart';
import 'package:salp/l10n/localization.dart';

/// Native visual/integration tests keep the Chinese copy they were authored
/// against. Tests that need another language override the dispatcher and
/// restore these locales afterwards.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.platformDispatcher.localesTestValue = const [
    Locale('zh'),
    Locale('en'),
  ];
  LocaleController.synchronize('zh');
  await testMain();
}
