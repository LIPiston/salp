import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/localization.dart';
import 'app_theme.dart';
import 'code_controller.dart';

class CodeEditor extends StatefulWidget {
  const CodeEditor({
    super.key,
    required this.name,
    required this.body,
    required this.busy,
    required this.onBack,
    required this.onSave,
    required this.onChanged,
    this.message,
  });
  final TextEditingController name;
  final CodeController body;
  final VoidCallback onBack, onSave, onChanged;
  final bool busy;
  final Widget? message;
  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  final search = TextEditingController(), replacement = TextEditingController();
  final history = UndoHistoryController();
  final focus = FocusNode(), searchFocus = FocusNode();
  bool searching = false;
  CodeController get body => widget.body;
  @override
  void dispose() {
    for (final c in [search, replacement, history, focus, searchFocus]) {
      c.dispose();
    }
    super.dispose();
  }

  void find() {
    setState(() => searching = true);
    searchFocus.requestFocus();
  }

  void next() {
    final term = search.text;
    if (term.isEmpty) return;
    var pos = body.text.indexOf(term, math.max(0, body.selection.end));
    if (pos < 0) pos = body.text.indexOf(term);
    if (pos < 0) return;
    focus.requestFocus();
    body.selection = TextSelection(
      baseOffset: pos,
      extentOffset: pos + term.length,
    );
  }

  void change(String text, int caret) {
    if (widget.busy) return;
    body.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: caret),
    );
    focus.requestFocus();
    widget.onChanged();
  }

  void indent() {
    final start = math.max(0, body.selection.start);
    final end = math.max(0, body.selection.end);
    final value =
        '  ${body.text.substring(start, end).replaceAll('\n', '\n  ')}';
    change(body.text.replaceRange(start, end, value), start + value.length);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = context.l10n;
    body
      ..keyword = colors.primary
      ..literal = colors.tertiary
      ..comment = colors.onSurfaceVariant;
    final style = theme.textTheme.bodyMedium!.copyWith(
      fontFamily: SalpTokens.monoFontFamily,
      height: 1.55,
    );
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    return CallbackShortcuts(
      bindings: {
        for (final meta in [true, false]) ...{
          SingleActivator(LogicalKeyboardKey.keyS, control: !meta, meta: meta):
              widget.onSave,
          SingleActivator(LogicalKeyboardKey.keyF, control: !meta, meta: meta):
              find,
        },
        if (searching)
          const SingleActivator(LogicalKeyboardKey.escape): () {
            setState(() => searching = false);
            focus.requestFocus();
          },
      },
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('code-back'),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: widget.busy ? null : widget.onBack,
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(
                child: TextField(
                  controller: widget.name,
                  enabled: !widget.busy,
                  onChanged: (_) => widget.onChanged(),
                  decoration: InputDecoration(
                    hintText: l.toolsScriptsNameLabel,
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('code-save'),
                onPressed: widget.busy ? null : widget.onSave,
                child: Text(l.filesEditorSave),
              ),
              const SizedBox(width: 8),
            ],
          ),
          Row(
            children: [
              IconButton(
                tooltip: l.codeFind,
                onPressed: find,
                icon: const Icon(Icons.manage_search),
              ),
              IconButton(
                tooltip: l.codeIndent,
                onPressed: widget.busy ? null : indent,
                icon: const Icon(Icons.format_indent_increase),
              ),
              ListenableBuilder(
                listenable: history,
                builder: (_, _) => Row(
                  children: [
                    IconButton(
                      tooltip: l.codeUndo,
                      onPressed: !widget.busy && history.value.canUndo
                          ? history.undo
                          : null,
                      icon: const Icon(Icons.undo),
                    ),
                    IconButton(
                      tooltip: l.codeRedo,
                      onPressed: !widget.busy && history.value.canRedo
                          ? history.redo
                          : null,
                      icon: const Icon(Icons.redo),
                    ),
                  ],
                ),
              ),
              Expanded(child: widget.message ?? const SizedBox()),
            ],
          ),
          if (searching)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    focusNode: searchFocus,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => next(),
                    decoration: InputDecoration(hintText: l.codeFind),
                  ),
                ),
                IconButton(
                  tooltip: l.codeNext,
                  onPressed: next,
                  icon: const Icon(Icons.arrow_downward),
                ),
                Expanded(
                  child: TextField(
                    controller: replacement,
                    decoration: InputDecoration(hintText: l.codeReplace),
                  ),
                ),
                IconButton(
                  tooltip: l.codeAll,
                  onPressed:
                      widget.busy ||
                          search.text.isEmpty ||
                          !body.text.contains(search.text)
                      ? null
                      : () => change(
                          body.text.replaceAll(search.text, replacement.text),
                          0,
                        ),
                  icon: const Icon(Icons.find_replace),
                ),
                IconButton(
                  tooltip: l.toolsClose,
                  onPressed: () => setState(() => searching = false),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) => ListenableBuilder(
                listenable: body,
                builder: (_, _) {
                  final lines = body.text.split('\n');
                  final length = lines.fold<int>(
                    0,
                    (a, b) => math.max(a, b.length),
                  );
                  final width = math.max(
                    bounds.maxWidth - 56,
                    (length + 2) *
                        MediaQuery.textScalerOf(context)
                            .scale(style.fontSize!) *
                        2,
                  );
                  return SingleChildScrollView(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 48,
                          child: Text(
                            List.generate(
                              lines.length,
                              (i) => i + 1,
                            ).join('\n'),
                            textAlign: TextAlign.right,
                            style: style.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                            strutStyle: strut,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: width,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: bounds.maxHeight,
                                ),
                                child: TextField(
                                  key: const Key('code-body'),
                                  controller: body,
                                  focusNode: focus,
                                  undoController: history,
                                  autofocus: true,
                                  readOnly: widget.busy,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  smartQuotesType: SmartQuotesType.disabled,
                                  smartDashesType: SmartDashesType.disabled,
                                  style: style,
                                  strutStyle: strut,
                                  maxLines: null,
                                  textAlignVertical: TextAlignVertical.top,
                                  decoration: null,
                                  onChanged: (_) => widget.onChanged(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
