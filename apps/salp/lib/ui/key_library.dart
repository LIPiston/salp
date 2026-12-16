import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../core/ssh_key.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'key_editor.dart';
import 'sensitive_authentication.dart';

class KeyLibrary extends StatefulWidget {
  const KeyLibrary({
    super.key,
    required this.repository,
    required this.legacy,
    required this.onEditHost,
    this.query = '',
  });
  final Repository repository;
  final Widget legacy;
  final Future<void> Function(Host) onEditHost;
  final String query;
  @override
  State<KeyLibrary> createState() => _KeyLibraryState();
}

class _KeyLibraryState extends State<KeyLibrary> {
  final search = TextEditingController();
  GlobalKey<KeyEditorState>? _editor;
  SavedSshKey? _selected;
  void Function()? _authorization;
  bool _legacy = false, _opening = false;
  bool _generate = false;
  String? _error;
  Repository get repo => widget.repository;
  @override
  void initState() {
    super.initState();
    repo.revision.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    repo.revision.removeListener(_changed);
    search.dispose();
    super.dispose();
  }

  Future<bool> _close() async {
    if (_editor == null) return true;
    if (!(await _editor?.currentState?.canClose() ?? false) || !mounted) {
      return false;
    }
    setState(() {
      _editor = null;
      _selected = null;
      _authorization = null;
    });
    return true;
  }

  Future<void> _open([
    SavedSshKey? key,
    bool import = false,
    bool generate = false,
  ]) async {
    if (_opening || repo.locked) return;
    _opening = true;
    try {
      if (!await _close() || !mounted) return;
      final check = await authorizeSensitiveDialog(
        context,
        repo,
        SensitiveAction.credentialEdit,
      );
      if (!mounted || check == null) return;
      check();
      setState(() {
        _legacy = false;
        _selected = key;
        _generate = generate;
        _authorization = check;
        _editor = GlobalKey<KeyEditorState>();
        _error = null;
      });
      if (import) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _editor?.currentState?.importFile();
        });
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _delete(SavedSshKey key) async {
    if (_opening || repo.locked) return;
    if (repo.hosts.any((h) => repo.credentials[h.id]?.keyId == key.id)) {
      setState(() => _error = context.l10n.keyLibraryInUse);
      return;
    }
    final authority = repo.epoch;
    final check = await authorizeSensitiveDialog(
      context,
      repo,
      SensitiveAction.credentialEdit,
    );
    if (!mounted || check == null) return;
    if (!await confirmDialog(
          context,
          context.l10n.keyLibraryDelete,
          context.l10n.keyLibraryDeleteNote,
        ) ||
        !mounted) {
      return;
    }
    if (_selected?.id == key.id && !await _close()) return;
    try {
      await repo.removeSshKey(key.id, authority, authorize: check);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.keyLibraryInUse);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final query = '${widget.query} ${search.text}'.trim().toLowerCase();
    final keys =
        repo.sshKeys
            .where(
              (key) => '${key.name} ${key.algorithm} ${key.fingerprint}'
                  .toLowerCase()
                  .contains(query),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('key-generate'),
                  onPressed: () => _open(null, false, true),
                  icon: const Icon(Icons.vpn_key_outlined, size: 18),
                  label: Text(l10n.keyLibraryGenerate),
                ),
                TextButton.icon(
                  key: const Key('key-new'),
                  onPressed: () => _open(),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.keyLibraryNew),
                ),
                TextButton.icon(
                  key: const Key('key-import'),
                  onPressed: () => _open(null, true),
                  icon: const Icon(Icons.file_open_outlined, size: 18),
                  label: Text(l10n.keyLibraryImport),
                ),
                TextButton(
                  key: const Key('key-library-legacy'),
                  onPressed: () async {
                    if (await _close() && mounted) {
                      setState(() => _legacy = !_legacy);
                    }
                  },
                  child: Text(
                    _legacy ? l10n.keyLibrarySaved : l10n.keyLibraryLegacy,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_error!, style: TextStyle(color: colors.error)),
          ),
        Expanded(
          child: _legacy
              ? widget.legacy
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TextField(
                        key: const Key('key-search'),
                        controller: search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          labelText: l10n.keyLibrarySaved,
                        ),
                      ),
                    ),
                    Expanded(
                      child: keys.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.vpn_key_outlined,
                                      size: 40,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      l10n.keyLibraryEmpty,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 12),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 480,
                                      ),
                                      child: Text(
                                        l10n.keyLibraryNote,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final columns =
                                    ((constraints.maxWidth - 32 + 12) / 332)
                                        .floor()
                                        .clamp(1, 12);
                                final width =
                                    ((constraints.maxWidth -
                                                32 -
                                                (columns - 1) * 12) /
                                            columns)
                                        .clamp(0.0, 360.0);
                                return ListView(
                                  padding: const EdgeInsets.all(16),
                                  children: [
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 12,
                                      children: [
                                        for (final key in keys)
                                          SizedBox(
                                            width: width,
                                            child: Material(
                                              color: colors.surfaceContainerLow,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      SalpTokens.radiusControl,
                                                    ),
                                                side: BorderSide(
                                                  color: _selected?.id == key.id
                                                      ? colors.primary
                                                      : Colors.transparent,
                                                ),
                                              ),
                                              clipBehavior: Clip.antiAlias,
                                              child: InkWell(
                                                key: Key('key-card-${key.id}'),
                                                onTap: () => _open(key),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons.vpn_key_outlined,
                                                        color: colors.primary,
                                                      ),
                                                      const SizedBox(width: 12),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              key.name,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              '${key.algorithm} · ${repo.hosts.where((h) => repo.credentials[h.id]?.keyId == key.id).length} ${l10n.keyLibraryReferences}',
                                                              style:
                                                                  Theme.of(
                                                                        context,
                                                                      )
                                                                      .textTheme
                                                                      .bodySmall,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              key.fingerprint,
                                                              style:
                                                                  Theme.of(
                                                                        context,
                                                                      )
                                                                      .textTheme
                                                                      .bodySmall,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      IconButton(
                                                        key: Key(
                                                          'key-delete-${key.id}',
                                                        ),
                                                        tooltip: l10n
                                                            .auxSnippetsDelete,
                                                        onPressed: () =>
                                                            _delete(key),
                                                        icon: const Icon(
                                                          Icons.delete_outline,
                                                          size: 18,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                  ],
                ),
        ),
      ],
    );
    final editor = _editor == null
        ? null
        : KeyEditor(
            key: _editor,
            repository: repo,
            saved: _selected,
            generate: _generate,
            authorize: _authorization!,
            onClose: _close,
            onSaved: (key) => setState(() => _selected = key),
            onEditHost: (host) async {
              if (await _close() && mounted) await widget.onEditHost(host);
            },
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 740) {
          return Stack(
            children: [
              Offstage(offstage: editor != null, child: body),
              ?editor,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: body),
            if (editor != null) ...[
              const VerticalDivider(width: 1),
              SizedBox(width: 340, child: editor),
            ],
          ],
        );
      },
    );
  }
}
