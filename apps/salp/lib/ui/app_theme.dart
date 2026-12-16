import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../core/appearance.dart';
import '../core/custom_theme.dart';

/// Flat workbench surfaces, typography and control geometry.
abstract final class SalpTokens {
  // 4dp spacing grid.
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double space8 = 32;
  static const double space10 = 40;

  // Small corners keep adjacent panels visually continuous.
  static const double radiusXs = 2;
  static const double radiusSmall = 3;
  static const double radiusControl = 4;
  static const double radiusGroup = 4;
  static const double radiusPanel = 6;
  static const double radiusDialog = 8;
  static const double radiusBadge = 4;

  // Desktop density, with a 48dp touch target for compact/mobile layouts.
  static const double controlDesktop = 40;
  static const double controlTouch = 48;
  static const double rowDesktop = 48;
  static const double rowCompact = 40;
  static const double statusBar = 32;

  // Typography roles. Terminal sizing stays owned by the terminal widget.
  static const double displaySize = 28;
  static const double headlineSize = 24;
  static const double titleSize = 20;
  static const double bodySize = 14;
  static const double captionSize = 12;
  static const String monoFontFamily = 'monospace';

  /// Selected rows use a low-opacity primary container so text stays readable.
  static const double selectionAlpha = 0.35;

  // xterm blends selection over glyphs as well as the background. A lighter
  // overlay keeps Nord and Gruvbox selected text above 4.5:1 contrast.
  static const double terminalSelectionAlpha = 0.30;

  // Carbon surfaces and the active workspace accent.
  static const Color seed = Color(0xfff59145);
  static const Color background = Color(0xff0c0d0b);
  static const Color surface = Color(0xff141513);
  static const Color surfaceRaised = Color(0xff191a18);
  static const Color surfaceHigh = Color(0xff212220);
  static const Color surfaceHighest = Color(0xff2b2c29);
  static const Color separator = Color(0xff323330);
  static const Color outline = Color(0xff686966);
  static const Color text = Color(0xfffafafa);
  static const Color textSecondary = Color(0xffb3b4b1);
  static const Color textTertiary = Color(0xff999a97);

  static const Color accent = Color(0xfff59145);
  static const Color onAccent = Color(0xff241406);
  static const Color accentContainer = Color(0xff402818);
  static const Color onAccentContainer = Color(0xffffc08d);
  static const Color positive = Color(0xff8ed8c7);
  static const Color warning = Color(0xfff2c96d);
  static const Color negative = Color(0xffffb4ab);
  static const Color onNegative = Color(0xff690005);
  static const Color negativeContainer = Color(0xff572827);
  static const Color onNegativeContainer = Color(0xffffdad6);
  static const Color focus = Color(0xffffb67b);
}

const _uiFontFallback = <String>['Noto Sans CJK SC', 'Noto Sans', 'sans-serif'];
const _monoFontFallback = <String>[
  'Noto Sans Mono CJK SC',
  'Noto Sans Mono',
  'monospace',
];

@immutable
class SalpPalette {
  const SalpPalette({
    required this.seed,
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceHigh,
    required this.surfaceHighest,
    required this.separator,
    required this.outline,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.focus,
    required this.tabStrip,
  });

  final Color seed;
  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color surfaceHigh;
  final Color surfaceHighest;
  final Color separator;
  final Color outline;
  final Color text;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color onAccent;
  final Color accentContainer;
  final Color onAccentContainer;
  final Color focus;

  /// Continuous workbench tab-strip backdrop.
  final Color tabStrip;

  static SalpPalette forAppearance(
    AppearanceSettings appearance, {
    Brightness brightness = Brightness.dark,
  }) {
    final custom = appearance.customTheme;
    if (custom == null) {
      return forPreset(appearance.preset, brightness: brightness);
    }
    final colors = brightness == Brightness.dark ? custom.dark : custom.light;
    return SalpPalette(
      seed: Color(colors['seed']!),
      background: Color(colors['background']!),
      surface: Color(colors['surface']!),
      surfaceRaised: Color(colors['surfaceRaised']!),
      surfaceHigh: Color(colors['surfaceHigh']!),
      surfaceHighest: Color(colors['surfaceHighest']!),
      separator: Color(colors['separator']!),
      outline: Color(colors['outline']!),
      text: Color(colors['text']!),
      textSecondary: Color(colors['textSecondary']!),
      textTertiary: Color(colors['textTertiary']!),
      accent: Color(colors['accent']!),
      onAccent: Color(colors['onAccent']!),
      accentContainer: Color(colors['accentContainer']!),
      onAccentContainer: Color(colors['onAccentContainer']!),
      focus: Color(colors['focus']!),
      tabStrip: Color(colors['tabStrip']!),
    );
  }

  Map<String, int> toColors() => {
    'seed': seed.toARGB32(),
    'background': background.toARGB32(),
    'surface': surface.toARGB32(),
    'surfaceRaised': surfaceRaised.toARGB32(),
    'surfaceHigh': surfaceHigh.toARGB32(),
    'surfaceHighest': surfaceHighest.toARGB32(),
    'separator': separator.toARGB32(),
    'outline': outline.toARGB32(),
    'text': text.toARGB32(),
    'textSecondary': textSecondary.toARGB32(),
    'textTertiary': textTertiary.toARGB32(),
    'accent': accent.toARGB32(),
    'onAccent': onAccent.toARGB32(),
    'accentContainer': accentContainer.toARGB32(),
    'onAccentContainer': onAccentContainer.toARGB32(),
    'focus': focus.toARGB32(),
    'tabStrip': tabStrip.toARGB32(),
  };

  static CustomTheme exportTheme(AppearanceSettings appearance) => CustomTheme(
    name: appearance.customTheme?.name ?? appearance.preset.id,
    dark: forAppearance(appearance).toColors(),
    light: forAppearance(appearance, brightness: Brightness.light).toColors(),
  );

  static SalpPalette forPreset(
    AppearancePreset preset, {
    Brightness brightness = Brightness.dark,
  }) {
    final dark = switch (preset) {
      AppearancePreset.carbonOrange => carbonOrange,
      AppearancePreset.graphiteTeal => graphiteTeal,
      AppearancePreset.termiusBlueGray => termiusBlueGray,
      AppearancePreset.nocturneAmber => nocturneAmber,
      AppearancePreset.slateAzure => slateAzure,
      AppearancePreset.dracula => dracula,
      AppearancePreset.nord => nord,
      AppearancePreset.catppuccin => catppuccin,
      AppearancePreset.tokyoNight => tokyoNight,
      AppearancePreset.gruvbox => gruvbox,
    };
    if (brightness == Brightness.dark) return dark;
    if (preset == AppearancePreset.carbonOrange) {
      return const SalpPalette(
        seed: SalpTokens.seed,
        background: Color(0xffffffff),
        surface: Color(0xfffafafa),
        surfaceRaised: Color(0xfff5f5f5),
        surfaceHigh: Color(0xffededed),
        surfaceHighest: Color(0xffe4e4e4),
        separator: Color(0xffdedede),
        outline: Color(0xff808080),
        text: Color(0xff171815),
        textSecondary: Color(0xff51524f),
        textTertiary: Color(0xff656661),
        accent: Color(0xffa44306),
        onAccent: Color(0xffffffff),
        accentContainer: Color(0xffffeadb),
        onAccentContainer: Color(0xff733000),
        focus: Color(0xffa44306),
        tabStrip: Color(0xfffafafa),
      );
    }
    final light = ColorScheme.fromSeed(
      seedColor: dark.seed,
      brightness: Brightness.light,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
    return SalpPalette(
      seed: dark.seed,
      background: light.surfaceContainerLowest,
      surface: light.surfaceContainerLow,
      surfaceRaised: light.surfaceContainer,
      surfaceHigh: light.surfaceContainerHigh,
      surfaceHighest: light.surfaceContainerHighest,
      separator: light.outlineVariant,
      outline: light.outline,
      text: light.onSurface,
      textSecondary: light.onSurfaceVariant,
      textTertiary: light.onSurfaceVariant,
      accent: light.primary,
      onAccent: light.onPrimary,
      accentContainer: light.primaryContainer,
      onAccentContainer: light.onPrimaryContainer,
      focus: light.primary,
      tabStrip: light.surfaceContainerHigh,
    );
  }

  static const carbonOrange = SalpPalette(
    seed: SalpTokens.seed,
    background: SalpTokens.background,
    surface: SalpTokens.surface,
    surfaceRaised: SalpTokens.surfaceRaised,
    surfaceHigh: SalpTokens.surfaceHigh,
    surfaceHighest: SalpTokens.surfaceHighest,
    separator: SalpTokens.separator,
    outline: SalpTokens.outline,
    text: SalpTokens.text,
    textSecondary: SalpTokens.textSecondary,
    textTertiary: SalpTokens.textTertiary,
    accent: SalpTokens.accent,
    onAccent: SalpTokens.onAccent,
    accentContainer: SalpTokens.accentContainer,
    onAccentContainer: SalpTokens.onAccentContainer,
    focus: SalpTokens.focus,
    tabStrip: SalpTokens.surface,
  );

  static const graphiteTeal = SalpPalette(
    seed: Color(0xff6bb9aa),
    background: Color(0xff0f1417),
    surface: Color(0xff141a1e),
    surfaceRaised: Color(0xff1b2327),
    surfaceHigh: Color(0xff242e33),
    surfaceHighest: Color(0xff303b40),
    separator: Color(0xff354146),
    outline: Color(0xff8b999d),
    text: Color(0xffe3e9ea),
    textSecondary: Color(0xffb5c0c3),
    textTertiary: Color(0xff96a3a7),
    accent: Color(0xff8ed8c7),
    onAccent: Color(0xff07382f),
    accentContainer: Color(0xff27564d),
    onAccentContainer: Color(0xffb8f2e2),
    focus: Color(0xffa8ecdb),
    tabStrip: Color(0xff0f1417),
  );

  /// Termius blue-gray direction from the approved token sheet. The accent
  /// roles intentionally match [slateAzure]; only the surface ladder and the
  /// continuous tab-strip backdrop change.
  static const termiusBlueGray = SalpPalette(
    seed: Color(0xff7ea9e6),
    background: Color(0xff1c2030),
    surface: Color(0xff25293b),
    surfaceRaised: Color(0xff2c3044),
    surfaceHigh: Color(0xff34394f),
    surfaceHighest: Color(0xff3d425b),
    separator: Color(0xff454a57),
    outline: Color(0xff9aa3b5),
    text: Color(0xffe7e9ef),
    textSecondary: Color(0xffb9beca),
    textTertiary: Color(0xffb9beca),
    accent: Color(0xffa8c7fa),
    onAccent: Color(0xff0b305f),
    accentContainer: Color(0xff2e4a6e),
    onAccentContainer: Color(0xffd5e3ff),
    focus: Color(0xffc6daff),
    tabStrip: Color(0xff171a28),
  );

  static const slateAzure = SalpPalette(
    seed: Color(0xff7ea9e6),
    background: Color(0xff111318),
    surface: Color(0xff191b21),
    surfaceRaised: Color(0xff22242b),
    surfaceHigh: Color(0xff2c2f37),
    surfaceHighest: Color(0xff383c46),
    separator: Color(0xff454a57),
    outline: Color(0xff9aa3b5),
    text: Color(0xffe7e9ef),
    textSecondary: Color(0xffb9beca),
    textTertiary: Color(0xff9aa3b5),
    accent: Color(0xffa8c7fa),
    onAccent: Color(0xff0b305f),
    accentContainer: Color(0xff2e4a6e),
    onAccentContainer: Color(0xffd5e3ff),
    focus: Color(0xffc6daff),
    tabStrip: Color(0xff111318),
  );

  static const nocturneAmber = SalpPalette(
    seed: Color(0xffd9af58),
    background: Color(0xff171511),
    surface: Color(0xff201d18),
    surfaceRaised: Color(0xff2a261f),
    surfaceHigh: Color(0xff353027),
    surfaceHighest: Color(0xff423c31),
    separator: Color(0xff514a3d),
    outline: Color(0xffb0a48f),
    text: Color(0xffeee8dd),
    textSecondary: Color(0xffc9beac),
    textTertiary: Color(0xffa99c87),
    accent: Color(0xfff2c96d),
    onAccent: Color(0xff3d2d00),
    accentContainer: Color(0xff5a4720),
    onAccentContainer: Color(0xffffe5a6),
    focus: Color(0xffffe4a0),
    tabStrip: Color(0xff171511),
  );

  static const dracula = SalpPalette(
    seed: Color(0xffbd93f9),
    background: Color(0xff282a36),
    surface: Color(0xff30323f),
    surfaceRaised: Color(0xff383a48),
    surfaceHigh: Color(0xff44475a),
    surfaceHighest: Color(0xff505267),
    separator: Color(0xff6272a4),
    outline: Color(0xffbdc0d0),
    text: Color(0xfff8f8f2),
    textSecondary: Color(0xffc6c7d1),
    textTertiary: Color(0xffa9abb9),
    accent: Color(0xffbd93f9),
    onAccent: Color(0xff282a36),
    accentContainer: Color(0xff55466f),
    onAccentContainer: Color(0xffeadcff),
    focus: Color(0xffff79c6),
    tabStrip: Color(0xff21222c),
  );
  static const nord = SalpPalette(
    seed: Color(0xff88c0d0),
    background: Color(0xff2e3440),
    surface: Color(0xff353c49),
    surfaceRaised: Color(0xff3b4252),
    surfaceHigh: Color(0xff434c5e),
    surfaceHighest: Color(0xff4c566a),
    separator: Color(0xff616e85),
    outline: Color(0xffaeb9ca),
    text: Color(0xffeceff4),
    textSecondary: Color(0xffd8dee9),
    textTertiary: Color(0xffb8c2d3),
    accent: Color(0xff88c0d0),
    onAccent: Color(0xff263238),
    accentContainer: Color(0xff3c5964),
    onAccentContainer: Color(0xffd8f4fb),
    focus: Color(0xff8fbcbb),
    tabStrip: Color(0xff272d38),
  );
  static const catppuccin = SalpPalette(
    seed: Color(0xffcba6f7),
    background: Color(0xff1e1e2e),
    surface: Color(0xff242436),
    surfaceRaised: Color(0xff313244),
    surfaceHigh: Color(0xff45475a),
    surfaceHighest: Color(0xff585b70),
    separator: Color(0xff6c7086),
    outline: Color(0xffa6adc8),
    text: Color(0xffcdd6f4),
    textSecondary: Color(0xffbac2de),
    textTertiary: Color(0xffa6adc8),
    accent: Color(0xffcba6f7),
    onAccent: Color(0xff1e1e2e),
    accentContainer: Color(0xff514568),
    onAccentContainer: Color(0xfff1e5ff),
    focus: Color(0xfff5c2e7),
    tabStrip: Color(0xff181825),
  );
  static const tokyoNight = SalpPalette(
    seed: Color(0xff7aa2f7),
    background: Color(0xff1a1b26),
    surface: Color(0xff20212e),
    surfaceRaised: Color(0xff24283b),
    surfaceHigh: Color(0xff292e42),
    surfaceHighest: Color(0xff363b54),
    separator: Color(0xff414868),
    outline: Color(0xffa9b1d6),
    text: Color(0xffc0caf5),
    textSecondary: Color(0xffa9b1d6),
    textTertiary: Color(0xff9aa5ce),
    accent: Color(0xff7aa2f7),
    onAccent: Color(0xff16161e),
    accentContainer: Color(0xff344574),
    onAccentContainer: Color(0xffdce5ff),
    focus: Color(0xffbb9af7),
    tabStrip: Color(0xff16161e),
  );
  static const gruvbox = SalpPalette(
    seed: Color(0xfffabd2f),
    background: Color(0xff282828),
    surface: Color(0xff32302f),
    surfaceRaised: Color(0xff3c3836),
    surfaceHigh: Color(0xff504945),
    surfaceHighest: Color(0xff665c54),
    separator: Color(0xff7c6f64),
    outline: Color(0xffbdae93),
    text: Color(0xffebdbb2),
    textSecondary: Color(0xffd5c4a1),
    textTertiary: Color(0xffbdae93),
    accent: Color(0xfffabd2f),
    onAccent: Color(0xff282828),
    accentContainer: Color(0xff66501f),
    onAccentContainer: Color(0xffffe6a6),
    focus: Color(0xfffe8019),
    tabStrip: Color(0xff1d2021),
  );
}

TextTheme _buildTextTheme(AppearanceSettings appearance) {
  final scale = appearance.uiFontSize / AppearanceSettings.defaultUiFontSize;
  final family = appearance.uiFontFamily;
  final fallback = family == null ? null : _uiFontFallback;
  TextStyle style({
    required double size,
    required double lineHeight,
    FontWeight? fontWeight,
    double? letterSpacing,
  }) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontSize: size * scale,
    height: lineHeight / size,
    fontWeight: fontWeight,
    letterSpacing: letterSpacing == null ? null : letterSpacing * scale,
  );
  return TextTheme(
    displaySmall: style(
      size: SalpTokens.displaySize,
      lineHeight: 36,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
    ),
    headlineSmall: style(
      size: SalpTokens.headlineSize,
      lineHeight: 32,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.1,
    ),
    titleLarge: style(
      size: SalpTokens.titleSize,
      lineHeight: 28,
      fontWeight: FontWeight.w600,
    ),
    titleSmall: style(size: 14, lineHeight: 20, fontWeight: FontWeight.w600),
    titleMedium: style(
      size: SalpTokens.bodySize,
      lineHeight: 20,
      fontWeight: FontWeight.w500,
    ),
    bodyLarge: style(size: SalpTokens.bodySize, lineHeight: 20),
    bodyMedium: style(size: SalpTokens.bodySize, lineHeight: 20),
    bodySmall: style(size: SalpTokens.captionSize, lineHeight: 16),
    labelLarge: style(
      size: SalpTokens.bodySize,
      lineHeight: 20,
      fontWeight: FontWeight.w500,
    ),
    labelMedium: style(
      size: SalpTokens.captionSize,
      lineHeight: 16,
      fontWeight: FontWeight.w500,
    ),
    labelSmall: style(size: 11, lineHeight: 16, fontWeight: FontWeight.w500),
  );
}

TerminalStyle salpTerminalStyle(AppearanceSettings appearance) => TerminalStyle(
  fontSize: appearance.terminalFontSize,
  fontFamily: appearance.terminalFontFamily ?? SalpTokens.monoFontFamily,
  fontFamilyFallback: _monoFontFallback,
);

TerminalTheme salpTerminalTheme(
  AppearanceSettings appearance, {
  Brightness brightness = Brightness.dark,
}) {
  final palette = SalpPalette.forAppearance(appearance, brightness: brightness);
  const ansi = TerminalThemes.defaultTheme;
  return TerminalTheme(
    cursor: palette.accent,
    // xterm paints this over glyphs too; keep the highlight translucent.
    selection: palette.accent.withValues(
      alpha: SalpTokens.terminalSelectionAlpha,
    ),
    foreground: palette.text,
    background: appearance.background.applies(true)
        ? const Color(0x00000000)
        : palette.background,
    black: ansi.black,
    red: ansi.red,
    green: ansi.green,
    yellow: ansi.yellow,
    blue: ansi.blue,
    magenta: ansi.magenta,
    cyan: ansi.cyan,
    white: ansi.white,
    brightBlack: ansi.brightBlack,
    brightRed: ansi.brightRed,
    brightGreen: ansi.brightGreen,
    brightYellow: ansi.brightYellow,
    brightBlue: ansi.brightBlue,
    brightMagenta: ansi.brightMagenta,
    brightCyan: ansi.brightCyan,
    brightWhite: ansi.brightWhite,
    searchHitBackground: ansi.searchHitBackground,
    searchHitBackgroundCurrent: ansi.searchHitBackgroundCurrent,
    searchHitForeground: ansi.searchHitForeground,
    brightBold: appearance.brightBold,
  );
}

/// Builds the salp Material 3 Expressive theme.
///
/// Component variants are opted in explicitly because `material_ui` 1.11.1
/// has no global Expressive switch. Only components that expose a
/// [StyleVariant] are opted in here.
ThemeData salpTheme({
  bool touch = false,
  Brightness brightness = Brightness.dark,
  AppearanceSettings appearance = const AppearanceSettings(),
}) {
  final palette = SalpPalette.forAppearance(appearance, brightness: brightness);
  final textTheme = _buildTextTheme(appearance);
  final colors =
      ColorScheme.fromSeed(
        seedColor: palette.seed,
        brightness: brightness,
        dynamicSchemeVariant: brightness == Brightness.dark
            ? DynamicSchemeVariant.expressive
            : DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        primary: palette.accent,
        onPrimary: palette.onAccent,
        primaryContainer: palette.accentContainer,
        onPrimaryContainer: palette.onAccentContainer,
        secondary: palette.accent,
        onSecondary: palette.onAccent,
        secondaryContainer: palette.surfaceHighest,
        onSecondaryContainer: palette.text,
        error: brightness == Brightness.dark ? SalpTokens.negative : null,
        onError: brightness == Brightness.dark ? SalpTokens.onNegative : null,
        errorContainer: brightness == Brightness.dark
            ? SalpTokens.negativeContainer
            : null,
        onErrorContainer: brightness == Brightness.dark
            ? SalpTokens.onNegativeContainer
            : null,
        surface: palette.surface,
        surfaceDim: palette.background,
        surfaceBright: palette.surfaceHighest,
        surfaceContainerLowest: palette.background,
        surfaceContainerLow: palette.surface,
        surfaceContainer: palette.surfaceRaised,
        surfaceContainerHigh: palette.surfaceHigh,
        surfaceContainerHighest: palette.surfaceHighest,
        onSurface: palette.text,
        onSurfaceVariant: palette.textSecondary,
        outline: palette.outline,
        outlineVariant: palette.separator,
        inverseSurface: palette.text,
        onInverseSurface: palette.background,
        inversePrimary: palette.accentContainer,
        surfaceTint: Colors.transparent,
      );
  final controlHeight = touch
      ? SalpTokens.controlTouch
      : SalpTokens.controlDesktop;
  final compactShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
  );
  final buttonStyle = ButtonStyle(
    elevation: const WidgetStatePropertyAll(0),
    minimumSize: WidgetStatePropertyAll(Size(0, controlHeight)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: SalpTokens.space3),
    ),
    shape: WidgetStatePropertyAll(compactShape),
    textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
  );
  final iconStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size.square(controlHeight)),
    iconSize: const WidgetStatePropertyAll(20),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
      ),
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colors,
    scaffoldBackgroundColor: palette.background,
    visualDensity: touch ? VisualDensity.standard : VisualDensity.compact,
    materialTapTargetSize: touch
        ? MaterialTapTargetSize.padded
        : MaterialTapTargetSize.shrinkWrap,
    textTheme: textTheme,
    splashFactory: NoSplash.splashFactory,
    chipTheme: ChipThemeData(
      shape: compactShape,
      side: BorderSide(color: colors.outlineVariant),
      backgroundColor: colors.surface,
      selectedColor: colors.primaryContainer,
      labelStyle: textTheme.labelMedium?.copyWith(color: colors.onSurface),
      checkmarkColor: colors.primary,
      elevation: 0,
      pressElevation: 0,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.surfaceContainer,
      elevation: 0,
      shape: compactShape.copyWith(
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      isDense: true,
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: SalpTokens.space3,
        vertical: SalpTokens.space3,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
        borderSide: BorderSide(color: colors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
        borderSide: BorderSide(color: colors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
        borderSide: BorderSide(color: colors.error, width: 2),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      variant: StyleVariant.material3Expressive,
      style: buttonStyle,
    ),
    iconButtonTheme: IconButtonThemeData(
      variant: StyleVariant.material3Expressive,
      style: iconStyle,
    ),
    filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
    textButtonTheme: TextButtonThemeData(style: buttonStyle),
    listTileTheme: ListTileThemeData(
      shape: compactShape,
      selectedColor: colors.onSurface,
      iconColor: colors.onSurfaceVariant,
      selectedTileColor: colors.primaryContainer.withValues(
        alpha: SalpTokens.selectionAlpha,
      ),
      titleTextStyle: textTheme.bodyLarge?.copyWith(
        color: colors.onSurface,
        fontWeight: FontWeight.w500,
      ),
      subtitleTextStyle: textTheme.bodySmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: SalpTokens.space4,
        vertical: SalpTokens.space1,
      ),
      minVerticalPadding: SalpTokens.space2,
      minTileHeight: touch ? 56 : SalpTokens.rowDesktop,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
        side: BorderSide(color: colors.outlineVariant),
      ),
      titleTextStyle: textTheme.titleLarge?.copyWith(color: colors.onSurface),
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        SalpTokens.space6,
        0,
        SalpTokens.space6,
        SalpTokens.space5,
      ),
    ),
    cardTheme: CardThemeData(
      color: colors.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      padding: const EdgeInsets.symmetric(
        horizontal: SalpTokens.space3,
        vertical: SalpTokens.space2,
      ),
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(SalpTokens.radiusSmall),
        border: Border.all(color: colors.outlineVariant),
      ),
      textStyle: textTheme.labelMedium?.copyWith(
        color: colors.onSurface,
        fontWeight: FontWeight.w400,
      ),
      waitDuration: const Duration(milliseconds: 350),
    ),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colors.surfaceContainerHigh,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: colors.onSurface),
      actionTextColor: colors.primary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
      ),
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.primary,
      linearTrackColor: colors.surfaceContainerHighest,
      linearMinHeight: 3,
      borderRadius: BorderRadius.circular(SalpTokens.radiusXs),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusXs),
      ),
      side: BorderSide(color: colors.outline),
    ),
  );
}
