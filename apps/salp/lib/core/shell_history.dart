/// Local shell-history parsing and suggestion helpers.
///
/// History is treated as user-provided text. It is never parsed as a command
/// to run, and the returned values are bounded before they reach the vault.
class ShellHistory {
  static const maxCommands = 1000;
  static const maxCommandLength = 4096;

  static List<String> parse(String source) {
    final commands = <String>[];
    final seen = <String>{};
    for (final raw in source.split(RegExp(r'\r?\n')).reversed) {
      var command = raw.trim();
      final extended = RegExp(r'^:\s*\d+:\d+;(.*)$').firstMatch(command);
      if (extended != null) command = extended.group(1)!.trim();
      if (command.isEmpty || command.startsWith('#')) continue;
      if (command.length > maxCommandLength || _hasControl(command)) continue;
      if (seen.add(command)) commands.add(command);
      if (commands.length == maxCommands) break;
    }
    return commands;
  }

  /// Merge [imported] in front of existing history, preserving the order in
  /// each input and keeping the most recent copy of a command.
  static List<String> merge(
    Iterable<String> existing,
    Iterable<String> imported,
  ) {
    final result = <String>[];
    final seen = <String>{};
    for (final command in [...imported, ...existing]) {
      final normalized = command.trim();
      if (normalized.isEmpty ||
          normalized.length > maxCommandLength ||
          _hasControl(normalized) ||
          !seen.add(normalized)) {
        continue;
      }
      result.add(normalized);
      if (result.length == maxCommands) break;
    }
    return result;
  }

  static List<String> suggest(
    Iterable<String> history,
    String query, {
    int limit = 8,
  }) {
    final prefix = query.trim();
    if (prefix.isEmpty || limit <= 0) return const [];
    return history
        .where((command) => command.startsWith(prefix))
        .take(limit)
        .toList(growable: false);
  }

  static bool _hasControl(String value) =>
      value.codeUnits.any((code) => code < 0x20 || code == 0x7f);
}
