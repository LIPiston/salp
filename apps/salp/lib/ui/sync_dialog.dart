import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/master_password.dart';
import '../core/repository.dart';
import '../core/sync.dart';
import '../core/sync_service.dart';
import '../core/sensitive_authentication.dart';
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
      title: const Text('WebDAV 加密同步'),
      content: SizedBox(
        width: 760,
        height: MediaQuery.sizeOf(context).height * .65,
        child: SyncPanel(key: panel, repository: widget.repository),
      ),
      actions: [TextButton(onPressed: close, child: const Text('关闭'))],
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
  String? message;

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

  String get status => busy
      ? '同步处理中…'
      : hasDraft
      ? '连接信息尚未提交'
      : prepared != null
      ? '预览待确认 · 尚未同步'
      : '连接配置仅保存在本机';

  void _draftChanged() {
    if (!_invalidated && mounted) {
      setState(() {});
      widget.onChanged?.call();
    }
  }

  void _checkActive() {
    if (_invalidated || !mounted) throw StateError('同步页面已关闭');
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
          builder: (context) => AlertDialog(
            title: const Text('放弃未提交的同步信息？'),
            content: const Text('关闭不会保存连接配置或连接服务器。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('继续编辑'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('放弃修改'),
              ),
            ],
          ),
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
        throw const SyncException('请先在安全设置中创建主密码');
      }
      final password = master.text;
      final remotePassword = remoteMaster.text.isEmpty
          ? password
          : remoteMaster.text;
      if (!await MasterPassword.verify(password, repo.masterPassword!)) {
        throw const SyncException('主密码不正确');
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
          message = e is SyncException || e is FormatException
              ? e.toString()
              : '无法完成同步预览；请检查连接和授权状态';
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
        message = '同步完成；双方同步前版本已保存在本地加密备份中';
      });
      succeeded = true;
    } catch (e) {
      if (mounted && !_invalidated) {
        setState(() {
          quotaExceeded = e is SyncQuotaExceeded;
          message = e is SyncException
              ? e.toString()
              : '同步未完成；本地数据与双方备份保留。请重新预览核对远端状态';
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
      message = '已填写新的同步地址。请输入主密码并预览，将当前本地记录发布到新地址；旧地址的全部历史继续保留。其他设备需改用这个新地址，再预览合并其离线修改。';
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
      setState(() => message = '已恢复本地记录，恢复前版本可撤销；远端尚未修改');
    }
  }

  String describe(Object? value) {
    if (value == null) return '删除此条目';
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
      return '${h['name']}\n${h['username']}@${h['address']}:${h['port']}\n分组：${h['group']}\n跳板：${h['jumps']}\n凭据已隐藏';
    }
    return '片段内容已隐藏；显示详细内容后可比较';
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
      if (mounted) setState(() => message = '预览授权已失效，请重新打开同步');
    }
  }

  @override
  Widget build(BuildContext context) {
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
                    child: Text(message!, key: const Key('sync-result')),
                  ),
                if (draft == null) ...[
                  SettingsGroup(
                    title: 'WebDAV 加密同步',
                    description: '同步主机、分组、密码、私钥和片段。外观偏好与主机密钥信任保留在本机。',
                    children: [
                      TextField(
                        key: const Key('sync-url'),
                        controller: url,
                        enabled: !busy,
                        decoration: const InputDecoration(
                          labelText: 'HTTPS 文件地址',
                          hintText: 'https://example.com/dav/salp.vault',
                        ),
                      ),
                      const Text(
                        '填写现有目录中的同步地址；应用会创建相邻的加密版本目录。已有旧文件保留原样，请先升级所有设备。',
                      ),
                      TextField(
                        key: const Key('sync-username'),
                        controller: username,
                        enabled: !busy,
                        decoration: const InputDecoration(
                          labelText: 'WebDAV 用户名',
                        ),
                      ),
                      TextField(
                        key: const Key('sync-credential'),
                        controller: credential,
                        enabled: !busy,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'WebDAV 密码或应用密码',
                        ),
                      ),
                      const Text('连接配置仅保存在本机加密保险库。服务器只能看到加密文件的大小和修改时间。'),
                    ],
                  ),
                  SettingsGroup(
                    title: '准备同步',
                    description: '点击“保存连接并预览”会保存上方配置，并连接服务器读取加密记录。',
                    children: [
                      TextField(
                        key: const Key('sync-master'),
                        controller: master,
                        enabled: !busy,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: '应用主密码'),
                      ),
                      TextField(
                        key: const Key('sync-remote-master'),
                        controller: remoteMaster,
                        enabled: !busy,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: '远端新主密码（通常留空）',
                        ),
                      ),
                      const Text(
                        '其他设备更改主密码后，在此输入新密码；同步成功后本机也会改用新密码。主密码不会保存或发送给服务器。',
                      ),
                    ],
                  ),
                ] else ...[
                  SettingsGroup(
                    title: '同步预览',
                    children: [
                      Text(
                        '${draft.local.length} 项本地记录 · ${draft.remote.length} 项远端记录 · ${draft.merge.conflicts.length} 项冲突',
                      ),
                      const Text('独立修改会自动合并。冲突必须逐项选择，上传前会保存双方加密备份。'),
                      if (draft.hasMultipleBranches)
                        Text(
                          '${draft.branchLabel}\n左侧为本地及已确认的合并结果；右侧为本次远端分支。尚余 ${draft.remainingBranches} 个分支，全部确认后才上传。',
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('显示详细内容（含密码、私钥）'),
                        value: reveal,
                        onChanged: busy ? null : changeReveal,
                      ),
                      if (draft.merge.conflicts.isEmpty)
                        const Text('没有冲突，可以同步'),
                    ],
                  ),
                  for (final conflict in draft.merge.conflicts)
                    SettingsGroup(
                      title: conflict.key,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final left = _version(
                              draft.hasMultipleBranches ? '本地与已确认分支' : '本地版本',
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
                          hint: const Text('选择保留版本'),
                          items: [
                            DropdownMenuItem(
                              value: SyncChoice.local,
                              child: Text(
                                draft.hasMultipleBranches ? '保留当前合并结果' : '保留本地',
                              ),
                            ),
                            DropdownMenuItem(
                              value: SyncChoice.remote,
                              child: Text(
                                draft.hasMultipleBranches ? '采用此分支' : '保留远端',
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
                  title: '本地加密备份',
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
                          child: const Text('恢复同步备份'),
                        ),
                      )
                    else
                      const Text('暂无记录。同步前会保存双方版本，恢复仅修改本机记录。'),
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
                  child: const Text('迁移到新同步地址'),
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
                  child: const Text('重新预览'),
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
                      ? '处理中…'
                      : draft == null
                      ? '保存连接并预览'
                      : draft.remainingBranches > 0
                      ? '确认并处理下一分支'
                      : '同步已确认的版本',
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
