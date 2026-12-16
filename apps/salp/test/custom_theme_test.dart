import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/custom_theme.dart';
import 'package:salp/ui/app_theme.dart';

void main() {
  test('portable themes round-trip every preset in both modes', () {
    for (final preset in AppearancePreset.values) {
      final appearance = AppearanceSettings(preset: preset);
      final custom = CustomTheme.fromJson(
        SalpPalette.exportTheme(appearance).toJson(),
      );
      final restored = AppearanceSettings.fromJson(
        appearance.copyWith(customTheme: custom).toJson(),
      );
      expect(restored.customTheme, custom);
      expect(restored, appearance.copyWith(customTheme: custom));
      expect(
        restored.hashCode,
        appearance.copyWith(customTheme: custom).hashCode,
      );
      for (final brightness in Brightness.values) {
        final expected = salpTheme(
          appearance: appearance,
          brightness: brightness,
        );
        final actual = salpTheme(appearance: restored, brightness: brightness);
        expect(actual.colorScheme, expected.colorScheme);
        expect(
          actual.scaffoldBackgroundColor,
          expected.scaffoldBackgroundColor,
        );
        final terminal = salpTerminalTheme(restored, brightness: brightness);
        expect(terminal.background, expected.scaffoldBackgroundColor);
        expect(terminal.foreground, expected.colorScheme.onSurface);
        expect(terminal.cursor, expected.colorScheme.primary);
      }
    }
  });

  test('custom colors apply independently for dark and light', () {
    final base = SalpPalette.exportTheme(const AppearanceSettings());
    final custom = CustomTheme.fromJson({
      ...base.toJson(),
      'dark': {...(base.toJson()['dark']! as Map), 'accent': '#aabbcc'},
      'light': {...(base.toJson()['light']! as Map), 'accent': '#123456'},
    });
    final appearance = AppearanceSettings(
      customTheme: custom,
      uiFontSize: 18,
      language: 'en',
      brightBold: true,
    );
    expect(
      salpTheme(appearance: appearance).colorScheme.primary,
      const Color(0xffaabbcc),
    );
    expect(
      salpTheme(
        appearance: appearance,
        brightness: Brightness.light,
      ).colorScheme.primary,
      const Color(0xff123456),
    );
    expect(salpTheme(appearance: appearance).textTheme.bodyLarge!.fontSize, 18);
    expect(
      appearance.copyWith(themeMode: AppearanceThemeMode.light).customTheme,
      custom,
    );
    expect(appearance.copyWith(clearCustomTheme: true).customTheme, isNull);
  });

  test('invalid custom imports fail instead of partially applying colors', () {
    final json = SalpPalette.exportTheme(const AppearanceSettings()).toJson();
    for (final invalid in [
      null,
      [],
      {},
      {...json, 'format': 'other'},
      {...json, 'name': ''},
      {...json, 'light': {}},
      {
        ...json,
        'dark': {...(json['dark']! as Map), 'accent': '#00112233'},
      },
      {
        ...json,
        'dark': {...(json['dark']! as Map), 'accent': 42},
      },
      {
        ...json,
        'dark': {...(json['dark']! as Map), 'typo': '#123456'},
      },
    ]) {
      expect(() => CustomTheme.fromJson(invalid), throwsFormatException);
      expect(
        AppearanceSettings.fromJson({'customTheme': invalid}).customTheme,
        isNull,
      );
    }
  });
}
