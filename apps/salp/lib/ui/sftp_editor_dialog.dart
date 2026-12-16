import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/sftp_editor.dart';
import '../core/sftp_session.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

/// Highlights common code/config tokens without changing the editable text.
class SftpCodeController extends TextEditingController {
  SftpCodeController({required String text, required this.filename})
    : super(text: text);
  final String filename;
  Color keyword = SalpTokens.accent;
  Color literal = SalpTokens.positive;
  Color comment = SalpTokens.textSecondary;

  static final _tokens = RegExp(
    r'''("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|//[^\n]*|\#[^\n]*|/\*[\s\S]*?\*/|\b(?:class|const|final|var|let|def|function|return|if|else|for|while|import|from|true|false|null|None|True|False|public|private|void|async|await|try|catch|throw|new|int|String)\b|\b\d+(?:\.\d+)?\b)''',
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

class SftpEditorDialog extends StatefulWidget {
  const SftpEditorDialog({
    super.key,
    required this.title,
    required this.file,
    required this.snapshot,
    required this.session,
  });
  final String title;
  final SftpEditorFile file;
  final SftpEditorSnapshot snapshot;
  final SftpSession session;

  @override
  State<SftpEditorDialog> createState() => _SftpEditorDialogState();
}

class _SftpEditorDialogState extends State<SftpEditorDialog> {
  SftpCodeController? _controller;
  late SftpEditorSnapshot _baseline;
  SftpEditorSnapshot? _conflict;
  String? _error;
  bool _busy = false;
  bool _saved = false;
  bool _allowClose = false;
  bool get _dirty => _controller != null && _controller!.text != _baseline.text;
  bool get _hidden => widget.session.locked || widget.session.closed;

  @override
  void initState() {
    super.initState();
    _baseline = widget.snapshot;
    if (!isSftpImage(_baseline.bytes)) {
      try {
        _controller = SftpCodeController(
          text: _baseline.text,
          filename: widget.title,
        )..addListener(_edited);
      } on FormatException {
        // Unsupported/binary content is never decoded lossily into editable text.
      }
    }
    widget.session.addListener(_sessionChanged);
  }

  void _sessionChanged() {
    if (mounted) setState(() {});
  }

  void _edited() => setState(() => _saved = false);

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _save({SftpEditorSnapshot? expected}) async {
    if (_busy || _hidden || !_dirty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await widget.file.save(
        expected ?? _baseline,
        Uint8List.fromList(utf8.encode(_controller!.text)),
      );
      if (!mounted) return;
      setState(() {
        _baseline = saved;
        _conflict = null;
        _saved = true;
      });
    } on SftpEditorConflict catch (conflict) {
      if (mounted) setState(() => _conflict = conflict.remote);
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.filesEditorSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reload() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final remote = await widget.file.read();
      final text = remote.text;
      if (!mounted) return;
      setState(() {
        _baseline = remote;
        _controller!.text = text;
        _conflict = null;
        _saved = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.filesEditorReloadFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    if (_busy) return;
    if (_dirty && !_hidden) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.filesEditorUnsaved),
          content: Text(context.l10n.filesEditorDiscardPrompt),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.filesCancelAction),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.filesEditorDiscard),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    if (mounted) {
      setState(() => _allowClose = true);
      // Let PopScope observe the new canPop value before closing.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    final controller = _controller;
    controller?.keyword = colors.primary;
    controller?.literal = colors.tertiary;
    controller?.comment = colors.onSurfaceVariant;
    return PopScope(
      canPop: _allowClose || (!_dirty && !_busy),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(SalpTokens.space3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
        ),
        child: SizedBox(
          width: 1000,
          height: 720,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyS, control: true):
                  _save,
              const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _save,
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(SalpTokens.space2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall,
                        ),
                      ),
                      if (controller != null && !_hidden)
                        TextButton.icon(
                          key: const ValueKey('sftp-editor-save'),
                          onPressed: !_busy && _dirty && _conflict == null
                              ? _save
                              : null,
                          icon: const Icon(Icons.save_outlined),
                          label: Text(l.filesEditorSave),
                        ),
                      IconButton(
                        onPressed: _busy ? null : _close,
                        tooltip: l.filesClose,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (_busy) const LinearProgressIndicator(),
                if (_conflict != null && !_hidden)
                  Padding(
                    padding: const EdgeInsets.all(SalpTokens.space2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.filesEditorConflict,
                          style: text.bodyMedium?.copyWith(color: colors.error),
                        ),
                        Wrap(
                          spacing: SalpTokens.space2,
                          children: [
                            TextButton(
                              onPressed: _busy ? null : _reload,
                              child: Text(l.filesEditorReload),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _save(expected: _conflict),
                              child: Text(l.filesEditorOverwrite),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() => _conflict = null),
                              child: Text(l.filesCancelAction),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (_error != null && !_hidden)
                  Padding(
                    padding: const EdgeInsets.all(SalpTokens.space2),
                    child: Text(
                      _error!,
                      style: text.bodyMedium?.copyWith(color: colors.error),
                    ),
                  ),
                Expanded(
                  child: _hidden
                      ? Center(child: Text(l.filesSessionUnavailable))
                      : controller != null
                      ? TextField(
                          key: const ValueKey('sftp-editor-text'),
                          controller: controller,
                          readOnly: _busy,
                          autofocus: true,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          autocorrect: false,
                          enableSuggestions: false,
                          smartDashesType: SmartDashesType.disabled,
                          smartQuotesType: SmartQuotesType.disabled,
                          keyboardType: TextInputType.multiline,
                          style: text.bodyMedium?.copyWith(
                            fontFamily: SalpTokens.monoFontFamily,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.all(
                              SalpTokens.space3,
                            ),
                            hintText: l.filesEditorEmpty,
                          ),
                        )
                      : isSftpImage(_baseline.bytes)
                      ? InteractiveViewer(
                          minScale: 0.1,
                          maxScale: 8,
                          child: Center(
                            child: Image.memory(
                              _baseline.bytes,
                              semanticLabel: widget.title,
                              errorBuilder: (_, _, _) =>
                                  Text(l.filesEditorImageFailed),
                            ),
                          ),
                        )
                      : Center(child: Text(l.filesEditorUnsupported)),
                ),
                const Divider(height: 1),
                if (!_hidden)
                  Padding(
                    padding: const EdgeInsets.all(SalpTokens.space2),
                    child: Text(
                      controller == null
                          ? l.filesEditorPreview
                          : _dirty
                          ? l.filesEditorUnsaved
                          : _saved
                          ? l.filesEditorSaved
                          : l.filesEditorReady,
                      style: text.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
