import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/bounded_read.dart';
import '../core/host_exchange.dart';
import '../core/platform_files.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

Future<void> showHostExchange(BuildContext context, Repository repository) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _HostExchangeDialog(repository: repository),
    );

class _HostExchangeDialog extends StatefulWidget {
  const _HostExchangeDialog({required this.repository});
  final Repository repository;
  @override
  State<_HostExchangeDialog> createState() => _HostExchangeDialogState();
}

class _HostExchangeDialogState extends State<_HostExchangeDialog> {
  final input = TextEditingController();
  late final authority = widget.repository.epoch;
  HostExchange? preview;
  bool busy = false;
  String? error, status;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void check() {
    if (!mounted) throw StateError('Closed');
    widget.repository.checkAuthority(authority);
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      status = null;
    });
    try {
      check();
      await action();
    } catch (_) {
      if (mounted) setState(() => error = context.l10n.hostExchangeFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void validate() {
    try {
      check();
      final result = HostExchange.parse(input.text);
      setState(() {
        preview = result;
        error = null;
        status = null;
      });
    } catch (_) {
      setState(() {
        preview = null;
        error = context.l10n.hostExchangeInvalid;
      });
    }
  }

  Future<void> pick() => perform(() async {
    final file = await PlatformFiles.pickFile();
    check();
    if (file == null) return;
    final bytes = await readBounded(
      file.readAsByteStream(),
      maxBytes: HostExchange.maxBytes,
      authorize: check,
    );
    check();
    input.text = utf8.decode(bytes);
    validate();
  });

  Future<void> export() => perform(() async {
    final source = HostExchange.export(widget.repository, authority);
    final uri = await PlatformFiles.saveFile(
      fileName: 'salp-hosts.json',
      bytes: Uint8List.fromList(utf8.encode(source)),
      mimeType: 'application/json',
    );
    check();
    if (uri != null) setState(() => status = context.l10n.hostExchangeExported);
  });

  Future<void> apply() => perform(() async {
    final selected = preview;
    if (selected == null) return;
    await selected.apply(widget.repository, authority, authorize: check);
    if (mounted) {
      setState(() {
        preview = null;
        input.clear();
        status = context.l10n.hostExchangeApplied;
      });
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final selected = preview;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        insetPadding: const EdgeInsets.all(SalpTokens.space4),
        title: Text(l10n.hostExchangeTitle),
        content: SizedBox(
          width: 680,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.hostExchangeScope, style: theme.textTheme.bodySmall),
                const SizedBox(height: SalpTokens.space3),
                Wrap(
                  spacing: SalpTokens.space2,
                  children: [
                    OutlinedButton(
                      onPressed: busy ? null : pick,
                      child: Text(l10n.hostExchangeOpen),
                    ),
                    OutlinedButton(
                      key: const Key('host-exchange-export'),
                      onPressed: busy ? null : export,
                      child: Text(l10n.hostExchangeExport),
                    ),
                  ],
                ),
                const SizedBox(height: SalpTokens.space3),
                TextField(
                  key: const Key('host-exchange-input'),
                  controller: input,
                  enabled: !busy,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(labelText: l10n.hostExchangeJson),
                  onChanged: (_) => setState(() {
                    preview = null;
                    error = null;
                    status = null;
                  }),
                ),
                const SizedBox(height: SalpTokens.space2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const Key('host-exchange-preview'),
                    onPressed: busy ? null : validate,
                    child: Text(l10n.hostExchangePreview),
                  ),
                ),
                if (selected != null) ...[
                  const Divider(),
                  Text(
                    l10n.hostExchangeCount(
                      selected.hosts.length,
                      selected.groups.length,
                    ),
                  ),
                  for (final group in selected.groups)
                    Text(group, style: theme.textTheme.bodySmall),
                  for (final host in selected.hosts) ...[
                    const Divider(height: SalpTokens.space2),
                    Text(host.label, style: theme.textTheme.titleSmall),
                    Text(
                      '${host.protocol.name} · ${host.username}@${host.address}:${host.port}',
                    ),
                    if (host.group.isNotEmpty) Text(host.group),
                    if (host.tags.isNotEmpty) Text(host.tags.join(' · ')),
                    if (host.jumpIds.isNotEmpty)
                      Text(l10n.hostExchangeJumps(host.jumpIds.length)),
                  ],
                ],
                if (error != null)
                  Text(
                    error!,
                    key: const Key('host-exchange-error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                if (status != null)
                  Text(status!, key: const Key('host-exchange-status')),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(l10n.auxCommonClose),
          ),
          FilledButton(
            key: const Key('host-exchange-apply'),
            onPressed:
                busy ||
                    selected == null ||
                    (selected.hosts.isEmpty && selected.groups.isEmpty)
                ? null
                : apply,
            child: Text(l10n.hostExchangeApply),
          ),
        ],
      ),
    );
  }
}
