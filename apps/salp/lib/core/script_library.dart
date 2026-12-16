import 'dart:convert';

/// Local library metadata. Parameter values are transient and never saved.
class ScriptDetails {
  const ScriptDetails({this.folder = '', this.notes = ''});
  final String folder;
  final String notes;

  Map<String, dynamic> toJson() => {'folder': folder, 'notes': notes};

  factory ScriptDetails.fromJson(Map value) {
    final folder = value['folder'] ?? '';
    final notes = value['notes'] ?? '';
    if (folder is! String ||
        notes is! String ||
        folder.length > 256 ||
        notes.length > 8192 ||
        (folder.isNotEmpty &&
            folder
                .split('/')
                .any(
                  (part) =>
                      part.trim() != part ||
                      part.isEmpty ||
                      part == '.' ||
                      part == '..',
                )) ||
        folder.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      throw const FormatException('Invalid script details');
    }
    return ScriptDetails(folder: folder, notes: notes);
  }
}

class ScriptLibrary {
  static final _parameter = RegExp(r'\{\{([a-zA-Z_][a-zA-Z0-9_]*)\}\}');

  static List<String> parameters(String body) =>
      _parameter.allMatches(body).map((m) => m[1]!).toSet().toList();

  /// One pass: parameter contents are literal text, never another template.
  static String render(String body, Map<String, String> values) =>
      body.replaceAllMapped(_parameter, (m) => values[m[1]] ?? m[0]!);

  static String encode(
    Map<String, String> scripts,
    Map<String, ScriptDetails> details,
  ) => const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'scripts': [
      for (final entry in scripts.entries)
        {
          'name': entry.key,
          'body': entry.value,
          ...(details[entry.key] ?? const ScriptDetails()).toJson(),
        },
    ],
  });

  static Map<String, ({String body, ScriptDetails details})> decode(
    String text,
  ) {
    if (utf8.encode(text).length > 4 * 1024 * 1024) {
      throw const FormatException('Script import too large');
    }
    final data = jsonDecode(text);
    if (data is! Map ||
        data['version'] != 1 ||
        data['scripts'] is! List ||
        (data['scripts'] as List).length > 1000) {
      throw const FormatException('Invalid script library');
    }
    final result = <String, ({String body, ScriptDetails details})>{};
    for (final value in data['scripts'] as List) {
      if (value is! Map ||
          value['name'] is! String ||
          value['body'] is! String) {
        throw const FormatException('Invalid script');
      }
      final name = value['name'] as String;
      final body = value['body'] as String;
      if (name.trim().isEmpty ||
          name != name.trim() ||
          name.length > 256 ||
          name.contains(RegExp(r'[\x00-\x1f\x7f]')) ||
          utf8.encode(body).length > 65536 ||
          result.containsKey(name)) {
        throw const FormatException('Invalid or duplicate script');
      }
      result[name] = (body: body, details: ScriptDetails.fromJson(value));
    }
    return result;
  }
}
