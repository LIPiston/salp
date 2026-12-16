import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/media_preview.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

/// Shared byte-based entry point for local and SFTP callers. The caller should
/// also bound its read to mediaPreviewMaxBytes before allocating the input.
/// Completion includes child termination and temporary-file cleanup.
Future<void> showMediaPreview(
  BuildContext context,
  String filename,
  Uint8List bytes,
) async {
  final session = MediaPreviewSession();
  try {
    await showDialog<void>(
      context: context,
      builder: (_) => MediaPreviewDialog(
        filename: filename,
        bytes: bytes,
        session: session,
      ),
    );
  } finally {
    await session.close();
  }
}

class MediaPreviewDialog extends StatefulWidget {
  const MediaPreviewDialog({
    super.key,
    required this.filename,
    required this.bytes,
    required this.session,
  });
  final String filename;
  final Uint8List bytes;
  final MediaPreviewSession session;

  @override
  State<MediaPreviewDialog> createState() => _MediaPreviewDialogState();
}

class _MediaPreviewDialogState extends State<MediaPreviewDialog> {
  Uint8List? _pageBytes;
  MediaPreviewFailure? _error;
  bool _ready = false;
  bool _busy = true;
  bool _playing = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      await widget.session.prepare(widget.filename, widget.bytes);
      if (!mounted) return;
      _ready = true;
      if (!widget.session.nativePreview) {
        await _render(1);
      } else {
        setState(() => _busy = false);
      }
    } catch (error) {
      _failed(error);
    }
  }

  void _failed(Object error) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _playing = false;
      _error = error is MediaPreviewException
          ? error.failure
          : MediaPreviewFailure.failed;
    });
  }

  Future<void> _render(int page) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await widget.session.renderPage(page);
      if (!mounted) return;
      setState(() {
        _pageBytes = bytes;
        _page = page;
        _busy = false;
      });
    } catch (error) {
      _failed(error);
    }
  }

  Future<void> _play() async {
    setState(() {
      _playing = true;
      _error = null;
    });
    try {
      await widget.session.play();
      if (mounted) setState(() => _playing = false);
    } catch (error) {
      _failed(error);
    }
  }

  @override
  void dispose() {
    // Also handles route removal without going through the public entry point.
    unawaited(widget.session.close());
    super.dispose();
  }

  String _message(AppLocalizations l10n) => switch (_error) {
    MediaPreviewFailure.empty => l10n.mediaPreviewEmpty,
    MediaPreviewFailure.tooLarge => l10n.mediaPreviewTooLarge,
    MediaPreviewFailure.unsupported => l10n.mediaPreviewUnsupported,
    MediaPreviewFailure.unavailable => l10n.mediaPreviewUnavailable,
    _ => l10n.mediaPreviewFailed,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final native = _ready && widget.session.nativePreview;
    return Dialog(
      elevation: 0,
      backgroundColor: theme.colorScheme.surface,
      insetPadding: const EdgeInsets.all(SalpTokens.space3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: SizedBox(
        width: 840,
        height: 640,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: SalpTokens.space3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.filename,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.filesClose,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _busy
                  ? Center(
                      child: Semantics(
                        label: l10n.mediaPreviewLoading,
                        child: const CircularProgressIndicator(),
                      ),
                    )
                  : _pageBytes != null
                  ? InteractiveViewer(
                      child: Image.memory(
                        _pageBytes!,
                        gaplessPlayback: true,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            Text(l10n.mediaPreviewFailed),
                      ),
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(SalpTokens.space4),
                        child: Text(
                          _error == null
                              ? l10n.mediaPreviewNativeHint
                              : _message(l10n),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ),
            ),
            if (_error != null && _pageBytes != null)
              Padding(
                padding: const EdgeInsets.all(SalpTokens.space2),
                child: Text(
                  _message(l10n),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(SalpTokens.space2),
              child: Wrap(
                spacing: SalpTokens.space2,
                runSpacing: SalpTokens.space1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_ready && !native) ...[
                    IconButton(
                      tooltip: l10n.mediaPreviewPrevious,
                      onPressed: _busy || _page <= 1
                          ? null
                          : () => _render(_page - 1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(l10n.mediaPreviewPage(_page)),
                    IconButton(
                      tooltip: l10n.mediaPreviewNext,
                      onPressed: _busy || _page >= 10000
                          ? null
                          : () => _render(_page + 1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                  if (native)
                    FilledButton.icon(
                      onPressed: _playing
                          ? () => unawaited(widget.session.stop())
                          : () => unawaited(_play()),
                      icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
                      label: Text(
                        _playing
                            ? l10n.mediaPreviewStop
                            : l10n.mediaPreviewOpen,
                      ),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.filesClose),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
