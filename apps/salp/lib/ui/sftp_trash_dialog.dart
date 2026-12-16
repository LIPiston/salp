import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/sftp_session.dart';
import '../core/sftp_trash.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';

/// Captures one directory and authority for the entire dialog lifetime. A lock,
/// reconnect or navigation invalidates it, including pending rename prompts.
class SftpTrashDialog extends StatefulWidget {
  const SftpTrashDialog({
    super.key,
    required this.trash,
    required this.session,
  });
  final SftpTrash trash;
  final SftpSession session;

  @override
  State<SftpTrashDialog> createState() => _SftpTrashDialogState();
}

class _SftpTrashDialogState extends State<SftpTrashDialog> {
  List<SftpTrashItem> _items = [];
  Object? _error;
  bool _busy = false;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
    _load();
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    try {
      widget.trash.check();
    } catch (error) {
      if (mounted) {
        setState(() {
          _items = [];
          _expired = true;
          _error = error;
        });
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || _expired) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      widget.trash.check();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final items = await widget.trash.browse();
    widget.trash.check();
    if (mounted) setState(() => _items = items);
  });

  Future<void> _restore(SftpTrashItem item, {bool rename = false}) =>
      _run(() async {
        String? name;
        if (rename) {
          name = await textDialog(
            context,
            context.l10n.filesTrashRestoreAs,
            initial: remoteLabel(item.entry.filenameBytes),
          );
          if (name == null || !mounted) return;
        }
        widget.trash.check();
        await widget.trash.restore(item, name: name);
        final items = await widget.trash.browse();
        widget.trash.check();
        if (mounted) setState(() => _items = items);
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(SalpTokens.space3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: SizedBox(
        width: 680,
        height: math.min(520, MediaQuery.sizeOf(context).height - 48),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: SalpTokens.space4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.filesTrash,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: l.filesRefresh,
                    onPressed: _busy || _expired ? null : _load,
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: l.filesClose,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Column(
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(SalpTokens.space3),
                      child: Text(
                        l.filesTrashHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(SalpTokens.space3),
                        child: Text(
                          _error is LocalizedException
                              ? '$_error'
                              : l.filesTrashFailed,
                          key: const Key('sftp-trash-error'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.error),
                        ),
                      ),
                    ),
                  Expanded(
                    flex: 3,
                    child: _items.isEmpty
                        ? Center(
                            child: Text(
                              _busy
                                  ? l.filesRefresh
                                  : _expired
                                  ? l.filesErrorSessionUnavailable
                                  : l.filesTrashEmpty,
                            ),
                          )
                        : ListView.separated(
                            itemCount: _items.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final item = _items[index];
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: SalpTokens.space3,
                                ),
                                leading: Icon(
                                  item.entry.attr.isSymbolicLink
                                      ? Icons.link
                                      : item.entry.attr.isDirectory
                                      ? Icons.folder_outlined
                                      : Icons.insert_drive_file_outlined,
                                ),
                                title: Text(
                                  remoteLabel(item.entry.filenameBytes),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: l.filesTrashRestoreAs,
                                      onPressed: _busy || _expired
                                          ? null
                                          : () => _restore(item, rename: true),
                                      icon: const Icon(Icons.edit_outlined),
                                    ),
                                    IconButton(
                                      tooltip: l.filesTrashRestore,
                                      onPressed: _busy || _expired
                                          ? null
                                          : () => _restore(item),
                                      color: colors.primary,
                                      icon: const Icon(Icons.restore),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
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
