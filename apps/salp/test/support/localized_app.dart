import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';

/// A widget-test app that installs the shared localization delegates.
///
/// The app is built on `material_ui`, so [salpLocalizationDelegates] keeps the
/// generated translations and the `material_ui` global delegates on the same
/// type. Widget tests run under the Chinese test locale by default, matching
/// the existing expectations; pass [locale] when a test needs another language.
Widget localizedTestApp({
  required Widget home,
  Locale locale = const Locale('zh'),
  TransitionBuilder? builder,
  ThemeData? theme,
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: builder,
  theme: theme,
  home: home,
);
