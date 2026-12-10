import 'host.dart';
import '../l10n/localization.dart';

/// A navigation index over existing group strings, without rewriting metadata.
/// Empty, dot, or padded path segments keep a legacy label opaque and literal.
class HostGroups {
  HostGroups(Iterable<Host> hosts, {Iterable<String> paths = const []}) {
    for (final group in paths) {
      _add(group, 0);
    }
    for (final host in hosts) {
      _add(host.group, 1);
    }
  }

  void _add(String group, int count) {
    final path = ancestors(group);
    for (var i = 0; i < path.length; i++) {
      final value = path[i];
      _counts.update(
        value,
        (current) => current + count,
        ifAbsent: () => count,
      );
      _children.putIfAbsent(i == 0 ? null : path[i - 1], () => {}).add(value);
    }
  }

  final _counts = <String, int>{};
  final _children = <String?, Set<String>>{};

  List<String> get paths => _counts.keys.toList()..sort();
  List<String> children(String? parent) =>
      (_children[parent] ?? const <String>{}).toList()..sort();
  int count(String group) => _counts[group] ?? 0;

  static bool isValidPath(String value) =>
      _segments(value) != null &&
      !RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(value);

  static void validatePath(String value) {
    if (!isValidPath(value)) {
      throw LocalizedFormatException((l10n) => l10n.hostGroupsInvalid);
    }
  }

  static List<String>? _segments(String value) {
    final parts = value.split('/');
    return parts.any(
          (part) =>
              part.isEmpty ||
              part != part.trim() ||
              part == '.' ||
              part == '..',
        )
        ? null
        : parts;
  }

  static List<String> ancestors(String group) {
    final parts = _segments(group);
    if (parts == null) return [group];
    return [for (var i = 1; i <= parts.length; i++) parts.take(i).join('/')];
  }

  static bool includes(String parent, String group) =>
      parent == group ||
      (_segments(parent) != null &&
          _segments(group) != null &&
          group.startsWith('$parent/'));

  static String label(String group) => _segments(group)?.last ?? group;
}
