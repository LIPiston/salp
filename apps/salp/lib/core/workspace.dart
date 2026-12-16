import 'package:flutter/painting.dart' show Axis;

/// Layout nodes contain no connections; leaves refer to workbench-owned panes.
sealed class WorkspaceNode<T extends Object> {
  List<T> get panes;
}

class WorkspaceLeaf<T extends Object> extends WorkspaceNode<T> {
  WorkspaceLeaf(this.pane);
  T pane;
  @override
  List<T> get panes => [pane];
}

class WorkspaceSplit<T extends Object> extends WorkspaceNode<T> {
  WorkspaceSplit(
    this.first,
    this.second, {
    this.axis = Axis.horizontal,
    this.ratio = .5,
  });
  WorkspaceNode<T> first, second;
  Axis axis;
  double ratio;
  @override
  List<T> get panes => [...first.panes, ...second.panes];
}

class SessionWorkspace<T extends Object> {
  SessionWorkspace(this.id, T first)
    : root = WorkspaceLeaf(first),
      focused = first;
  final String id;
  WorkspaceNode<T> root;
  T focused;
  T? zoomed;
  DateTime lastActiveAt = DateTime.now();
  List<T> get panes => root.panes;
  T get first => panes.first;
  T? get second => panes.length > 1 ? panes[1] : null;
  bool contains(T pane) => panes.any((p) => identical(p, pane));
  bool get divided => root is WorkspaceSplit<T>;

  WorkspaceSplit<T>? parentOf(T pane, [WorkspaceNode<T>? node]) {
    final current = node ?? root;
    if (current is! WorkspaceSplit<T>) return null;
    if (current.first is WorkspaceLeaf<T> &&
            identical(current.first.panes.single, pane) ||
        current.second is WorkspaceLeaf<T> &&
            identical(current.second.panes.single, pane)) {
      return current;
    }
    return parentOf(pane, current.first) ?? parentOf(pane, current.second);
  }

  Axis get axis => parentOf(focused)?.axis ?? Axis.horizontal;
  set axis(Axis value) {
    parentOf(focused)?.axis = value;
  }

  double get ratio => parentOf(focused)?.ratio ?? .5;
  set ratio(double value) {
    parentOf(focused)?.ratio = value;
  }

  void focus(T pane) {
    if (!contains(pane)) {
      throw ArgumentError('Pane does not belong to this tab');
    }
    focused = pane;
    if (zoomed != null) zoomed = pane;
    lastActiveAt = DateTime.now();
  }

  void toggleZoom() => zoomed = zoomed == null && divided ? focused : null;

  WorkspaceNode<T> _map(
    WorkspaceNode<T> node,
    T pane,
    WorkspaceNode<T> Function(WorkspaceLeaf<T>) transform,
  ) {
    if (node is WorkspaceLeaf<T>) {
      return identical(node.pane, pane) ? transform(node) : node;
    }
    final split = node as WorkspaceSplit<T>;
    split.first = _map(split.first, pane, transform);
    split.second = _map(split.second, pane, transform);
    return split;
  }

  void attach(T pane, {Axis axis = Axis.horizontal}) {
    if (contains(pane)) throw StateError('Panes must be distinct');
    root = _map(
      root,
      focused,
      (leaf) => WorkspaceSplit(leaf, WorkspaceLeaf(pane), axis: axis),
    );
    zoomed = null;
  }

  void replace(T previous, T next) {
    if (contains(next) && !identical(previous, next)) {
      throw StateError('Panes must be distinct');
    }
    root = _map(root, previous, (_) => WorkspaceLeaf(next));
    if (identical(focused, previous)) focused = next;
    if (identical(zoomed, previous)) zoomed = next;
  }

  void remove(T pane) {
    if (!contains(pane)) return;
    if (!divided) throw StateError('Cannot retain an empty workspace');
    WorkspaceNode<T>? prune(WorkspaceNode<T> node) {
      if (node is WorkspaceLeaf<T>) {
        return identical(node.pane, pane) ? null : node;
      }
      final split = node as WorkspaceSplit<T>;
      final a = prune(split.first), b = prune(split.second);
      if (a == null) return b;
      if (b == null) return a;
      split.first = a;
      split.second = b;
      return split;
    }

    root = prune(root)!;
    if (identical(focused, pane)) focused = first;
    if (identical(zoomed, pane) || !divided) zoomed = null;
  }

  Map<String, dynamic> toJson(Map<String, dynamic> Function(T) encode) {
    Map<String, dynamic> node(WorkspaceNode<T> n) => n is WorkspaceLeaf<T>
        ? {'pane': encode(n.pane)}
        : {
            'axis': (n as WorkspaceSplit<T>).axis.name,
            'ratio': n.ratio,
            'first': node(n.first),
            'second': node(n.second),
          };
    return {
      'id': id,
      'root': node(root),
      'focused': panes.indexOf(focused),
      'zoomed': zoomed == null ? null : panes.indexOf(zoomed!),
    };
  }

  static SessionWorkspace<T> fromJson<T extends Object>(
    Map<String, dynamic> data,
    T Function(Map<String, dynamic>) decode,
  ) {
    var count = 0;
    WorkspaceNode<T> node(Map<String, dynamic> n, int depth) {
      if (depth > 16 || ++count > 127) {
        throw const FormatException('Layout too large');
      }
      if (n['pane'] is Map<String, dynamic>) {
        return WorkspaceLeaf(decode(n['pane'] as Map<String, dynamic>));
      }
      final ratio = n['ratio'];
      if (!['horizontal', 'vertical'].contains(n['axis']) ||
          ratio is! num ||
          !ratio.isFinite ||
          ratio < .2 ||
          ratio > .8) {
        throw const FormatException('Invalid split');
      }
      return WorkspaceSplit(
        node(n['first'] as Map<String, dynamic>, depth + 1),
        node(n['second'] as Map<String, dynamic>, depth + 1),
        axis: n['axis'] == 'vertical' ? Axis.vertical : Axis.horizontal,
        ratio: ratio.toDouble(),
      );
    }

    final root = node(data['root'] as Map<String, dynamic>, 0);
    final result = SessionWorkspace<T>(data['id'] as String, root.panes.first)
      ..root = root;
    final focus = data['focused'];
    if (focus is! int || focus < 0 || focus >= result.panes.length) {
      throw const FormatException('Invalid focus');
    }
    result.focused = result.panes[focus];
    final zoom = data['zoomed'];
    if (zoom != null) {
      if (zoom is! int || zoom < 0 || zoom >= result.panes.length) {
        throw const FormatException('Invalid zoom');
      }
      result.zoomed = result.panes[zoom];
    }
    return result;
  }
}
