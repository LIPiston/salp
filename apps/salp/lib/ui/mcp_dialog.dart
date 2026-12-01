import 'form_surface.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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
  late final TextEditingController allowedOrigins;
  final hosts = <String>{};
  McpMode mode = McpMode.approve;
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
      text: '${listen['port'] is int ? listen['port'] : 0}',
    );
    allowedHosts = TextEditingController(
      text: _listText(listen['allowedHosts']),
    );
    allowedOrigins = TextEditingController(
      text: _listText(listen['allowedOrigins']),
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
    allowedOrigins.dispose();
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
      allowedOrigins: _entries(allowedOrigins.text),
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
        allowedOrigins: (listen['allowedOrigins'] as List? ?? const [])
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
            allowedOrigins: config.allowedOrigins,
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
        if (widget.server.running) {
          try {
            await widget.server.close();
          } catch (error) {
            if (mounted) {
              setState(() => message = '自启已关闭，但停止 MCP 失败：${_describe(error)}');
            }
            return;
          }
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
        allowedOrigins: config.allowedOrigins,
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
    if (hosts.isEmpty || name.text.trim().isEmpty) {
      setState(() => message = '请填写 agent 名称并选择主机范围');
      return;
    }
    if (mode == McpMode.yolo &&
        !await confirmDialog(
          context,
          context.l10n.mcpYoloTitle,
          context.l10n.mcpYoloBody,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      repo.checkAuthority(authority);
      _checkClientsGuard();
      final agent = McpAgent.create(
        name.text.trim(),
        hosts.toList(),
        mode: mode,
      );
      await repo.update(
        (draft) => draft.mcpAgents.add(agent.toJson()),
        authority: authority,
      );
      repo.checkAuthority(authority);
      if (mounted) {
        setState(() {
          createdToken = agent.token;
          message = '已创建，只能访问勾选的主机';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          message = '创建失败或授权已失效';
          _clientsAuthorized = false;
          _clientsGuard = null;
          createdToken = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Widget> _clientManagement() => [
    TextButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => LogsDialog(repository: widget.repository, audit: true),
      ),
      child: const Text('查看本地审计'),
    ),
    const Divider(),
    for (final record in widget.repository.mcpAgents)
      ListTile(
        title: Text(record['name'] as String),
        subtitle: Text(
          '${record['mode']} · ${(record['hosts'] as List).length} 台主机',
        ),
        trailing: IconButton(
          tooltip: '撤销 agent',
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
                        message = '撤销未完成或授权已失效';
                        _clientsAuthorized = false;
                        _clientsGuard = null;
                        createdToken = null;
                      });
                    }
                  }
                },
        ),
      ),
    TextField(
      controller: name,
      enabled: !busy,
      decoration: const InputDecoration(labelText: '新 agent 名称'),
    ),
    const SizedBox(height: 12),
    DropdownButtonFormField<McpMode>(
      initialValue: mode,
      decoration: const InputDecoration(labelText: '审批模式'),
      items: const [
        DropdownMenuItem(value: McpMode.approve, child: Text('每次操作审批')),
        DropdownMenuItem(value: McpMode.smart, child: Text('智能：读取免审批，输入仍审批')),
        DropdownMenuItem(value: McpMode.yolo, child: Text('YOLO：所选主机免逐次审批')),
      ],
      onChanged: busy ? null : (v) => setState(() => mode = v!),
    ),
    const Text('允许访问的主机（创建后扩大范围需要新建授权）'),
    for (final host in widget.repository.hosts.where(
      (h) => h.protocol.name == 'ssh' || h.protocol.name == 'mosh',
    ))
      CheckboxListTile(
        title: Text(host.label),
        subtitle: Text('${host.username}@${host.endpoint}'),
        value: hosts.contains(host.id),
        onChanged: busy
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
      child: const Text('创建 agent 与随机密钥'),
    ),
    if (createdToken != null) ...[
      const Text('请保存此密钥，以 Authorization 请求头使用。此处只显示本次创建的密钥。'),
      SelectableText('Authorization: Bearer $createdToken'),
      TextButton(
        onPressed: () => Clipboard.setData(ClipboardData(text: createdToken!)),
        child: const Text('复制密钥'),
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
              decoration: const InputDecoration(
                labelText: '允许访问的主机名或 IP',
                helperText: '逗号分隔，不含端口。通常留空；监听0.0.0.0或::时必须填写实际访问地址。',
                helperMaxLines: 3,
              ),
            ),
            TextField(
              controller: allowedOrigins,
              enabled: !busy && !running,
              decoration: const InputDecoration(
                labelText: '额外允许的浏览器 Origin',
                helperText: '通常留空；填写完整http(s)来源，逗号分隔，不含路径。',
                helperMaxLines: 2,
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
