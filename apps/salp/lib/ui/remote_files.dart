import 'dart:io';

import '../core/platform_files.dart';

import 'package:material_ui/material_ui.dart';

import '../core/remote_files.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

/// A separate file workspace; no terminal or SSH session is required.
Future<void> showRemoteFiles(
  BuildContext context,
  Repository repository,
) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => RemoteFilesPage(repository: repository)),
  );
}

typedef RemoteFileClientFactory = RemoteFileClient Function(
  RemoteFileConnection,
);

class RemoteFilesPage extends StatefulWidget {
  const RemoteFilesPage({
    super.key,
    required this.repository,
    this.clientFactory,
    this.pickUpload,
    this.pickDownload,
  });
  final Repository repository;
  final RemoteFileClientFactory? clientFactory;
  final Future<String?> Function()? pickUpload;
  final Future<String?> Function(String name)? pickDownload;

  @override
  State<RemoteFilesPage> createState() => _RemoteFilesPageState();
}

class _RemoteFilesPageState extends State<RemoteFilesPage> {
  final endpoint = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  RemoteFileProtocol protocol = RemoteFileProtocol.ftp;
  RemoteFileClient? client;
  List<String> path = [];
  List<RemoteFileEntry> entries = [];
  bool busy = false;
  String? selected;
  Object? error;
  String? status;
  late final authority = widget.repository.epoch;

  @override
  void dispose() {
    endpoint.dispose();
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _work(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      status = null;
    });
    try {
      widget.repository.checkAuthority(authority);
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is LocalizedException
              ? e
              : LocalizedException((l) => l.remoteFilesOperationFailed),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _load(List<String> target) async {
    final result = await client!.list(target);
    if (!mounted) return;
    widget.repository.checkAuthority(authority);
    setState(() {
      entries = result;
      path = List.of(target);
      selected = null;
    });
  }

  Future<void> _connect() => _work(() async {
    final connection = RemoteFileConnection(
      protocol,
      endpoint.text.trim(),
      username.text,
      password.text,
    );
    final candidate =
        widget.clientFactory?.call(connection) ??
        ProcessRemoteFileClient(connection);
    final result = await candidate.list([]);
    if (!mounted) return;
    widget.repository.checkAuthority(authority);
    setState(() {
      client = candidate;
      entries = result;
      path = [];
      selected = null;
    });
    password.clear();
  });

  Future<String?> _name(String title, {String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    String? validation;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          void submit() {
            try {
              validateRemoteName(controller.text);
              if (entries.any((e) => e.name == controller.text) &&
                  controller.text != initial) {
                throw LocalizedFormatException((l) => l.remoteFilesNameExists);
              }
              Navigator.pop(context, controller.text);
            } catch (e) {
              update(() => validation = e.toString());
            }
          }

          return AlertDialog(
            title: Text(title),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
            ),
            content: TextField(
              key: const Key('remote-name'),
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.l10n.remoteFilesName,
                errorText: validation,
              ),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.remoteFilesCancel),
              ),
              FilledButton(
                key: const Key('remote-name-confirm'),
                onPressed: submit,
                child: Text(context.l10n.remoteFilesConfirm),
              ),
            ],
          );
        },
      ),
    );
    // Dialog exit animations may still reference the controller.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    return value;
  }

  Future<bool> _confirm(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.remoteFilesConfirm),
          content: Text(message),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.remoteFilesCancel),
            ),
            FilledButton(
              key: const Key('remote-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.remoteFilesConfirm),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _mkdir() => _work(() async {
    final name = await _name(context.l10n.remoteFilesNewFolder);
    if (name == null || !mounted) return;
    widget.repository.checkAuthority(authority);
    await client!.mkdir(path, name);
    await _load(path);
  });

  Future<void> _rename(RemoteFileEntry entry) => _work(() async {
    final name = await _name(
      context.l10n.remoteFilesRename,
      initial: entry.name,
    );
    if (name == null || name == entry.name || !mounted) return;
    widget.repository.checkAuthority(authority);
    await client!.rename(path, entry.name, name);
    await _load(path);
  });

  Future<void> _delete(RemoteFileEntry entry) => _work(() async {
    if (!await _confirm(context.l10n.remoteFilesDeletePrompt(entry.name)) ||
        !mounted) {
      return;
    }
    widget.repository.checkAuthority(authority);
    await client!.delete(path, entry);
    await _load(path);
  });

  Future<void> _upload() => _work(() async {
    final local = widget.pickUpload != null
        ? await widget.pickUpload!()
        : (await PlatformFiles.pickFile())?.path;
    if (local == null || !mounted) return;
    final name = File(local).uri.pathSegments.last;
    validateRemoteName(name);
    if (entries.any((e) => e.name == name && e.directory)) {
      throw LocalizedFormatException((l) => l.remoteFilesNameExists);
    }
    if (!await _confirm(context.l10n.remoteFilesUploadPrompt(name)) ||
        !mounted) {
      return;
    }
    widget.repository.checkAuthority(authority);
    await client!.upload(path, name, local);
    await _load(path);
    if (mounted) {
      setState(() => status = context.l10n.remoteFilesTransferred(name));
    }
  });

  Future<void> _download(RemoteFileEntry entry) => _work(() async {
    final directory = widget.pickDownload == null
        ? await PlatformFiles.pickDirectory()
        : null;
    final local = widget.pickDownload != null
        ? await widget.pickDownload!(entry.name)
        : directory == null
        ? null
        : '${directory.toFilePath()}${Platform.pathSeparator}${entry.name}';
    if (local == null || !mounted) return;
    if (await File(local).exists()) {
      if (!mounted ||
          !await _confirm(context.l10n.remoteFilesOverwritePrompt(local))) {
        return;
      }
    }
    if (!mounted) return;
    widget.repository.checkAuthority(authority);
    await client!.download(path, entry.name, local);
    if (mounted) {
      setState(() => status = context.l10n.remoteFilesTransferred(entry.name));
    }
  });

  Widget _button(
    String key,
    IconData icon,
    String label,
    VoidCallback? action,
  ) => TextButton.icon(
    key: Key(key),
    onPressed: busy ? null : action,
    icon: Icon(icon, size: 18),
    label: Text(label),
  );

  Widget _connectionForm() {
    final l = context.l10n;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(SalpTokens.space4),
          children: [
            Text(
              l.remoteFilesConnectHint,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: SalpTokens.space4),
            DropdownButtonFormField<RemoteFileProtocol>(
              key: const Key('remote-protocol'),
              initialValue: protocol,
              decoration: InputDecoration(labelText: l.remoteFilesProtocol),
              items: [
                for (final p in RemoteFileProtocol.values)
                  DropdownMenuItem(
                    value: p,
                    child: Text(switch (p) {
                      RemoteFileProtocol.ftp => 'FTP / FTPS',
                      RemoteFileProtocol.webdav => 'WebDAV',
                      RemoteFileProtocol.smb => 'SMB',
                    }),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (value) => setState(() => protocol = value!),
            ),
            const SizedBox(height: SalpTokens.space3),
            TextField(
              key: const Key('remote-endpoint'),
              controller: endpoint,
              enabled: !busy,
              decoration: InputDecoration(
                labelText: l.remoteFilesEndpoint,
                hintText: switch (protocol) {
                  RemoteFileProtocol.ftp => 'ftp://host/path/',
                  RemoteFileProtocol.webdav => 'https://host/dav/',
                  RemoteFileProtocol.smb => 'smb://host/share/',
                },
              ),
            ),
            const SizedBox(height: SalpTokens.space3),
            TextField(
              key: const Key('remote-username'),
              controller: username,
              enabled: !busy,
              decoration: InputDecoration(labelText: l.remoteFilesUsername),
            ),
            const SizedBox(height: SalpTokens.space3),
            TextField(
              key: const Key('remote-password'),
              controller: password,
              enabled: !busy,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(labelText: l.remoteFilesPassword),
              onSubmitted: busy ? null : (_) => _connect(),
            ),
            const SizedBox(height: SalpTokens.space4),
            FilledButton.icon(
              key: const Key('remote-connect'),
              onPressed: busy ? null : _connect,
              icon: const Icon(Icons.link),
              label: Text(l.remoteFilesConnect),
            ),
          ],
        ),
      ),
    );
  }

  Widget _browser() {
    final l = context.l10n;
    final entry = entries.where((e) => e.name == selected).firstOrNull;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: SalpTokens.space2),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _button(
                'remote-up',
                Icons.arrow_upward,
                l.remoteFilesUp,
                path.isEmpty
                    ? null
                    : () =>
                          _work(() => _load(path.sublist(0, path.length - 1))),
              ),
              _button(
                'remote-refresh',
                Icons.refresh,
                l.remoteFilesRefresh,
                () => _work(() => _load(path)),
              ),
              _button(
                'remote-upload',
                Icons.upload_file,
                l.remoteFilesUpload,
                _upload,
              ),
              _button(
                'remote-mkdir',
                Icons.create_new_folder_outlined,
                l.remoteFilesNewFolder,
                _mkdir,
              ),
              _button(
                'remote-download',
                Icons.download,
                l.remoteFilesDownload,
                entry == null || entry.directory
                    ? null
                    : () => _download(entry),
              ),
              _button(
                'remote-rename',
                Icons.edit_outlined,
                l.remoteFilesRename,
                entry == null ? null : () => _rename(entry),
              ),
              _button(
                'remote-delete',
                Icons.delete_outline,
                l.remoteFilesDelete,
                entry == null ? null : () => _delete(entry),
              ),
              _button(
                'remote-disconnect',
                Icons.link_off,
                l.remoteFilesDisconnect,
                () => setState(() {
                  client = null;
                  entries = [];
                  selected = null;
                  path = [];
                  status = null;
                }),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(SalpTokens.space2),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SelectableText(
              '/${path.join('/')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: entries.isEmpty
              ? Center(child: Text(l.remoteFilesEmpty))
              : ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return ListTile(
                      key: ValueKey('remote-entry-${entry.name}'),
                      dense: true,
                      selected: selected == entry.name,
                      selectedTileColor: Theme.of(context)
                          .colorScheme
                          .primaryContainer
                          .withValues(alpha: SalpTokens.selectionAlpha),
                      leading: Icon(
                        entry.directory
                            ? Icons.folder_outlined
                            : Icons.insert_drive_file_outlined,
                      ),
                      title: Text(
                        entry.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        entry.directory
                            ? l.remoteFilesFolder
                            : entry.size == null
                            ? l.remoteFilesFile
                            : l.remoteFilesBytes(entry.size!),
                      ),
                      onTap: busy
                          ? null
                          : () => setState(() => selected = entry.name),
                      trailing: entry.directory
                          ? IconButton(
                              tooltip: l.remoteFilesOpen,
                              onPressed: busy
                                  ? null
                                  : () => _work(
                                      () => _load([...path, entry.name]),
                                    ),
                              icon: const Icon(Icons.chevron_right),
                            )
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.remoteFilesTitle)),
      body: Column(
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          if (error != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(SalpTokens.space3),
              color: Theme.of(context).colorScheme.errorContainer,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline,
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: SalpTokens.space2),
                  Expanded(
                    child: Text(
                      error.toString(),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (status != null)
            Padding(
              padding: const EdgeInsets.all(SalpTokens.space2),
              child: Text(status!),
            ),
          Expanded(child: client == null ? _connectionForm() : _browser()),
        ],
      ),
    );
  }
}
