import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bounded_read.dart';
import '../core/host.dart';
import '../core/platform_files.dart';
import '../core/repository.dart';
import '../core/ssh_key.dart';
import '../l10n/localization.dart';
import 'dialogs.dart';

class KeyEditor extends StatefulWidget {
  const KeyEditor({
    super.key,
    required this.repository,
    required this.authorize,
    required this.onClose,
    required this.onSaved,
    required this.onEditHost,
    this.saved,
    this.generate = false,
  });
  final Repository repository;
  final SavedSshKey? saved;
  final bool generate;
  final void Function() authorize;
  final VoidCallback onClose;
  final ValueChanged<SavedSshKey> onSaved;
  final Future<void> Function(Host) onEditHost;
  @override
  State<KeyEditor> createState() => KeyEditorState();
}

class KeyEditorState extends State<KeyEditor> {
  final name = TextEditingController(),
      pem = TextEditingController(),
      passphrase = TextEditingController();
  late final int authority = widget.repository.epoch;
  late final String id = widget.saved?.id ?? Host.newId();
  SavedSshKey? _saved;
  SshKeyAlgorithm algorithm = SshKeyAlgorithm.ed25519;
  bool get generating => widget.generate && _saved == null;
  bool busy = false;
  String? error;
  String _baseline = '';
  String get _signature =>
      jsonEncode([name.text, pem.text, passphrase.text, algorithm.name]);
  @override
  void initState() {
    super.initState();
    _saved = widget.saved;
    name.text = _saved?.name ?? '';
    _baseline = _signature;
  }

  void _check() {
    if (!mounted) throw StateError('closed');
    widget.repository.checkAuthority(authority);
    widget.authorize();
  }

  Future<bool> canClose() async =>
      !busy &&
      (_signature == _baseline ||
          await confirmDialog(
            context,
            context.l10n.keyLibraryDiscard,
            context.l10n.keyLibraryDiscardNote,
          ));
  Future<void> importFile() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      _check();
      final files = await PlatformFiles.pickFiles();
      _check();
      if (files.isEmpty) return;
      final bytes = await readBounded(
        files.first.readAsByteStream(),
        maxBytes: SavedSshKey.maxBytes,
        authorize: _check,
      );
      _check();
      pem.text = utf8.decode(bytes);
      passphrase.clear();
      if (name.text.trim().isEmpty) name.text = files.first.name;
    } catch (_) {
      if (mounted) setState(() => error = context.l10n.keyLibraryImportFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      _check();
      final key = generating
          ? await SavedSshKey.generate(
              id: id,
              name: name.text,
              algorithm: algorithm,
              passphrase: passphrase.text,
            )
          : pem.text.isEmpty && _saved != null
          ? _saved!.renamed(name.text)
          : await SavedSshKey.parse(
              id: id,
              name: name.text,
              privateKey: pem.text,
              passphrase: passphrase.text,
            );
      _check();
      await widget.repository.saveSshKey(
        key,
        authority,
        expected: _saved,
        authorize: _check,
      );
      _saved = key;
      pem.clear();
      passphrase.clear();
      _baseline = _signature;
      if (mounted) widget.onSaved(key);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : e is StateError
              ? e.message
              : context.l10n.hostEditorSaveFailed,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _copyPublic() async {
    try {
      _check();
      await Clipboard.setData(ClipboardData(text: _saved!.publicKey));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.keyLibraryPublicCopied)),
      );
    } catch (_) {
      if (mounted) {
        setState(() => error = context.l10n.hostEditorSaveFailed);
      }
    }
  }

  @override
  void dispose() {
    name.dispose();
    pem.dispose();
    passphrase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final hosts = widget.repository.hosts
        .where((h) => widget.repository.credentials[h.id]?.keyId == id)
        .toList();
    return Material(
      color: colors.surfaceContainerLow,
      child: Column(
        children: [
          SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      generating
                          ? l10n.keyLibraryGenerate
                          : _saved == null
                          ? l10n.keyLibraryNew
                          : l10n.keyLibraryEdit,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    key: const Key('key-editor-close'),
                    tooltip: l10n.auxCommonClose,
                    onPressed: busy ? null : widget.onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  key: const Key('key-name'),
                  controller: name,
                  enabled: !busy,
                  decoration: InputDecoration(labelText: l10n.keyLibraryName),
                ),
                const SizedBox(height: 12),
                if (_saved != null) ...[
                  Text(
                    _saved!.algorithm,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    _saved!.fingerprint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('key-copy-public'),
                    onPressed: busy ? null : _copyPublic,
                    icon: const Icon(Icons.copy_outlined),
                    label: Text(l10n.keyLibraryCopyPublic),
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(l10n.keyLibraryPublic),
                    children: [
                      SelectableText(
                        _saved!.publicKey,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.keyLibraryReplaceNote,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                ],
                if (generating) ...[
                  DropdownButtonFormField<SshKeyAlgorithm>(
                    key: const Key('key-algorithm'),
                    initialValue: algorithm,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.keyLibraryAlgorithm,
                    ),
                    items: [
                      for (final type in SshKeyAlgorithm.values)
                        DropdownMenuItem(value: type, child: Text(type.label)),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() => algorithm = value!),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.keyLibraryGenerateNote,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                ],
                if (!generating)
                  TextField(
                    key: const Key('key-private'),
                    controller: pem,
                    enabled: !busy,
                    onChanged: (_) => setState(() {}),
                    minLines: 4,
                    maxLines: 6,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: _saved == null
                          ? l10n.keyLibraryPrivate
                          : l10n.keyLibraryReplace,
                    ),
                  ),
                if (!generating) const SizedBox(height: 12),
                TextField(
                  key: const Key('key-passphrase'),
                  controller: passphrase,
                  enabled: !busy && (_saved == null || pem.text.isNotEmpty),
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: l10n.hostEditorPassphrase,
                  ),
                ),
                const SizedBox(height: 12),
                if (!generating)
                  OutlinedButton.icon(
                    key: const Key('key-import-file'),
                    onPressed: busy ? null : importFile,
                    icon: const Icon(Icons.file_open_outlined),
                    label: Text(l10n.keyLibraryImport),
                  ),
                const SizedBox(height: 16),
                if (_saved != null) ...[
                  Text(
                    l10n.keyLibraryReferences,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (hosts.isEmpty)
                    Text(
                      l10n.keyLibraryNoReferences,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  for (final host in hosts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.dns_outlined),
                      title: Text(
                        host.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        host.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: busy ? null : () => widget.onEditHost(host),
                    ),
                  const SizedBox(height: 16),
                ],
                Text(
                  l10n.keyLibraryNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(error!, style: TextStyle(color: colors.error)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('key-save'),
                onPressed: busy ? null : save,
                child: Text(
                  generating
                      ? (busy
                            ? l10n.keyLibraryGenerating
                            : l10n.keyLibraryGenerateSave)
                      : l10n.hostEditorSave,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
