import 'package:flutter/painting.dart' show Axis;

/// A tab owns its layout, while the workbench owns the connections themselves.
/// Navigating away never changes membership or disposes a pane.
class SessionWorkspace<T extends Object> {
  SessionWorkspace(this.id, this.first) : focused = first;

  final String id;
  T first;
  T? second;
  T focused;
  Axis axis = Axis.horizontal;
  double ratio = .5;
  DateTime lastActiveAt = DateTime.now();

  List<T> get panes => [first, if (second != null) second!];
  bool contains(T pane) => identical(first, pane) || identical(second, pane);
  bool get divided => second != null;

  void focus(T pane) {
    if (!contains(pane)) {
      throw ArgumentError('Pane does not belong to this tab');
    }
    focused = pane;
    lastActiveAt = DateTime.now();
  }

  void attach(T pane) {
    if (divided || contains(pane)) {
      throw StateError('A split tab contains two distinct panes');
    }
    second = pane;
  }

  void replace(T previous, T next) {
    if (!contains(previous)) return;
    if (identical(first, previous)) first = next;
    if (identical(second, previous)) second = next;
    if (identical(focused, previous)) focused = next;
  }

  /// The caller removes a one-pane workspace before closing its last member.
  void remove(T pane) {
    if (!contains(pane)) return;
    if (identical(first, pane)) {
      if (second == null) throw StateError('Cannot retain an empty workspace');
      first = second!;
    }
    second = null;
    focused = first;
  }
}
