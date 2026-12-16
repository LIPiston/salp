import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Highlights common code/config tokens without changing the editable text.
class CodeController extends TextEditingController {
  CodeController({required String text, required this.filename})
    : super(text: text);
  final String filename;
  Color keyword = SalpTokens.accent;
  Color literal = SalpTokens.positive;
  Color comment = SalpTokens.textSecondary;

  static final _tokens = RegExp(
    r'''("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|//[^\n]*|\#[^\n]*|/\*[\s\S]*?\*/|\b(?:class|const|final|var|let|def|function|return|if|else|then|fi|do|done|echo|export|in|for|while|import|from|true|false|null|None|True|False|public|private|void|async|await|try|catch|throw|new|int|String)\b|\b\d+(?:\.\d+)?\b)''',
  );
  bool get highlights => RegExp(
    r'\.(dart|js|jsx|ts|tsx|json|py|sh|bash|yaml|yml|toml|ini|conf|c|h|cpp|java|rs|go|css|sql)$',
    caseSensitive: false,
  ).hasMatch(filename);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // Preserve the platform IME composing range while the user is composing.
    if (!highlights ||
        (withComposing &&
            value.composing.isValid &&
            !value.composing.isCollapsed)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final spans = <TextSpan>[];
    var offset = 0;
    for (final token in _tokens.allMatches(text)) {
      if (token.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, token.start)));
      }
      final value = token.group(0)!;
      final isComment =
          value.startsWith('//') ||
          value.startsWith('#') ||
          value.startsWith('/*');
      final isLiteral =
          value.startsWith('"') ||
          value.startsWith("'") ||
          RegExp(r'^\d').hasMatch(value);
      spans.add(
        TextSpan(
          text: value,
          style: TextStyle(
            color: isComment
                ? comment
                : isLiteral
                ? literal
                : keyword,
          ),
        ),
      );
      offset = token.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    return TextSpan(style: style, children: spans);
  }
}
