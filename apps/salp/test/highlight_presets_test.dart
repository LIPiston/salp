import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/highlight.dart';
import 'package:salp/core/highlight_presets.dart';
import 'package:salp/core/repository.dart';
import 'package:xterm/xterm.dart';

void main() {
  test('catalog exposes the stable 36-category NyaTerm set', () {
    expect(builtinHighlightCatalog, hasLength(36));
    expect(
      builtinHighlightCatalog.map((category) => category.id).toSet(),
      hasLength(36),
    );
    expect(
      builtinHighlightCatalog.every(
        (category) => category.id.startsWith('builtin-'),
      ),
      isTrue,
    );
    expect(
      builtinHighlightCatalog.where((category) => category.specialized),
      hasLength(14),
    );
    final structured = builtinHighlightCatalog.where(
      (category) => category.matcher == BuiltinHighlightMatcher.structured,
    );
    expect(structured, hasLength(18));
    // Structured categories keep their empty upstream patterns; Salp's ported
    // role parser supplies their spans instead of inventing a generic regex.
    expect(structured.every((category) => category.patterns.isEmpty), isTrue);
    expect(
      builtinHighlightCatalog
          .where(
            (category) =>
                category.matcher != BuiltinHighlightMatcher.structured,
          )
          .every((category) => category.patterns.isNotEmpty),
      isTrue,
    );
  });

  test('every category produces a rule and every pattern compiles', () {
    final rules = builtinHighlightRules(const {});
    expect(rules, hasLength(36));
    expect(rules.every((rule) => rule.builtin), isTrue);
    for (final rule in rules) {
      rule.validate();
      if (rule.role == null) {
        expect(rule.regex, isTrue);
      } else {
        expect(rule.pattern, rule.id);
      }
    }
    expect(
      rules.where((rule) => rule.role != null),
      hasLength(18),
    );
    expect(
      builtinHighlightRules(const {'builtin-error': false}),
      hasLength(35),
    );
    expect(
      builtinHighlightRules({
        for (final category in builtinHighlightCatalog) category.id: false,
      }),
      isEmpty,
    );
  });

  test('built-in literal words match whole words only', () async {
    final terminal = Terminal()..resize(40, 1);
    terminal.write('terror error');
    final highlighter = TerminalHighlighter(
      terminal,
      builtinHighlightRules(const {}),
    );
    try {
      await highlighter.colors(terminal.buffer, 0);
      final colors = highlighter.cached(terminal.buffer, 0);
      expect(colors.keys, containsAll([7, 8, 9, 10, 11]));
      expect(colors.containsKey(0), isFalse);
      expect(colors.containsKey(1), isFalse);
    } finally {
      highlighter.dispose();
    }
  });

  test('custom rules keep priority over built-in categories', () async {
    final terminal = Terminal()..resize(40, 1);
    terminal.write('error');
    final highlighter = TerminalHighlighter(terminal, [
      HighlightRule('error', 0xff112233),
      ...builtinHighlightRules(const {}),
    ]);
    try {
      await highlighter.colors(terminal.buffer, 0);
      expect(
        highlighter.cached(terminal.buffer, 0)[0],
        0xff112233,
      );
    } finally {
      highlighter.dispose();
    }
  });

  test('explicit ANSI colours still win over built-in rules', () async {
    final terminal = Terminal()..resize(40, 1);
    terminal.write('\x1b[31merror\x1b[0m');
    final highlighter = TerminalHighlighter(
      terminal,
      builtinHighlightRules(const {}),
    );
    try {
      await highlighter.colors(terminal.buffer, 0);
      expect(highlighter.cached(terminal.buffer, 0), isEmpty);
    } finally {
      highlighter.dispose();
    }
  });

  test('built-in toggles persist locally and old vaults default to enabled', () async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-builtin-highlight-',
    );
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      expect(repository.builtinHighlight, isEmpty);
      final syncBefore = repository.syncEntries();
      await repository.update((draft) {
        draft.builtinHighlight['builtin-error'] = false;
        draft.builtinHighlight['builtin-command'] = false;
      });

      final reopened = Repository(directory, key);
      await reopened.load();
      expect(reopened.builtinHighlight['builtin-error'], isFalse);
      expect(reopened.builtinHighlight['builtin-command'], isFalse);
      expect(reopened.builtinHighlight['builtin-warn'], isNull);
      expect(reopened.syncEntries(), syncBefore);

      expect(
        builtinHighlightRules(
          reopened.builtinHighlight,
        ).map((rule) => rule.pattern).join('|'),
        isNot(contains('access denied')),
      );
      expect(
        builtinHighlightRules(
          reopened.builtinHighlight,
        ).map((rule) => rule.pattern).join('|'),
        contains('warning'),
      );
      expect(
        builtinHighlightRules(
          reopened.builtinHighlight,
        ).where((rule) => rule.role == 'builtin-command'),
        isEmpty,
      );
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
