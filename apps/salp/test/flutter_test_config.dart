import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salp/l10n/localization.dart';

/// Existing test expectations are authored in Chinese. Run the widget suite
/// as a Chinese-locale user unless a test explicitly selects another language;
/// locale-switch tests must restore this value.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  binding.platformDispatcher.localesTestValue = const [
    Locale('zh'),
    Locale('en'),
  ];
  LocaleController.synchronize('zh');
  await testMain();
}
