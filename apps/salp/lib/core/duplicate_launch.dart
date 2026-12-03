import 'package:flutter/services.dart';

/// What a repeated launch should do when the primary window is hidden.
enum DuplicateLaunchChoice { close, open }

/// The resolved behavior for a repeated launch.
enum DuplicateLaunchDecision {
  /// The primary window is already visible: bring it to the front.
  focusExisting,

  /// The primary window is hidden and no action was remembered: ask.
  showDialog,

  /// The remembered action is to keep the window hidden in the tray.
  hideExisting,

  /// The remembered action is to show the primary window.
  showExisting,
}

/// The button and checkbox state returned by the repeated-launch prompt.
class DuplicateLaunchDialogResult {
  const DuplicateLaunchDialogResult({
    required this.choice,
    required this.remember,
  });

  final DuplicateLaunchChoice choice;
  final bool remember;
}

/// A visible window is always focused and never prompts, even when an action
/// was remembered. A hidden window only acts directly when remembering is on
/// and a valid action was saved; otherwise the user is asked.
DuplicateLaunchDecision decideDuplicateLaunch({
  required bool windowVisible,
  required bool rememberEnabled,
  required DuplicateLaunchChoice? remembered,
}) {
  if (windowVisible) return DuplicateLaunchDecision.focusExisting;
  if (!rememberEnabled || remembered == null) {
    return DuplicateLaunchDecision.showDialog;
  }
  return switch (remembered) {
    DuplicateLaunchChoice.close => DuplicateLaunchDecision.hideExisting,
    DuplicateLaunchChoice.open => DuplicateLaunchDecision.showExisting,
  };
}

/// Missing, old or unknown stored values are treated as no remembered action.
DuplicateLaunchChoice? duplicateLaunchChoiceFromStorage(Object? value) =>
    switch (value) {
      'close' => DuplicateLaunchChoice.close,
      'open' => DuplicateLaunchChoice.open,
      _ => null,
    };

/// The native single-instance runtimes forward repeated launches here. The
/// handler is installed by the desktop runtime; the channel itself carries no
/// payload because the primary instance owns the window and its preferences.
const duplicateLaunchChannel = MethodChannel('dev.salp/duplicate-launch');
