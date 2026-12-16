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
    test('every dark preset maps its accent and surface tokens', () {
      final expected = {
        AppearancePreset.carbonOrange: (
          primary: const Color(0xfff59145),
          surface: const Color(0xff141513),
          background: const Color(0xff0c0d0b),
        ),
        AppearancePreset.graphiteTeal: (
          primary: const Color(0xff8ed8c7),
          surface: const Color(0xff141a1e),
          background: const Color(0xff0f1417),
        ),
        AppearancePreset.termiusBlueGray: (
          primary: const Color(0xffa8c7fa),
          surface: const Color(0xff25293b),
          background: const Color(0xff1c2030),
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
        AppearancePreset.dracula: (
          primary: const Color(0xffbd93f9),
          surface: const Color(0xff30323f),
          background: const Color(0xff282a36),
        ),
        AppearancePreset.nord: (
          primary: const Color(0xff88c0d0),
          surface: const Color(0xff353c49),
          background: const Color(0xff2e3440),
        ),
        AppearancePreset.catppuccin: (
          primary: const Color(0xffcba6f7),
          surface: const Color(0xff242436),
          background: const Color(0xff1e1e2e),
        ),
        AppearancePreset.tokyoNight: (
          primary: const Color(0xff7aa2f7),
          surface: const Color(0xff20212e),
          background: const Color(0xff1a1b26),
        ),
        AppearancePreset.gruvbox: (
          primary: const Color(0xfffabd2f),
          surface: const Color(0xff32302f),
          background: const Color(0xff282828),
        ),
      };
      expect(expected.keys.toSet(), AppearancePreset.values.toSet());
      expect(
        expected.values.map((value) => value.background).toSet(),
        hasLength(10),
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

    test('termius blue-gray keeps the approved tab-strip token', () {
      final palette = SalpPalette.forPreset(AppearancePreset.termiusBlueGray);
      expect(palette.background, const Color(0xff1c2030));
      expect(palette.surface, const Color(0xff25293b));
      expect(palette.surfaceRaised, const Color(0xff2c3044));
      expect(palette.surfaceHigh, const Color(0xff34394f));
      expect(palette.surfaceHighest, const Color(0xff3d425b));
      expect(palette.tabStrip, const Color(0xff171a28));
      expect(palette.text, const Color(0xffe7e9ef));
      expect(palette.textSecondary, const Color(0xffb9beca));
      expect(palette.textTertiary, const Color(0xffb9beca));
      expect(palette.separator, const Color(0xff454a57));
      expect(palette.outline, const Color(0xff9aa3b5));
      expect(palette.accent, const Color(0xffa8c7fa));
      expect(palette.onAccent, const Color(0xff0b305f));
      expect(palette.accentContainer, const Color(0xff2e4a6e));
      expect(palette.focus, const Color(0xffc6daff));
    });

    test('preset ids round-trip and unknown ids keep the legacy default', () {
      final termius = AppearanceSettings.fromJson({
        'preset': 'termius-blue-gray',
      });
      expect(termius.preset, AppearancePreset.termiusBlueGray);
      expect(termius.toJson()['preset'], 'termius-blue-gray');
      for (final preset in AppearancePreset.values) {
        final restored = AppearanceSettings.fromJson({'preset': preset.id});
        expect(restored.preset, preset);
        expect(restored.toJson()['preset'], preset.id);
      }
      expect(
        AppearanceSettings.fromJson(const <String, Object?>{}).preset,
        AppearancePreset.graphiteTeal,
      );
      expect(
        AppearanceSettings.fromJson({'preset': 'violet-unknown'}).preset,
        AppearancePreset.graphiteTeal,
      );
    });

    test('language defaults to system and rejects unsupported ids', () {
      expect(
        AppearanceSettings.fromJson(const <String, Object?>{}).language,
        AppearanceSettings.systemLanguage,
      );
      expect(AppearanceSettings.fromJson({'language': 'zh'}).language, 'zh');
      expect(
        AppearanceSettings.fromJson({'language': 'fr'}).language,
        AppearanceSettings.systemLanguage,
      );
      expect(
        const AppearanceSettings(language: 'en').toJson()['language'],
        'en',
      );
    });

    test('every preset keeps text and enabled input edges legible', () {
      for (final preset in AppearancePreset.values) {
        for (final brightness in Brightness.values) {
          final theme = salpTheme(
            appearance: AppearanceSettings(preset: preset),
            brightness: brightness,
          );
          final colors = theme.colorScheme;
          final input = theme.inputDecorationTheme;
          final border =
              (input.enabledBorder! as OutlineInputBorder).borderSide;
          expect(
            _contrastRatio(border.color, input.fillColor!),
            greaterThanOrEqualTo(3.0),
            reason: '$preset $brightness input border vs fill',
          );
          expect(
            _contrastRatio(border.color, theme.scaffoldBackgroundColor),
            greaterThanOrEqualTo(3.0),
            reason: '$preset $brightness input border vs scaffold',
          );
          expect(
            _contrastRatio(colors.onSurface, colors.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$preset $brightness body text vs surface',
          );
        }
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

  group('theme density', () {
    test('desktop and touch controls keep 40/48 targets', () {
      final desktop = salpTheme();
      expect(desktop.materialTapTargetSize, MaterialTapTargetSize.shrinkWrap);
      expect(desktop.visualDensity, VisualDensity.compact);
      expect(
        desktop.filledButtonTheme.style!.minimumSize!.resolve({})!.height,
        SalpTokens.controlDesktop,
      );
      expect(
        desktop.iconButtonTheme.style!.minimumSize!.resolve({})!.height,
        SalpTokens.controlDesktop,
      );

      final touch = salpTheme(touch: true);
      expect(touch.materialTapTargetSize, MaterialTapTargetSize.padded);
      expect(touch.visualDensity, VisualDensity.standard);
      expect(
        touch.filledButtonTheme.style!.minimumSize!.resolve({})!.height,
        SalpTokens.controlTouch,
      );
      expect(
        touch.iconButtonTheme.style!.minimumSize!.resolve({})!.height,
        SalpTokens.controlTouch,
      );
    });
  });
}
