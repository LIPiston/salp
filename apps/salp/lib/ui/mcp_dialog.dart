import 'form_surface.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/mcp.dart';
import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../l10n/localization.dart';
import 'dialogs.dart';
import 'logs_dialog.dart';
import 'sensitive_authentication.dart';
import 'settings_components.dart';

Future<bool> mcpApprovalDialog(
  BuildContext context,
  McpApproval approval,
) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final l10n = context.l10n;
        return AlertDialog(
          title: Text(l10n.mcpApprovalTitle(approval.agent.name)),
          content: SizedBox(
            width: 600,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${approval.host.label} · ${approval.host.username}@${approval.host.endpoint}',
                  ),
                  const SizedBox(height: 12),
                  Text(approval.operation),
                  if (approval.sessionId != null)
                    Text(l10n.mcpApprovalSession(approval.sessionId!)),
                  const SizedBox(height: 12),
                  SelectableText(
                    approval.exactDisplay,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  if (approval.bytes != null)
                    Text(l10n.mcpApprovalBytes(approval.bytes!.length)),
                  const SizedBox(height: 12),
                  Text(l10n.mcpApprovalWarning),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.mcpDeny),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.mcpApproveOnce),
            ),
          ],
        );
      },
    ) ??
    false;

class McpDialog extends StatefulWidget {
  const McpDialog({
    super.key,
    required this.repository,
    required this.server,
    this.embedded = false,
    this.active = true,
    this.onClose,
    this.startupMessage,
    this.onStartupNoticeCleared,
  });
  final Repository repository;
  final McpServer server;
  final bool embedded;
  final bool active;
  final VoidCallback? onClose;
  final String? startupMessage;
  final VoidCallback? onStartupNoticeCleared;
  @override
  State<McpDialog> createState() => _McpDialogState();
}

class _McpDialogState extends State<McpDialog> {
  final name = TextEditingController();
  late final TextEditingController port;
  late final TextEditingController address;
  late final TextEditingController allowedHosts;
  final hosts = <String>{};
  bool allHosts = false;
  late final authority = widget.repository.epoch;
  bool busy = false;
  bool _clientsAuthorized = false;
  void Function()? _clientsGuard;
  String? message, createdToken;

  @override
  void initState() {
    super.initState();
    widget.server.addListener(_serverChanged);
    final listen = widget.repository.mcpListen;
    address = TextEditingController(
      text:
          listen['address'] is String &&
              (listen['address'] as String).isNotEmpty
          ? listen['address'] as String
          : '127.0.0.1',
    );
    port = TextEditingController(
      text: '${listen['port'] is int ? listen['port'] : McpServer.defaultPort}',
    );
    allowedHosts = TextEditingController(
      text: _listText(listen['allowedHosts']),
    );
  }

  @override
  void didUpdateWidget(McpDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.server != widget.server) {
      oldWidget.server.removeListener(_serverChanged);
      widget.server.addListener(_serverChanged);
    }
    if (oldWidget.active && !widget.active) {
      // Leaving the section hides both the one-time token and the unlocked
      // client management view; returning requires authorization again.
      createdToken = null;
      _clientsAuthorized = false;
      _clientsGuard = null;
    }
  }

  void _serverChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.server.removeListener(_serverChanged);
    // A newly created token exists only while this page is alive.
    createdToken = null;
    name.dispose();
    port.dispose();
    address.dispose();
    allowedHosts.dispose();
    super.dispose();
  }

  static String _listText(Object? value) =>
      value is List ? value.whereType<String>().join(', ') : '';

  static List<String> _entries(String text) =>
      text.split(RegExp(r'[,\s]+')).where((s) => s.isNotEmpty).toList();

  static String _describe(Object error) => switch (error) {
    FormatException() => error.message,
    StateError() => error.message.toString(),
    UnsupportedError() => error.message ?? '当前平台不支持',
    _ => '服务操作失败',
  };

  McpListenConfig _readConfig() {
    final value = int.tryParse(port.text.trim());
    if (value == null) throw const FormatException('端口无效');
    return McpServer.validateListen(
      address: address.text.trim(),
      port: value,
      allowedHosts: _entries(allowedHosts.text),
    );
  }

  McpListenConfig? _savedConfig() {
    try {
      final listen = widget.repository.mcpListen;
      final savedAddress = listen['address'];
      final savedPort = listen['port'];
      if (savedAddress is! String || savedPort is! int) return null;
      return McpServer.validateListen(
        address: savedAddress,
        port: savedPort,
        allowedHosts: (listen['allowedHosts'] as List? ?? const [])
            .whereType<String>()
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }

  String get _runtimeText {
    if (busy) return '正在切换…';
    if (widget.server.running) return '运行中 · ${widget.server.url}';
    return widget.repository.mcpAutoStart ? '未运行（启用意图已保存）' : '未运行';
  }

  Future<void> _setEnabled(bool enabled) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (enabled) {
        // Validate before asking for authorization or touching the vault.
        final config = _readConfig();
        final guard = await authorizeSensitiveDialog(
          context,
          widget.repository,
          SensitiveAction.mcpConfigure,
        );
        if (guard == null || !mounted) return;
        var confirmed = false;
        if (!config.isLoopback) {
          confirmed = await confirmDialog(
            context,
            '允许非回环明文监听？',
            '监听 ${config.bind.address}:${config.port} 会让其他设备有机会连接。HTTP会明文传输agent密钥、命令和输出，旁路监听者可能取得远端操作权限。这不适合直接暴露到公网。仅允许以下主机头：${config.effectiveHosts.join(', ')}。',
          );
          if (!confirmed || !mounted) return;
        }
        guard();
        try {
          await widget.repository.setMcpStartup(
            true,
            config.toJson(),
            authority,
          );
        } catch (error) {
          if (mounted) {
            setState(() => message = '启用意图保存失败，未启动 MCP：${_describe(error)}');
          }
          return;
        }
        if (widget.server.running) {
          widget.onStartupNoticeCleared?.call();
          return;
        }
        try {
          await widget.server.start(
            port: config.port,
            address: config.bind.address,
            allowedHosts: config.allowedHosts,
            confirmedNonLoopback: confirmed,
          );
        } catch (error) {
          if (mounted) {
            setState(() => message = 'MCP 启动失败：${_describe(error)}');
          }
          return;
        }
        widget.onStartupNoticeCleared?.call();
      } else {
        // Stopping the service is as sensitive as configuring it: the entry
        // gate used to protect both. Authenticate before touching the saved
        // intent or the running server.
        final guard = await authorizeSensitiveDialog(
          context,
          widget.repository,
          SensitiveAction.mcpConfigure,
        );
        if (guard == null || !mounted) return;
        guard();
        if (widget.repository.mcpAutoStart) {
          try {
            await widget.repository.setMcpStartup(
              false,
              widget.repository.mcpListen,
              authority,
            );
          } catch (error) {
            if (mounted) {
              setState(() => message = '关闭自启失败，MCP 状态未改变：${_describe(error)}');
            }
            return;
          }
        }
        try {
          // Also cancel an auto-start retry that has not bound a listener yet.
          await widget.server.close();
        } catch (error) {
          if (mounted) {
            setState(() => message = '自启已关闭，但停止 MCP 失败：${_describe(error)}');
          }
          return;
        }
        widget.onStartupNoticeCleared?.call();
      }
      if (mounted) setState(() => message = null);
    } catch (error) {
      if (mounted) {
        setState(
          () => message = error is FormatException
              ? error.message
              : '服务操作失败，请检查地址、端口与授权状态',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _retryStart() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    widget.onStartupNoticeCleared?.call();
    try {
      final config = _savedConfig();
      if (config == null) throw const FormatException('已保存的监听配置无效');
      // Retrying a manual start is the same sensitive action as enabling.
      final guard = await authorizeSensitiveDialog(
        context,
        widget.repository,
        SensitiveAction.mcpConfigure,
      );
      if (guard == null || !mounted) return;
      var confirmed = false;
      if (!config.isLoopback) {
        confirmed = await confirmDialog(
          context,
          '允许非回环明文监听？',
          '监听 ${config.bind.address}:${config.port} 会让其他设备有机会连接。HTTP会明文传输agent密钥、命令和输出，旁路监听者可能取得远端操作权限。这不适合直接暴露到公网。仅允许以下主机头：${config.effectiveHosts.join(', ')}。',
        );
        if (!confirmed || !mounted) return;
      }
      guard();
      widget.repository.checkAuthority(authority);
      await widget.server.start(
        port: config.port,
        address: config.bind.address,
        allowedHosts: config.allowedHosts,
        confirmedNonLoopback: confirmed,
      );
      widget.onStartupNoticeCleared?.call();
      if (mounted) setState(() => message = null);
    } catch (error) {
      if (mounted) {
        setState(() => message = 'MCP 启动失败：${_describe(error)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _unlockClients() async {
    final guard = await authorizeSensitiveDialog(
      context,
      widget.repository,
      SensitiveAction.mcpConfigure,
    );
    if (guard == null || !mounted) return;
    setState(() {
      _clientsAuthorized = true;
      _clientsGuard = guard;
      message = null;
    });
  }

  void _checkClientsGuard() {
    if (!_clientsAuthorized) throw StateError('请先解锁管理');
    _clientsGuard?.call();
  }

  Future<void> create() async {
    final repo = widget.repository;
    final scope = allHosts ? [McpAgent.allHosts] : hosts.toList();
    if (scope.isEmpty || name.text.trim().isEmpty) {
      setState(() => message = context.l10n.mcpNameRequired);
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      repo.checkAuthority(authority);
      _checkClientsGuard();
      final agent = McpAgent.create(name.text.trim(), scope);
      await repo.update(
        (draft) => draft.mcpAgents.add(agent.toJson()),
        authority: authority,
      );
      repo.checkAuthority(authority);
      if (mounted) {
        setState(() {
          createdToken = agent.token;
          message = allHosts
              ? context.l10n.mcpCreatedAllHosts
              : context.l10n.mcpCreated;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          message = context.l10n.mcpCreateFailed;
          _clientsAuthorized = false;
          _clientsGuard = null;
          createdToken = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _setKeepOnSystemLock(bool enabled) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final guard = await authorizeSensitiveDialog(
        context,
        widget.repository,
        SensitiveAction.mcpConfigure,
      );
      if (guard == null || !mounted || !widget.active) return;
      await widget.repository.setMcpKeepOnSystemLock(
        enabled,
        authority,
        authorize: guard,
      );
    } catch (_) {
      if (mounted) setState(() => message = context.l10n.mcpServiceOpFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _setMode(McpMode mode) async {
    if (busy || mode == widget.repository.mcpMode) return;
    final l10n = context.l10n;
    if (mode == McpMode.yolo &&
        !await confirmDialog(context, l10n.mcpYoloTitle, l10n.mcpYoloBody)) {
      return;
    }
    if (!mounted) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await widget.repository.setMcpMode(mode, authority);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => message = l10n.mcpModeChangeFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editAgentScope(Map<String, dynamic> record) async {
    final l10n = context.l10n;
    try {
      _checkClientsGuard();
    } catch (_) {
      setState(() {
        message = l10n.mcpCreateFailed;
        _clientsAuthorized = false;
        _clientsGuard = null;
      });
      return;
    }
    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => _AgentScopeDialog(
        initial: List<String>.from(record['hosts'] as List? ?? const []),
        hosts: widget.repository.hosts,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => busy = true);
    try {
      _checkClientsGuard();
      await widget.repository.update((draft) {
        final index = draft.mcpAgents.indexWhere(
          (agent) => agent['id'] == record['id'],
        );
        if (index < 0) {
          throw StateError(l10n.mcpScopeEditFailed);
        }
        final agent = draft.mcpAgents[index];
        draft.mcpAgents[index] = {
          'id': agent['id'],
          'name': agent['name'],
          'token': agent['token'],
          'hosts': [...result],
        };
      }, authority: authority);
      if (mounted) setState(() => message = l10n.mcpScopeUpdated);
    } catch (_) {
      if (mounted) {
        setState(() {
          message = l10n.mcpScopeEditFailed;
          _clientsAuthorized = false;
          _clientsGuard = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _scopeSummary(Map<String, dynamic> record) {
    final scope = List<String>.from(record['hosts'] as List? ?? const []);
    if (scope.contains(McpAgent.allHosts)) {
      return context.l10n.mcpAgentAllHosts;
    }
    final known = widget.repository.hosts.map((host) => host.id).toSet();
    final deleted = scope.where((id) => !known.contains(id)).length;
    final summary = context.l10n.mcpAgentHostCount(scope.length);
    return deleted == 0
        ? summary
        : '$summary · ${context.l10n.mcpDeletedHostCount(deleted)}';
  }

  List<Widget> _clientManagement() => [
    TextButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => LogsDialog(repository: widget.repository, audit: true),
      ),
      child: Text(context.l10n.mcpViewAudit),
    ),
    const Divider(),
    for (final record in widget.repository.mcpAgents)
      ListTile(
        title: Text(record['name'] as String),
        subtitle: Text(_scopeSummary(record)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: ValueKey('mcp-edit-${record['id']}'),
              tooltip: context.l10n.mcpEditScope,
              icon: const Icon(Icons.edit_outlined),
              onPressed: busy ? null : () => _editAgentScope(record),
            ),
            IconButton(
              tooltip: context.l10n.mcpRevokeAgent,
              icon: const Icon(Icons.delete_outline),
              onPressed: busy
                  ? null
                  : () async {
                      try {
                        widget.repository.checkAuthority(authority);
                        _checkClientsGuard();
                        await widget.server.revoke(record['id'] as String);
                        if (mounted) setState(() {});
                      } catch (_) {
                        if (mounted) {
                          setState(() {
                            message = context.l10n.mcpRevokeFailed;
                            _clientsAuthorized = false;
                            _clientsGuard = null;
                            createdToken = null;
                          });
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    TextField(
      controller: name,
      enabled: !busy,
      decoration: InputDecoration(labelText: context.l10n.mcpNewAgentLabel),
    ),
    const SizedBox(height: 12),
    CheckboxListTile(
      key: const Key('mcp-all-hosts'),
      title: Text(context.l10n.mcpAllHostsOption),
      subtitle: Text(context.l10n.mcpAllHostsWarning),
      value: allHosts,
      onChanged: busy
          ? null
          : (value) => setState(() => allHosts = value == true),
    ),
    if (allHosts)
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 16, bottom: 8),
        child: Text(
          context.l10n.mcpAllHostsWarning,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    Text(context.l10n.mcpHostScopeLabel),
    for (final host in widget.repository.hosts.where(
      (h) => h.protocol.name == 'ssh' || h.protocol.name == 'mosh',
    ))
      CheckboxListTile(
        title: Text(host.label),
        subtitle: Text('${host.username}@${host.endpoint}'),
        value: allHosts ? true : hosts.contains(host.id),
        onChanged: busy || allHosts
            ? null
            : (v) => setState(() {
                if (v == true) {
                  hosts.add(host.id);
                } else {
                  hosts.remove(host.id);
                }
              }),
      ),
    OutlinedButton(
      onPressed: busy ? null : create,
      child: Text(context.l10n.mcpCreateAgent),
    ),
    if (createdToken != null) ...[
      Text(context.l10n.mcpTokenWarning),
      SelectableText('Authorization: Bearer $createdToken'),
      TextButton(
        onPressed: () => Clipboard.setData(ClipboardData(text: createdToken!)),
        child: Text(context.l10n.mcpCopyKey),
      ),
    ],
  ];

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    final errorStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.error,
    );
    final running = widget.server.running;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          key: const Key('mcp-service-group'),
          title: 'MCP 服务',
          description: '开启后立即启动，并在以后打开 salp 时自动启动；启用启动验证时，将在解锁后启动。非回环监听仍需每次确认。',
          children: [
            SettingsRow(
              label: '启用 MCP 服务',
              description: widget.repository.mcpAutoStart
                  ? '启用意图已保存。'
                  : '默认关闭。',
              controlWidth: 64,
              control: Switch(
                key: const Key('mcp-service-switch'),
                value: widget.repository.mcpAutoStart,
                onChanged: busy ? null : _setEnabled,
              ),
            ),
            SettingsRow(
              label: '实际运行状态',
              control: Text(
                _runtimeText,
                key: const Key('mcp-service-runtime'),
                softWrap: true,
              ),
            ),
            SettingsRow(
              label: context.l10n.mcpGlobalModeLabel,
              description: context.l10n.mcpGlobalModeHelper,
              control: DropdownButton<McpMode>(
                key: const Key('mcp-global-mode'),
                value: widget.repository.mcpMode,
                onChanged: busy
                    ? null
                    : (value) {
                        if (value != null) _setMode(value);
                      },
                items: [
                  DropdownMenuItem(
                    value: McpMode.approve,
                    child: Text(context.l10n.mcpModeApprove),
                  ),
                  DropdownMenuItem(
                    value: McpMode.smart,
                    child: Text(context.l10n.mcpModeSmart),
                  ),
                  DropdownMenuItem(
                    value: McpMode.yolo,
                    child: Text(context.l10n.mcpModeYolo),
                  ),
                ],
              ),
            ),
            if (busy) const LinearProgressIndicator(),
            if (widget.startupMessage != null)
              Text(
                widget.startupMessage!,
                key: const Key('mcp-startup-notice'),
                style: errorStyle,
              ),
            if (message != null)
              Text(
                message!,
                key: const Key('mcp-service-message'),
                style: errorStyle,
              ),
            if (widget.repository.mcpAutoStart && !running)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('mcp-service-retry'),
                  onPressed: busy ? null : _retryStart,
                  child: const Text('重试启动'),
                ),
              ),
            TextField(
              controller: address,
              enabled: !busy && !running,
              decoration: const InputDecoration(labelText: '监听 IP'),
            ),
            TextField(
              controller: port,
              enabled: !busy && !running,
              decoration: const InputDecoration(
                labelText: '端口（0 表示系统分配）',
                helperText: '0 表示每次启动由系统自动分配，重启后端口可能变化；需要固定地址请填写具体端口。',
                helperMaxLines: 3,
              ),
            ),
            TextField(
              controller: allowedHosts,
              enabled: !busy && !running,
              decoration: InputDecoration(
                labelText: context.l10n.mcpAllowedHostsLabel,
                helperText: context.l10n.mcpAllowedHostsHelper,
                helperMaxLines: 4,
              ),
            ),
            SettingsRow(
              label: context.l10n.mcpKeepOnSystemLock,
              description: context.l10n.mcpKeepOnSystemLockHelper,
              controlWidth: 64,
              control: Switch(
                key: const Key('mcp-keep-on-system-lock'),
                value: widget.repository.mcpKeepOnSystemLock,
                onChanged: busy ? null : _setKeepOnSystemLock,
              ),
            ),
          ],
        ),
        SettingsGroup(
          key: const Key('mcp-clients-group'),
          title: 'MCP 客户端与密钥',
          description: _clientsAuthorized
              ? '新建密钥只显示一次；应用锁定或离开此页面后不再显示。'
              : 'agent 列表、创建与撤销属于敏感操作，需要解锁管理后显示。',
          children: [
            if (!_clientsAuthorized)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  key: const Key('mcp-unlock-clients'),
                  onPressed: busy ? null : _unlockClients,
                  child: const Text('解锁管理'),
                ),
              )
            else
              ..._clientManagement(),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return SingleChildScrollView(
        key: const Key('mcp-settings-content'),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 940),
            child: _content(context),
          ),
        ),
      );
    }
    return FormSurface(
      title: const Text('MCP 服务与客户端'),
      content: SizedBox(
        width: 700,
        height: MediaQuery.sizeOf(context).height * .7,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [_content(context)],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : widget.onClose ?? () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _AgentScopeDialog extends StatefulWidget {
  const _AgentScopeDialog({required this.initial, required this.hosts});

  final List<String> initial;
  final List<Host> hosts;

  @override
  State<_AgentScopeDialog> createState() => _AgentScopeDialogState();
}

class _AgentScopeDialogState extends State<_AgentScopeDialog> {
  late bool all;
  late final Set<String> selected;

  @override
  void initState() {
    super.initState();
    all = widget.initial.contains(McpAgent.allHosts);
    selected = {
      for (final id in widget.initial)
        if (id != McpAgent.allHosts) id,
    };
  }

  List<String> get _deleted {
    final known = widget.hosts.map((host) => host.id).toSet();
    return selected.where((id) => !known.contains(id)).toList()..sort();
  }

  void _save() {
    final scope = all ? [McpAgent.allHosts] : selected.toList();
    Navigator.pop(context, scope);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.mcpEditScope),
      content: SizedBox(
        width: 520,
        height: 420,
        child: ListView(
          children: [
            CheckboxListTile(
              key: const Key('mcp-edit-all-hosts'),
              title: Text(l10n.mcpAllHostsOption),
              subtitle: Text(
                l10n.mcpAllHostsWarning,
                style: TextStyle(color: theme.colorScheme.error),
              ),
              value: all,
              onChanged: (value) => setState(() => all = value == true),
            ),
            Text(l10n.mcpHostScopeLabel),
            for (final host in widget.hosts)
              CheckboxListTile(
                title: Text(host.label),
                subtitle: Text('${host.username}@${host.endpoint}'),
                value: all || selected.contains(host.id),
                onChanged: all
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          selected.add(host.id);
                        } else {
                          selected.remove(host.id);
                        }
                      }),
              ),
            for (final id in _deleted)
              CheckboxListTile(
                key: ValueKey('mcp-deleted-$id'),
                title: Text(l10n.mcpDeletedHost),
                subtitle: Text(id),
                value: all || selected.contains(id),
                onChanged: all
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          selected.add(id);
                        } else {
                          selected.remove(id);
                        }
                      }),
              ),
            if (_deleted.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('mcp-clean-deleted-hosts'),
                  onPressed: all
                      ? null
                      : () => setState(() {
                          for (final id in _deleted) {
                            selected.remove(id);
                          }
                        }),
                  child: Text(l10n.mcpCleanDeletedHosts),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(l10n.mcpSaveScope),
        ),
      ],
    );
  }
}
