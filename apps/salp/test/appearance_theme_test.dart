import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/ui/app_theme.dart';

double _linearChannel(double channel) => channel <= 0.04045
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double _relativeLuminance(Color color) =>
    0.2126 * _linearChannel(color.r) +
    0.7152 * _linearChannel(color.g) +
    0.0722 * _linearChannel(color.b);

double _contrastRatio(Color first, Color second) {
  final luminanceA = _relativeLuminance(first);
  final luminanceB = _relativeLuminance(second);
  return (math.max(luminanceA, luminanceB) + 0.05) /
      (math.min(luminanceA, luminanceB) + 0.05);
}

void main() {
  group('appearance presets', () {
    test('all three dark presets change primary and surface tokens', () {
      final expected = {
        AppearancePreset.graphiteTeal: (
          primary: const Color(0xff8ed8c7),
          surface: const Color(0xff141a1e),
          background: const Color(0xff0f1417),
        ),
        AppearancePreset.slateAzure: (
          primary: const Color(0xffa8c7fa),
          surface: const Color(0xff191b21),
          background: const Color(0xff111318),
        ),
        AppearancePreset.nocturneAmber: (
          primary: const Color(0xfff2c96d),
          surface: const Color(0xff201d18),
          background: const Color(0xff171511),
        ),
      };
      expect(
        expected.values.map((value) => value.primary).toSet(),
        hasLength(3),
      );
      for (final entry in expected.entries) {
        final theme = salpTheme(
          appearance: AppearanceSettings(preset: entry.key),
        );
        expect(theme.colorScheme.brightness, Brightness.dark);
        expect(theme.colorScheme.primary, entry.value.primary);
        expect(theme.colorScheme.surface, entry.value.surface);
        expect(theme.scaffoldBackgroundColor, entry.value.background);
      }
    });

    test('every preset keeps text and enabled input edges legible', () {
      for (final preset in AppearancePreset.values) {
        final theme = salpTheme(appearance: AppearanceSettings(preset: preset));
        final colors = theme.colorScheme;
        final input = theme.inputDecorationTheme;
        final border = (input.enabledBorder! as OutlineInputBorder).borderSide;
        expect(
          _contrastRatio(border.color, input.fillColor!),
          greaterThanOrEqualTo(3.0),
          reason: '$preset input border vs fill',
        );
        expect(
          _contrastRatio(border.color, theme.scaffoldBackgroundColor),
          greaterThanOrEqualTo(3.0),
          reason: '$preset input border vs scaffold',
        );
        expect(
          _contrastRatio(colors.onSurface, colors.surface),
          greaterThanOrEqualTo(4.5),
          reason: '$preset body text vs surface',
        );
      }
    });

    test('custom UI family, fallback and size scale the TextTheme', () {
      final theme = salpTheme(
        appearance: const AppearanceSettings(
          uiFontFamily: 'Fixture UI Font',
          uiFontSize: 18,
        ),
      );
      final body = theme.textTheme.bodyLarge!;
      expect(body.fontFamily, 'Fixture UI Font');
      expect(body.fontFamilyFallback, contains('Noto Sans'));
      expect(body.fontFamilyFallback, contains('sans-serif'));
      expect(body.fontSize, 18);
      expect(theme.textTheme.bodySmall!.fontSize, closeTo(12 * 18 / 14, 0.01));
      expect(theme.textTheme.titleLarge!.fontSize, closeTo(20 * 18 / 14, 0.01));
      expect(theme.textTheme.labelLarge!.fontFamily, 'Fixture UI Font');
      expect(theme.textTheme.labelLarge!.fontSize, 18);
    });

    test(
      'terminal style shares custom family, size and monospace fallback',
      () {
        final style = salpTerminalStyle(
          const AppearanceSettings(
            terminalFontFamily: 'Fixture Mono',
            terminalFontSize: 19,
          ),
        );
        expect(style.fontFamily, 'Fixture Mono');
        expect(style.fontFamilyFallback, contains('monospace'));
        expect(style.fontSize, 19);
        final defaults = salpTerminalStyle(const AppearanceSettings());
        expect(defaults.fontFamily, 'monospace');
        expect(defaults.fontFamilyFallback, contains('Noto Sans Mono'));
        expect(defaults.fontSize, 14);
      },
    );
  });
}
