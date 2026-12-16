import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

class ShortcutBinding {
  const ShortcutBinding(this.chords);

  /// One chord, represented by its key names. Legacy joined chords also load.
  final List<String> chords;
  String get identity => normalize(chords.join('+'));
  static String normalize(String chord) {
    final parts =
        chord
            .toLowerCase()
            .replaceAll('arrow left', '←')
            .replaceAll('arrow right', '→')
            .replaceAll('arrow up', '↑')
            .replaceAll('arrow down', '↓')
            .replaceAll(RegExp(r'\s+'), '')
            .replaceAll('control', 'ctrl')
            .replaceAll('escape', 'esc')
            .replaceAll('meta', 'cmd')
            .split('+')
            .toSet()
            .toList()
          ..sort();
    return parts.join('+');
  }

  Map<String, Object> toJson() => {'chords': chords};
  factory ShortcutBinding.fromJson(Object? json) => ShortcutBinding(
    json is Map && json['chords'] is List
        ? (json['chords'] as List).whereType<String>().toList()
        : const [],
  );
  static ShortcutBinding? record(KeyEvent event, HardwareKeyboard keyboard) {
    if (event is! KeyDownEvent || _modifiers.contains(event.logicalKey)) {
      return null;
    }
    final label = event.logicalKey == LogicalKeyboardKey.space
        ? 'Space'
        : event.logicalKey == LogicalKeyboardKey.numpadEnter
        ? 'Enter'
        : event.logicalKey.keyLabel;
    if (label.isEmpty) return null;
    return ShortcutBinding([
      if (keyboard.isControlPressed) 'Ctrl',
      if (keyboard.isMetaPressed) 'Cmd',
      if (keyboard.isAltPressed) 'Alt',
      if (keyboard.isShiftPressed) 'Shift',
      label == 'Escape' ? 'Esc' : label,
    ]);
  }

  static final _modifiers = {
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
  };
}

class ShortcutBindings {
  ShortcutBindings({
    Map<String, ShortcutBinding>? bindings,
    this.prefixMode = false,
  }) : bindings = Map.unmodifiable(bindings ?? const {});
  final Map<String, ShortcutBinding> bindings;
  final bool prefixMode;
  ShortcutBinding? bindingFor(String id, List<List<String>> defaults) =>
      bindings[id] ??
      (defaults.isEmpty ? null : ShortcutBinding(defaults.first));
  List<ShortcutBinding> alternatives(String id, List<List<String>> defaults) =>
      bindings.containsKey(id)
      ? [bindings[id]!]
      : defaults.map(ShortcutBinding.new).toList();
  static ShortcutBindings fromJson(Object? json) {
    if (json is! Map) return ShortcutBindings();
    final raw = json['bindings'];
    return ShortcutBindings(
      prefixMode: json['prefixMode'] == true,
      bindings: raw is Map
          ? {
              for (final e in raw.entries)
                if (ShortcutBinding.fromJson(e.value).chords.isNotEmpty)
                  e.key.toString(): ShortcutBinding.fromJson(e.value),
            }
          : const {},
    );
  }

  bool matches(
    String id,
    List<List<String>> defaults,
    KeyEvent event,
    HardwareKeyboard keyboard,
  ) {
    final pressed = ShortcutBinding.record(event, keyboard);
    return pressed != null &&
        alternatives(id, defaults).any((b) => b.identity == pressed.identity);
  }

  ShortcutBindings withBinding(String id, ShortcutBinding? binding) {
    final next = Map<String, ShortcutBinding>.of(bindings);
    if (binding == null || binding.chords.isEmpty) {
      next.remove(id);
    } else {
      next[id] = binding;
    }
    return ShortcutBindings(bindings: next, prefixMode: prefixMode);
  }

  List<String> conflicts(String id, ShortcutBinding candidate) => [
    for (final entry in bindings.entries)
      if (entry.key != id && entry.value.identity == candidate.identity)
        entry.key,
  ];
  Map<String, Object?> toJson() => {
    'prefixMode': prefixMode,
    'bindings': {for (final e in bindings.entries) e.key: e.value.toJson()},
  };
  String encode() => jsonEncode(toJson());
  factory ShortcutBindings.decode(String value) {
    try {
      return ShortcutBindings.fromJson(jsonDecode(value));
    } on FormatException {
      return ShortcutBindings();
    }
  }
}

/// Shared by the surfaces of one workbench. A key bubbles through several
/// scopes, so prefix eligibility is computed once per physical event.
class ShortcutPrefix {
  static final _owners = Expando<ShortcutPrefix>();
  static ShortcutPrefix of(Object owner) => _owners[owner] ??= ShortcutPrefix();
  KeyEvent? _event;
  DateTime? _armed;
  bool _eligible = false;
  bool _prefix = false;
  bool prepare(KeyEvent event, bool enabled) {
    if (identical(_event, event)) return _prefix;
    _event = event;
    _prefix = false;
    if (!enabled) {
      _armed = null;
      _eligible = true;
      return false;
    }
    if (event is! KeyDownEvent) {
      _eligible = false;
      return false;
    }
    if (ShortcutBinding._modifiers.contains(event.logicalKey)) {
      _eligible = false;
      return false;
    }
    _prefix = const SingleActivator(
      LogicalKeyboardKey.keyB,
      control: true,
      includeRepeats: false,
    ).accepts(event, HardwareKeyboard.instance);
    if (_prefix) {
      _armed = DateTime.now();
      _eligible = false;
      return true;
    }
    _eligible =
        _armed != null &&
        DateTime.now().difference(_armed!) < const Duration(seconds: 2);
    _armed = null;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _prefix = _eligible;
      _eligible = false;
      return _prefix;
    }
    return false;
  }

  bool get eligible => _eligible;
}
