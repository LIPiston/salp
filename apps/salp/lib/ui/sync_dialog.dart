import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/master_password.dart';
import '../core/repository.dart';
import '../core/sync.dart';
import '../core/sync_service.dart';
import '../core/sensitive_authentication.dart';
import '../l10n/localization.dart';
import 'sensitive_authentication.dart';
import 'sync_restore_dialog.dart';
import 'settings_components.dart';

class SyncDialog extends StatefulWidget {
  const SyncDialog({super.key, required this.repository});
  final Repository repository;
  @override
  State<SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends State<SyncDialog> {
  final panel = GlobalKey<SyncPanelState>();
  bool closing = false;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) close();
    },
    child: AlertDialog(
      title: Text(context.l10n.auxSyncTitle),
      content: SizedBox(
        width: 760,
        height: MediaQuery.sizeOf(context).height * .65,
        child: SyncPanel(key: panel, repository: widget.repository),
      ),
      actions: [
        TextButton(onPressed: close, child: Text(context.l10n.auxCommonClose)),
      ],
    ),
  );

  Future<void> close() async {
    if (closing) return;
    closing = true;
    if (await panel.currentState!.requestClose() && mounted) {
      Navigator.pop(context);
    }
    closing = false;
  }
}

class SyncPanel extends StatefulWidget {
  const SyncPanel({super.key, required this.repository, this.onChanged});
  final Repository repository;
  final VoidCallback? onChanged;
  @override
  State<SyncPanel> createState() => SyncPanelState();
}

class SyncPanelState extends State<SyncPanel> {
  bool _invalidated = false;
  Completer<bool>? _operation;
  final _scroll = ScrollController();
  late final int revealAuthority;
  late final url = TextEditingController(text: widget.repository.webDav['url']);
  late final username = TextEditingController(
    text: widget.repository.webDav['username'],
  );
  late final credential = TextEditingController(
    text: widget.repository.webDav['password'],
  );
  final master = TextEditingController();
  final remoteMaster = TextEditingController();
  WebDavClient? client;
  SyncService? service;
  PreparedSync? prepared;
  final choices = <String, SyncChoice>{};
  bool busy = false, reveal = false;
  bool quotaExceeded = false;
  void Function()? revealAuthorization;
  Object? message;

  @override
  void initState() {
    super.initState();
    revealAuthority = widget.repository.epoch;
    for (final controller in [
      url,
      username,
      credential,
      master,
      remoteMaster,
    ]) {
      controller.addListener(_draftChanged);
    }
  }

  bool get hasDraft =>
      url.text.trim() != (widget.repository.webDav['url'] ?? '') ||
      username.text != (widget.repository.webDav['username'] ?? '') ||
      credential.text != (widget.repository.webDav['password'] ?? '') ||
      master.text.isNotEmpty ||
      remoteMaster.text.isNotEmpty;

  void _draftChanged() {
    if (!_invalidated && mounted) {
      setState(() {});
      widget.onChanged?.call();
    }
  }

  void _checkActive() {
    if (_invalidated || !mounted) {
      throw LocalizedStateError((l10n) => l10n.auxSyncPageClosed);
    }
    widget.repository.checkAuthority(revealAuthority);
  }

  void invalidate() {
    _invalidated = true;
    prepared?.forget();
    prepared = null;
    choices.clear();
    reveal = false;
    revealAuthorization = null;
    client?.close();
    for (final controller in [
      url,
      username,
      credential,
      master,
      remoteMaster,
    ]) {
      controller.clear();
    }
  }

  Future<bool> requestClose() async {
    final operation = _operation;
    if (operation != null && !await operation.future) return false;
    if (!mounted || _invalidated) return false;
    if (!hasDraft) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) {
            final l10n = context.l10n;
            return AlertDialog(
              title: Text(l10n.auxSyncDiscardTitle),
              content: Text(l10n.auxSyncDiscardBody),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(l10n.auxSyncContinueEditing),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(l10n.auxSyncDiscard),
                ),
              ],
            );
          },
        ) ==
        true;
  }

  @override
  void dispose() {
    invalidate();
    _scroll.dispose();
    for (final controller in [
      url,
      username,
      credential,
      master,
      remoteMaster,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> prepare() async {
    if (busy || _invalidated) return;
    final operation = _operation = Completer<bool>();
    var succeeded = false;
    PreparedSync? next;
    final repo = widget.repository;
    prepared?.forget();
    setState(() {
      prepared = null;
      choices.clear();
      busy = true;
      message = null;
      quotaExceeded = false;
      reveal = false;
      revealAuthorization = null;
    });
    widget.onChanged?.call();
    try {
      _checkActive();
      if (repo.masterPassword == null) {
        throw LocalizedException((l10n) => l10n.auxSyncNeedMaster);
      }
      final password = master.text;
      final remotePassword = remoteMaster.text.isEmpty
          ? password
          : remoteMaster.text;
      if (!await MasterPassword.verify(password, repo.masterPassword!)) {
        throw LocalizedException((l10n) => l10n.auxSyncWrongMaster);
      }
      _checkActive();
      client?.close();
      client = WebDavClient(
        Uri.parse(url.text.trim()),
        username.text,
        credential.text,
      );
      final currentService = service = SyncService(repo, client!);
      final settings = {
        'url': url.text.trim(),
        'username': username.text,
        'password': credential.text,
      };
      await repo.update(
        (draft) => draft.webDav = settings,
        authority: revealAuthority,
      );
      _checkActive();
      next = await currentService.prepare(
        remotePassword,
        localPassword: password,
      );
      _checkActive();
      setState(() {
        prepared = next;
        choices.clear();
      });
      succeeded = true;
    } catch (e) {
      next?.forget();
      if (mounted && !_invalidated) {
        setState(() {
          quotaExceeded = e is SyncQuotaExceeded;
          message =
              e is SyncException ||
                  e is FormatException ||
                  e is LocalizedException
              ? e
              : LocalizedException((l10n) => l10n.auxSyncPreviewFailed);
        });
      }
    } finally {
      if (mounted && !_invalidated) {
        master.clear();
        remoteMaster.clear();
        setState(() => busy = false);
        widget.onChanged?.call();
      }
      operation.complete(succeeded);
      if (identical(_operation, operation)) _operation = null;
    }
  }

  Future<void> commit() async {
    if (busy || _invalidated || prepared == null) return;
    try {
      _checkActive();
    } catch (_) {
      invalidate();
      return;
    }
    if (prepared!.remainingBranches > 0) {
      setState(() {
        prepared!.acceptBranch(choices);
        choices.clear();
      });
      _scroll.jumpTo(0);
      return;
    }
    final operation = _operation = Completer<bool>();
    var succeeded = false;
    setState(() {
      busy = true;
      message = null;
    });
    widget.onChanged?.call();
    try {
      await service!.commit(prepared!, choices);
      _checkActive();
      setState(() {
        prepared = null;
        choices.clear();
        message = LocalizedException((l10n) => l10n.auxSyncCompleted);
      });
      succeeded = true;
    } catch (e) {
      if (mounted && !_invalidated) {
        setState(() {
          quotaExceeded = e is SyncQuotaExceeded;
          message = e is SyncException || e is LocalizedException
              ? e
              : LocalizedException((l10n) => l10n.auxSyncCommitFailed);
        });
      }
    } finally {
      if (mounted && !_invalidated) {
        setState(() => busy = false);
        widget.onChanged?.call();
      }
      operation.complete(succeeded);
      if (identical(_operation, operation)) _operation = null;
    }
  }

  void migrateAddress() {
    prepared?.forget();
    setState(() {
      prepared = null;
      choices.clear();
      quotaExceeded = false;
      reveal = false;
      revealAuthorization = null;
      final old = Uri.parse(url.text.trim());
      url.text = old
          .replace(
            path: '${old.path}.next-${DateTime.now().millisecondsSinceEpoch}',
          )
          .toString();
      message = LocalizedException((l10n) => l10n.auxSyncMigrated);
    });
  }

  Future<void> restoreBackup() async {
    prepared?.forget();
    setState(() {
      prepared = null;
      choices.clear();
      reveal = false;
      revealAuthorization = null;
    });
    final restored = await showDialog<bool>(
      context: context,
      builder: (_) => SyncRestoreDialog(repository: widget.repository),
    );
    if (mounted && restored == true) {
      setState(
        () => message = LocalizedException((l10n) => l10n.auxSyncRestored),
      );
    }
  }

  String describe(Object? value) {
    final l10n = context.l10n;
    if (value == null) return l10n.auxSyncDeletedEntry;
    if (reveal) {
      try {
        revealAuthorization?.call();
        if (revealAuthorization != null) {
          return const JsonEncoder.withIndent('  ').convert(value);
        }
      } catch (_) {
        // A stale preview must hide secrets until freshly authorized.
      }
    }
    if (value is Map && value['host'] is Map) {
      final h = value['host'] as Map;
      return l10n.auxSyncHostSummary(
        '${h['name']}',
        '${h['username']}@${h['address']}:${h['port']}',
        '${h['group']}',
        '${h['jumps']}',
      );
    }
    if (value is Map && value['sshKey'] is Map) {
      final key = value['sshKey'] as Map;
      return '${l10n.keyLibrarySaved}: ${key['name']} · ${key['algorithm']}';
    }
    if (value is Map && value['path'] is String) {
      return '${l10n.workspaceFieldGroup}: ${value['path']}';
    }
    return l10n.auxSyncSnippetHidden;
  }

  Future<void> changeReveal(bool value) async {
    if (!value) {
      setState(() {
        reveal = false;
        revealAuthorization = null;
      });
      return;
    }
    try {
      widget.repository.checkAuthority(revealAuthority);
      final preview = prepared;
      final check = await authorizeSensitiveDialog(
        context,
        widget.repository,
        SensitiveAction.secretReveal,
      );
      if (!mounted || check == null || preview != prepared) return;
      widget.repository.checkAuthority(revealAuthority);
      check();
      setState(() {
        revealAuthorization = check;
        reveal = true;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => message = LocalizedException((l10n) => l10n.auxSyncAuthExpired),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final draft = prepared;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text('$message', key: const Key('sync-result')),
                  ),
                if (draft == null) ...[
                  SettingsGroup(
                    title: l10n.auxSyncTitle,
                    description: l10n.auxSyncDescription,
                    children: [
                      TextField(
                        key: const Key('sync-url'),
                        controller: url,
                        enabled: !busy,
                        decoration: InputDecoration(
                          labelText: l10n.auxSyncUrlLabel,
                          hintText: l10n.auxSyncUrlHint,
                        ),
                      ),
                      Text(l10n.auxSyncUrlInfo),
                      TextField(
                        key: const Key('sync-username'),
                        controller: username,
                        enabled: !busy,
                        decoration: InputDecoration(
                          labelText: l10n.auxSyncUsernameLabel,
                        ),
                      ),
                      TextField(
                        key: const Key('sync-credential'),
                        controller: credential,
                        enabled: !busy,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: l10n.auxSyncPasswordLabel,
                        ),
                      ),
                      Text(l10n.auxSyncCredentialNote),
                    ],
                  ),
                  SettingsGroup(
                    title: l10n.auxSyncPrepareTitle,
                    description: l10n.auxSyncPrepareDescription,
                    children: [
                      TextField(
                        key: const Key('sync-master'),
                        controller: master,
                        enabled: !busy,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: l10n.auxSyncMasterLabel,
                        ),
                      ),
                      TextField(
                        key: const Key('sync-remote-master'),
                        controller: remoteMaster,
                        enabled: !busy,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: l10n.auxSyncRemoteMasterLabel,
                        ),
                      ),
                      Text(l10n.auxSyncMasterNote),
                    ],
                  ),
                ] else ...[
                  SettingsGroup(
                    title: l10n.auxSyncPreviewTitle,
                    children: [
                      Text(
                        l10n.auxSyncPreviewSummary(
                          draft.local.length,
                          draft.remote.length,
                          draft.merge.conflicts.length,
                        ),
                      ),
                      Text(l10n.auxSyncPreviewNote),
                      if (draft.hasMultipleBranches)
                        Text(
                          l10n.auxSyncBranchInfo(
                            draft.branchLabel,
                            draft.remainingBranches,
                          ),
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.auxSyncReveal),
                        value: reveal,
                        onChanged: busy ? null : changeReveal,
                      ),
                      if (draft.merge.conflicts.isEmpty)
                        Text(l10n.auxSyncNoConflicts),
                    ],
                  ),
                  for (final conflict in draft.merge.conflicts)
                    SettingsGroup(
                      title: conflict.key,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final left = _version(
                              draft.hasMultipleBranches
                                  ? l10n.auxSyncLocalConfirmed
                                  : l10n.auxSyncLocalVersion,
                              conflict.local,
                            );
                            final right = _version(
                              draft.branchLabel,
                              conflict.remote,
                            );
                            if (constraints.maxWidth < 520) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  left,
                                  const SizedBox(height: 12),
                                  right,
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: left),
                                const SizedBox(width: 12),
                                Expanded(child: right),
                              ],
                            );
                          },
                        ),
                        DropdownButton<SyncChoice>(
                          value: choices[conflict.key],
                          isExpanded: true,
                          hint: Text(l10n.auxSyncChooseVersion),
                          items: [
                            DropdownMenuItem(
                              value: SyncChoice.local,
                              child: Text(
                                draft.hasMultipleBranches
                                    ? l10n.auxSyncKeepMerged
                                    : l10n.auxSyncKeepLocal,
                              ),
                            ),
                            DropdownMenuItem(
                              value: SyncChoice.remote,
                              child: Text(
                                draft.hasMultipleBranches
                                    ? l10n.auxSyncTakeBranch
                                    : l10n.auxSyncKeepRemote,
                              ),
                            ),
                          ],
                          onChanged: busy
                              ? null
                              : (v) =>
                                    setState(() => choices[conflict.key] = v!),
                        ),
                      ],
                    ),
                ],
                SettingsGroup(
                  title: l10n.auxSyncBackupTitle,
                  children: [
                    if ([
                      'local',
                      'remote',
                      'undo',
                    ].any((v) => widget.repository.syncBackup[v] is Map))
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: busy ? null : restoreBackup,
                          child: Text(l10n.auxSyncRestoreBackup),
                        ),
                      )
                    else
                      Text(l10n.auxSyncNoBackup),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (quotaExceeded)
                TextButton(
                  onPressed: busy ? null : migrateAddress,
                  child: Text(l10n.auxSyncMigrate),
                ),
              if (draft != null)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          draft.forget();
                          prepared = null;
                          choices.clear();
                          message = null;
                          quotaExceeded = false;
                          reveal = false;
                          revealAuthorization = null;
                          widget.onChanged?.call();
                        }),
                  child: Text(l10n.auxSyncReprepare),
                ),
              FilledButton(
                onPressed: busy
                    ? null
                    : draft == null
                    ? prepare
                    : draft.consumed ||
                          choices.length != draft.merge.conflicts.length
                    ? null
                    : commit,
                child: Text(
                  busy
                      ? l10n.auxSyncBusy
                      : draft == null
                      ? l10n.auxSyncPrepare
                      : draft.remainingBranches > 0
                      ? l10n.auxSyncNextBranch
                      : l10n.auxSyncCommit,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _version(String title, Object? value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      SelectableText(describe(value)),
    ],
  );
}
