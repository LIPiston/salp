import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import '../core/appearance.dart';
import '../core/shortcut_bindings.dart';
import '../l10n/localization.dart';
import 'shortcut_catalog.dart';

ShortcutBindings configuredShortcuts(AppearanceSettings appearance) =>
    ShortcutBindings.fromJson({
      'bindings': appearance.shortcuts,
      'prefixMode': appearance.shortcutPrefixMode,
    });

KeyEventResult dispatchShortcuts({
  required Object owner,
  required AppearanceSettings appearance,
  required AppLocalizations l10n,
  required KeyEvent event,
  required Map<String, void Function()> actions,
}) {
  final prefix = ShortcutPrefix.of(owner);
  if (prefix.prepare(event, appearance.shortcutPrefixMode)) {
    return KeyEventResult.handled;
  }
  if (!prefix.eligible) return KeyEventResult.ignored;
  final bindings = configuredShortcuts(appearance);
  final platform = Platform.isMacOS || Platform.isIOS
      ? ShortcutPlatformFilter.apple
      : ShortcutPlatformFilter.pc;
  for (final entry in shortcutCatalog(l10n)) {
    final action = actions[entry.id];
    if (action != null &&
        bindings.matches(
          entry.id,
          entry.chords(platform),
          event,
          HardwareKeyboard.instance,
        )) {
      action();
      return KeyEventResult.handled;
    }
  }
  return KeyEventResult.ignored;
}
