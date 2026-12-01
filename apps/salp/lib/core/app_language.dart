import 'package:flutter/widgets.dart';

/// Persisted UI language choice.
///
/// The vault stores the [id] string so a language preference survives app
/// restarts and does not depend on the platform locale. [system] keeps the
/// platform locale and falls back to English for anything but Chinese.
enum AppLanguage {
  system('system'),
  zh('zh'),
  en('en');

  const AppLanguage(this.id);

  final String id;

  /// Normalizes a persisted or platform value to one of the supported IDs.
  ///
  /// Unknown values, including region variants outside Chinese and English,
  /// mean [system] because no explicit choice was recorded.
  static AppLanguage fromId(Object? value) {
    final raw = value is String ? value.trim().toLowerCase() : '';
    final primary = raw.split(RegExp('[-_]')).first;
    return switch (primary) {
      'zh' => AppLanguage.zh,
      'en' => AppLanguage.en,
      _ => AppLanguage.system,
    };
  }

  /// Explicit app locale, or null when the platform locale should decide.
  Locale? get preferredLocale => switch (this) {
    AppLanguage.system => null,
    AppLanguage.zh => const Locale('zh'),
    AppLanguage.en => const Locale('en'),
  };
}
