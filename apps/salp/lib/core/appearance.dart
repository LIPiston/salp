import 'dart:convert';

import 'shortcut_bindings.dart';
import 'background.dart';
import 'custom_theme.dart';
import 'shell_history.dart';

import 'package:flutter/foundation.dart';

enum AppearancePreset {
  carbonOrange('carbon-orange'),
  graphiteTeal('graphite-teal'),
  termiusBlueGray('termius-blue-gray'),
  nocturneAmber('nocturne-amber'),
  slateAzure('slate-azure'),
  dracula('dracula'),
  nord('nord'),
  catppuccin('catppuccin'),
  tokyoNight('tokyo-night'),
  gruvbox('gruvbox');

  const AppearancePreset(this.id);
  final String id;

  static AppearancePreset fromId(Object? value) => values.firstWhere(
    (preset) => preset.id == value,
    orElse: () => AppearancePreset.graphiteTeal,
  );
}

enum AppearanceThemeMode { light, dark, system }

enum TerminalAutocomplete { disabled, shellHistory }

const supportedTerminalEmulations = <String>[
  'xterm-256color',
  'xterm',
  'vt100',
];

/// Non-sensitive local preferences applied to the workbench appearance.
///
/// This object is persisted inside the encrypted vault but is deliberately
/// excluded from [Repository.syncEntries]. Empty font families mean "use the
/// platform default"; no font files are stored or downloaded.
@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.preset = AppearancePreset.carbonOrange,
    this.themeMode = AppearanceThemeMode.dark,
    this.customTheme,
    this.background = const BackgroundSettings(),
    this.language = systemLanguage,
    this.uiFontFamily,
    this.uiFontSize = defaultUiFontSize,
    this.terminalFontFamily,
    this.terminalFontSize = defaultTerminalFontSize,
    this.showStatusBarHints = false,
    this.autoReconnect = false,
    this.importShellHistory = false,
    this.autocompleteMode = TerminalAutocomplete.disabled,
    this.shellHistory = const [],
    this.copyOnSelect = false,
    this.rightClickPaste = false,
    this.bellSound = false,
    this.brightBold = false,
    this.terminalEmulation = 'xterm-256color',
    this.shortcuts = const {},
    this.shortcutPrefixMode = false,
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
  final AppearanceThemeMode themeMode;
  final CustomTheme? customTheme;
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

  final bool autoReconnect;
  final bool importShellHistory;
  final TerminalAutocomplete autocompleteMode;
  final List<String> shellHistory;
  final bool copyOnSelect;
  final bool rightClickPaste;
  final bool bellSound;
  final bool brightBold;
  final String terminalEmulation;
  final Map<String, dynamic> shortcuts;
  final bool shortcutPrefixMode;

  factory AppearanceSettings.fromJson(Object? json) {
    if (json is! Map) return const AppearanceSettings();
    return AppearanceSettings(
      preset: AppearancePreset.fromId(json['preset']),
      themeMode: AppearanceThemeMode.values.firstWhere(
        (mode) => mode.name == json['themeMode'],
        orElse: () => AppearanceThemeMode.dark,
      ),
      customTheme: _customTheme(json['customTheme']),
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
      autoReconnect: json['autoReconnect'] == true,
      importShellHistory: json['importShellHistory'] == true,
      autocompleteMode: _autocomplete(json['autocompleteMode']),
      shellHistory: _history(json['shellHistory']),
      copyOnSelect: json['copyOnSelect'] == true,
      rightClickPaste: json['rightClickPaste'] == true,
      bellSound: json['bellSound'] == true,
      brightBold: json['brightBold'] == true,
      terminalEmulation: _emulation(json['terminalEmulation']),
      shortcuts: json['shortcuts'] is Map
          ? Map<String, dynamic>.from(json['shortcuts'] as Map)
          : const {},
      shortcutPrefixMode: json['shortcutPrefixMode'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'preset': preset.id,
    'customTheme': customTheme?.toJson(),
    'themeMode': themeMode.name,
    'background': background.toJson(),
    'language': language,
    'uiFontFamily': uiFontFamily,
    'uiFontSize': uiFontSize,
    'terminalFontFamily': terminalFontFamily,
    'terminalFontSize': terminalFontSize,
    'showStatusBarHints': showStatusBarHints,
    'autoReconnect': autoReconnect,
    'importShellHistory': importShellHistory,
    'autocompleteMode': autocompleteMode.name,
    'shellHistory': shellHistory,
    'copyOnSelect': copyOnSelect,
    'rightClickPaste': rightClickPaste,
    'bellSound': bellSound,
    'brightBold': brightBold,
    'terminalEmulation': terminalEmulation,
    'shortcuts': shortcuts,
    'shortcutPrefixMode': shortcutPrefixMode,
  };

  AppearanceSettings copyWith({
    AppearancePreset? preset,
    AppearanceThemeMode? themeMode,
    CustomTheme? customTheme,
    bool clearCustomTheme = false,
    BackgroundSettings? background,
    String? language,
    String? uiFontFamily,
    bool clearUiFontFamily = false,
    double? uiFontSize,
    String? terminalFontFamily,
    bool clearTerminalFontFamily = false,
    double? terminalFontSize,
    bool? showStatusBarHints,
    bool? autoReconnect,
    bool? importShellHistory,
    TerminalAutocomplete? autocompleteMode,
    List<String>? shellHistory,
    bool? copyOnSelect,
    bool? rightClickPaste,
    bool? bellSound,
    bool? brightBold,
    String? terminalEmulation,
    Map<String, dynamic>? shortcuts,
    bool? shortcutPrefixMode,
  }) => AppearanceSettings(
    preset: preset ?? this.preset,
    themeMode: themeMode ?? this.themeMode,
    customTheme: clearCustomTheme ? null : (customTheme ?? this.customTheme),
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
    autoReconnect: autoReconnect ?? this.autoReconnect,
    importShellHistory: importShellHistory ?? this.importShellHistory,
    autocompleteMode: autocompleteMode ?? this.autocompleteMode,
    shellHistory: shellHistory ?? this.shellHistory,
    copyOnSelect: copyOnSelect ?? this.copyOnSelect,
    rightClickPaste: rightClickPaste ?? this.rightClickPaste,
    bellSound: bellSound ?? this.bellSound,
    brightBold: brightBold ?? this.brightBold,
    terminalEmulation: terminalEmulation ?? this.terminalEmulation,
    shortcuts: shortcuts ?? this.shortcuts,
    shortcutPrefixMode: shortcutPrefixMode ?? this.shortcutPrefixMode,
  );

  static CustomTheme? _customTheme(Object? value) {
    if (value == null) return null;
    try {
      return CustomTheme.fromJson(value);
    } on FormatException {
      return null;
    }
  }

  static TerminalAutocomplete _autocomplete(Object? value) =>
      value == TerminalAutocomplete.shellHistory.name
      ? TerminalAutocomplete.shellHistory
      : TerminalAutocomplete.disabled;

  static List<String> _history(Object? value) {
    if (value is! List) return const [];
    return ShellHistory.merge(const [], value.whereType<String>());
  }

  static String _emulation(Object? value) =>
      value is String && supportedTerminalEmulations.contains(value)
      ? value
      : 'xterm-256color';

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
      other.customTheme == customTheme &&
      other.themeMode == themeMode &&
      other.background == background &&
      other.language == language &&
      other.uiFontFamily == uiFontFamily &&
      other.uiFontSize == uiFontSize &&
      other.terminalFontFamily == terminalFontFamily &&
      other.terminalFontSize == terminalFontSize &&
      other.showStatusBarHints == showStatusBarHints &&
      other.autoReconnect == autoReconnect &&
      other.importShellHistory == importShellHistory &&
      other.autocompleteMode == autocompleteMode &&
      _listEquals(other.shellHistory, shellHistory) &&
      other.copyOnSelect == copyOnSelect &&
      other.rightClickPaste == rightClickPaste &&
      other.bellSound == bellSound &&
      other.brightBold == brightBold &&
      other.terminalEmulation == terminalEmulation &&
      other.shortcutPrefixMode == shortcutPrefixMode &&
      other._shortcutIdentity == _shortcutIdentity;

  @override
  int get hashCode => Object.hash(
    preset,
    customTheme,
    themeMode,
    background,
    language,
    uiFontFamily,
    uiFontSize,
    terminalFontFamily,
    terminalFontSize,
    showStatusBarHints,
    autoReconnect,
    importShellHistory,
    autocompleteMode,
    Object.hashAll(shellHistory),
    copyOnSelect,
    rightClickPaste,
    bellSound,
    brightBold,
    terminalEmulation,
    Object.hash(shortcutPrefixMode, _shortcutIdentity),
  );

  String get _shortcutIdentity {
    final ids = shortcuts.keys.toList()..sort();
    return jsonEncode({
      for (final id in ids)
        id: ShortcutBinding.fromJson(shortcuts[id]).identity,
    });
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
