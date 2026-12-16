import 'package:flutter/foundation.dart';

/// Portable local color overrides. Fonts, language and terminal preferences are
/// intentionally outside this format. Each mode has its own readable colors.
@immutable
class CustomTheme {
  CustomTheme({
    required this.name,
    required Map<String, int> dark,
    required Map<String, int> light,
  }) : dark = Map.unmodifiable(dark),
       light = Map.unmodifiable(light);

  final String name;
  final Map<String, int> dark;
  final Map<String, int> light;

  static const roles = {
    'seed',
    'background',
    'surface',
    'surfaceRaised',
    'surfaceHigh',
    'surfaceHighest',
    'separator',
    'outline',
    'text',
    'textSecondary',
    'textTertiary',
    'accent',
    'onAccent',
    'accentContainer',
    'onAccentContainer',
    'focus',
    'tabStrip',
  };

  factory CustomTheme.fromJson(Object? value) {
    if (value is! Map || value['format'] != 'salp-theme-v1') {
      throw const FormatException('Unsupported theme format');
    }
    final name = value['name'];
    if (name is! String || name.trim().isEmpty || name.length > 120) {
      throw const FormatException('Invalid theme name');
    }
    Map<String, int> colors(Object? value) {
      if (value is! Map ||
          value.length != roles.length ||
          !roles.every(value.containsKey)) {
        throw const FormatException('Missing theme colors');
      }
      return {for (final role in roles) role: _color(value[role])};
    }

    return CustomTheme(
      name: name.trim(),
      dark: colors(value['dark']),
      light: colors(value['light']),
    );
  }

  static int _color(Object? value) {
    if (value is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      throw const FormatException('Expected an opaque #RRGGBB color');
    }
    return 0xff000000 | int.parse(value.substring(1), radix: 16);
  }

  Map<String, Object> toJson() => {
    'format': 'salp-theme-v1',
    'name': name,
    'dark': _encode(dark),
    'light': _encode(light),
  };

  static Map<String, String> _encode(Map<String, int> colors) => {
    for (final entry in colors.entries)
      entry.key:
          '#${(entry.value & 0xffffff).toRadixString(16).padLeft(6, '0')}',
  };

  @override
  bool operator ==(Object other) =>
      other is CustomTheme &&
      name == other.name &&
      mapEquals(dark, other.dark) &&
      mapEquals(light, other.light);

  @override
  int get hashCode => Object.hash(
    name,
    Object.hashAll(roles.map((role) => dark[role])),
    Object.hashAll(roles.map((role) => light[role])),
  );
}
