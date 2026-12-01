import 'background.dart';

import 'package:flutter/foundation.dart';

enum AppearancePreset {
  graphiteTeal('graphite-teal'),
  termiusBlueGray('termius-blue-gray'),
  nocturneAmber('nocturne-amber'),
  slateAzure('slate-azure');

  const AppearancePreset(this.id);
  final String id;

  static AppearancePreset fromId(Object? value) => values.firstWhere(
    (preset) => preset.id == value,
    orElse: () => AppearancePreset.graphiteTeal,
  );
}

/// Non-sensitive local preferences applied to the workbench appearance.
///
/// This object is persisted inside the encrypted vault but is deliberately
/// excluded from [Repository.syncEntries]. Empty font families mean "use the
/// platform default"; no font files are stored or downloaded.
@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.preset = AppearancePreset.graphiteTeal,
    this.background = const BackgroundSettings(),
    this.language = systemLanguage,
    this.uiFontFamily,
    this.uiFontSize = defaultUiFontSize,
    this.terminalFontFamily,
    this.terminalFontSize = defaultTerminalFontSize,
    this.showStatusBarHints = false,
  });

  static const systemLanguage = 'system';
  static const supportedLanguages = {systemLanguage, 'zh', 'en'};

  static const double minUiFontSize = 12;
  static const double maxUiFontSize = 18;
  static const double defaultUiFontSize = 14;
  static const double minTerminalFontSize = 10;
  static const double maxTerminalFontSize = 24;
  static const double defaultTerminalFontSize = 14;

  final AppearancePreset preset;
  final BackgroundSettings background;

  /// UI locale preference: `system`, `zh`, or `en`. Stored inside the local
  /// vault with the rest of the appearance settings and never synchronized.
  final String language;
  final String? uiFontFamily;
  final double uiFontSize;
  final String? terminalFontFamily;
  final double terminalFontSize;

  /// When false the workbench status bar keeps only a short status line and
  /// icon-only launch entries, reducing noise. Detailed probe metrics, retry
  /// and host/script counts plus the entry labels appear when enabled.
  final bool showStatusBarHints;

  factory AppearanceSettings.fromJson(Object? json) {
    if (json is! Map) return const AppearanceSettings();
    return AppearanceSettings(
      preset: AppearancePreset.fromId(json['preset']),
      background: BackgroundSettings.fromJson(json['background']),
      language: _language(json['language']),
      uiFontFamily: _family(json['uiFontFamily']),
      uiFontSize: _size(
        json['uiFontSize'],
        fallback: defaultUiFontSize,
        minimum: minUiFontSize,
        maximum: maxUiFontSize,
      ),
      terminalFontFamily: _family(json['terminalFontFamily']),
      terminalFontSize: _size(
        json['terminalFontSize'],
        fallback: defaultTerminalFontSize,
        minimum: minTerminalFontSize,
        maximum: maxTerminalFontSize,
      ),
      // Older vaults have no key at all; only an explicit true enables hints.
      showStatusBarHints: json['showStatusBarHints'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'preset': preset.id,
    'background': background.toJson(),
    'language': language,
    'uiFontFamily': uiFontFamily,
    'uiFontSize': uiFontSize,
    'terminalFontFamily': terminalFontFamily,
    'terminalFontSize': terminalFontSize,
    'showStatusBarHints': showStatusBarHints,
  };

  AppearanceSettings copyWith({
    AppearancePreset? preset,
    BackgroundSettings? background,
    String? language,
    String? uiFontFamily,
    bool clearUiFontFamily = false,
    double? uiFontSize,
    String? terminalFontFamily,
    bool clearTerminalFontFamily = false,
    double? terminalFontSize,
    bool? showStatusBarHints,
  }) => AppearanceSettings(
    preset: preset ?? this.preset,
    background: background ?? this.background,
    language: language ?? this.language,
    uiFontFamily: clearUiFontFamily
        ? null
        : (uiFontFamily ?? this.uiFontFamily),
    uiFontSize: uiFontSize ?? this.uiFontSize,
    terminalFontFamily: clearTerminalFontFamily
        ? null
        : (terminalFontFamily ?? this.terminalFontFamily),
    terminalFontSize: terminalFontSize ?? this.terminalFontSize,
    showStatusBarHints: showStatusBarHints ?? this.showStatusBarHints,
  );

  static String _language(Object? value) =>
      value is String && supportedLanguages.contains(value)
      ? value
      : systemLanguage;

  static String? _family(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static double _size(
    Object? value, {
    required double fallback,
    required double minimum,
    required double maximum,
  }) {
    if (value is! num || !value.isFinite) return fallback;
    return value.toDouble().clamp(minimum, maximum);
  }

  @override
  bool operator ==(Object other) =>
      other is AppearanceSettings &&
      other.preset == preset &&
      other.background == background &&
      other.language == language &&
      other.uiFontFamily == uiFontFamily &&
      other.uiFontSize == uiFontSize &&
      other.terminalFontFamily == terminalFontFamily &&
      other.terminalFontSize == terminalFontSize &&
      other.showStatusBarHints == showStatusBarHints;

  @override
  int get hashCode => Object.hash(
    preset,
    background,
    language,
    uiFontFamily,
    uiFontSize,
    terminalFontFamily,
    terminalFontSize,
    showStatusBarHints,
  );
}
