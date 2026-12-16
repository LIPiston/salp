import 'package:flutter_test/flutter_test.dart';

import 'package:salp/core/appearance.dart';
import 'package:salp/core/shortcut_bindings.dart';

void main() {
  test('bindings round trip and detect normalized conflicts', () {
    final original = ShortcutBindings(
      bindings: {
        'copy': const ShortcutBinding(['Ctrl + Shift + C']),
      },
      prefixMode: true,
    );
    final restored = ShortcutBindings.decode(original.encode());
    expect(restored.prefixMode, isTrue);
    expect(
      restored.conflicts(
        'paste',
        const ShortcutBinding(['C', 'Shift', 'control']),
      ),
      ['copy'],
    );
    expect(
      restored.conflicts('copy', const ShortcutBinding(['Ctrl+Shift+C'])),
      isEmpty,
    );
    expect(
      const ShortcutBinding(['Alt', 'Arrow Left']).identity,
      const ShortcutBinding(['Alt', '←']).identity,
    );
  });

  test(
    'overrides replace alternatives and restore preserves other preferences',
    () {
      final original = ShortcutBindings(prefixMode: true)
          .withBinding('refresh', const ShortcutBinding(['Ctrl', 'Y']));
      const defaults = [
        ['F5'],
        ['Ctrl', 'R'],
      ];
      expect(
        original.alternatives('refresh', defaults).map((b) => b.identity),
        ['ctrl+y'],
      );
      final restored = original.withBinding('refresh', null);
      expect(restored.prefixMode, isTrue);
      expect(
        restored.alternatives('refresh', defaults).map((b) => b.identity),
        ['f5', 'ctrl+r'],
      );
    },
  );

  test('invalid saved preferences fall back without losing valid bindings', () {
    expect(ShortcutBindings.decode('{broken').bindings, isEmpty);
    final restored = ShortcutBindings.fromJson({
      'bindings': {
        'bad': 7,
        'empty': {'chords': []},
        'copy': {
          'chords': ['Ctrl', 'C'],
        },
      },
    });
    expect(restored.bindings.keys, ['copy']);
  });

  test(
    'appearance equality publishes shortcut-only changes and round trips',
    () {
      const initial = AppearanceSettings();
      final changed = initial.copyWith(
        shortcuts: {
          'copy': {
            'chords': ['Ctrl', 'Shift', 'Y'],
          },
        },
      );
      expect(changed, isNot(initial));
      expect(initial.copyWith(shortcutPrefixMode: true), isNot(initial));
      final restored = AppearanceSettings.fromJson(changed.toJson());
      expect(restored, changed);
      expect(restored.hashCode, changed.hashCode);
      expect(changed.copyWith(shortcuts: {}), initial);
    },
  );
}
