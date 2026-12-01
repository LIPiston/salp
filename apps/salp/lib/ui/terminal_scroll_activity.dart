import 'package:flutter/widgets.dart';

/// Identity for one terminal pane's scroll activity.
///
/// Tokens deliberately have no value equality: each pane owns exactly one, and
/// ancestor surfaces keep one entry per token so one pane stopping cannot
/// restore another pane's blur. A token carries no widget or state references,
/// so a notification dispatched while a pane is being disposed cannot keep the
/// disposed pane alive.
final class TerminalScrollActivityToken {
  TerminalScrollActivityToken();
}

/// Sent by a terminal pane when its viewport starts moving and again when it
/// stops (including when the pane is disposed). Ancestor background surfaces
/// use the token to track which panes are still scrolling, without coupling to
/// xterm internals.
class TerminalScrollActivityNotification extends Notification {
  const TerminalScrollActivityNotification({
    required this.token,
    required this.active,
  });

  final TerminalScrollActivityToken token;
  final bool active;
}
