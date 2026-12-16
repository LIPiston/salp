import 'package:material_ui/material_ui.dart';

import '../core/app_language.dart';
import 'app_localizations.dart';

export '../core/app_language.dart' show AppLanguage;
export 'app_localizations.dart' show AppLocalizations;

/// The localization delegates for the material_ui widget set.
///
/// The generated `AppLocalizations.localizationsDelegates` imports the Flutter
/// SDK material delegate, whose [MaterialLocalizations] type differs from the
/// one used by `package:material_ui`. Material widgets then fail to find their
/// localizations. This list keeps the generated app messages and supplies the
/// material_ui global material, cupertino and widgets delegates instead.
const List<LocalizationsDelegate<dynamic>> salpLocalizationDelegates =
    <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ];

/// Translation lookup for non-widget core code.
///
/// The root application synchronizes this with the active UI language. Until
/// then, and for any unsupported platform locale, it is English.
AppLocalizations get appStrings => _appStrings;

AppLocalizations _appStrings = lookupAppLocalizations(const Locale('en'));

/// Translation lookup for widgets below a [MaterialApp] that installs
/// [salpLocalizationDelegates].
extension AppLocalizationsBuildContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Error whose user-facing text is resolved when it is rendered or logged.
///
/// Core code can keep the object instead of eagerly stringifying it, so the
/// message follows a later language change. The callback must only close over
/// non-sensitive values; the exception adds no fields of its own.
extension ResolveException on LocalizedException {
  String resolve(AppLocalizations strings) => _message(strings);
}

class LocalizedException implements Exception {
  const LocalizedException(this._message);

  final String Function(AppLocalizations) _message;

  @override
  String toString() => _message(appStrings);
}

/// A localized [FormatException], so existing `on FormatException` handlers
/// keep working while the message follows the active language.
class LocalizedFormatException extends FormatException
    implements LocalizedException {
  const LocalizedFormatException(this._message, {String? source, int? offset})
    : super('', source, offset);

  @override
  final String Function(AppLocalizations) _message;

  /// The latest localized text, including for inherited [toString] formatting
  /// of source and offset (`FormatException: …`).
  @override
  String get message => _message(appStrings);
}

/// A localized [StateError], so existing `on StateError` handlers keep
/// working while the message follows the active language.
class LocalizedStateError extends StateError implements LocalizedException {
  LocalizedStateError(this._message) : super('');

  @override
  final String Function(AppLocalizations) _message;

  /// The latest localized text, including for inherited [toString] formatting
  /// (`Bad state: …`).
  @override
  String get message => _message(appStrings);
}

/// Resolves the persisted language preference into an effective locale and
/// keeps [appStrings] in step with it.
///
/// [AppLanguage.system] keeps `MaterialApp.locale` null so Flutter follows the
/// platform, while core code resolves the first Chinese or English platform
/// locale and otherwise falls back to English.
class LocaleController {
  LocaleController._();

  static Locale? preferredLocale(Object? language) =>
      AppLanguage.fromId(language).preferredLocale;

  static Locale resolveLocale(
    Object? language, {
    Iterable<Locale>? platformLocales,
  }) {
    final preferred = preferredLocale(language);
    if (preferred != null) return preferred;
    final available =
        platformLocales ?? WidgetsBinding.instance.platformDispatcher.locales;
    for (final locale in available) {
      switch (locale.languageCode.toLowerCase()) {
        case 'zh':
          return const Locale('zh');
        case 'en':
          return const Locale('en');
      }
    }
    return const Locale('en');
  }

  /// Applies [language] to core translations and returns the effective value.
  ///
  /// Safe to call from the root build: repeated calls with the same inputs do
  /// not rebuild any workbench session.
  static AppLocalizations synchronize(
    Object? language, {
    Iterable<Locale>? platformLocales,
  }) {
    final locale = resolveLocale(language, platformLocales: platformLocales);
    // Resolved locales are always en/zh, matching the generated catalogs, so
    // the canonical locale name compares directly to the language code.
    if (_appStrings.localeName == locale.languageCode) return _appStrings;
    return _appStrings = lookupAppLocalizations(locale);
  }
}
