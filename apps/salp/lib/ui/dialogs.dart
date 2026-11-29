import 'form_surface.dart';

import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../core/platform_files.dart';

import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/repository.dart';
import '../core/bounded_read.dart';
import 'app_theme.dart';

Future<bool> verifyHostDialog(
  BuildContext context,
  Host host,
  String algorithm,
  String fingerprint,
  String? previous,
) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(previous == null ? '确认首次连接的主机密钥' : '主机密钥已变更'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${host.label}\n${host.username}@${host.endpoint}'),
              const SizedBox(height: 16),
              Text(
                previous == null
                    ? '请通过可信渠道核对指纹。保存后需要再次点击连接。'
                    : '连接已阻断。请先核实变更原因；保存新密钥后需要重新连接。',
              ),
              const SizedBox(height: 16),
              SelectableText('$algorithm\n$fingerprint'),
              if (previous != null) ...[
                const SizedBox(height: 16),
                const Text('之前保存的密钥'),
                SelectableText(previous),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('信任并保存这把密钥'),
          ),
        ],
      ),
    ) ??
    false;

Future<List<String>?> authDialog(
  BuildContext context,
  SSHUserInfoRequest request,
) => showDialog<List<String>>(
  context: context,
  barrierDismissible: false,
  builder: (context) => _AuthDialogContent(request: request),
);

class _AuthDialogContent extends StatefulWidget {
  const _AuthDialogContent({required this.request});

  final SSHUserInfoRequest request;

  @override
  State<_AuthDialogContent> createState() => _AuthDialogContentState();
}

class _AuthDialogContentState extends State<_AuthDialogContent> {
  late final List<TextEditingController> controllers = widget.request.prompts
      .map((_) => TextEditingController())
      .toList();

  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return AlertDialog(
      title: Text(request.name.isEmpty ? '服务器认证' : request.name),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (request.instruction.isNotEmpty) Text(request.instruction),
            for (var i = 0; i < controllers.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  controller: controllers[i],
                  obscureText: !request.prompts[i].echo,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: request.prompts[i].promptText,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, controllers.map((c) => c.text).toList()),
          child: const Text('继续'),
        ),
      ],
    );
  }
}

Future<String?> textDialog(
  BuildContext context,
  String title, {
  String initial = '',
  bool secret = false,
}) => showDialog<String>(
  context: context,
  builder: (context) =>
      _TextDialogContent(title: title, initial: initial, secret: secret),
);

class _TextDialogContent extends StatefulWidget {
  const _TextDialogContent({
    required this.title,
    required this.initial,
    required this.secret,
  });

  final String title;
  final String initial;
  final bool secret;

  @override
  State<_TextDialogContent> createState() => _TextDialogContentState();
}

class _TextDialogContentState extends State<_TextDialogContent> {
  late final TextEditingController controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: controller,
      autofocus: true,
      obscureText: widget.secret,
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, controller.text),
        child: const Text('确定'),
      ),
    ],
  );
}

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String description,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认'),
          ),
        ],
      ),
    ) ??
    false;

class HostEditor extends StatefulWidget {
  const HostEditor({
    super.key,
    required this.repository,
    this.host,
    this.duplicate = false,
    this.embedded = false,
  }) : assert(!duplicate || host != null);
  final Repository repository;
  final Host? host;
  final bool duplicate;
  final bool embedded;
  @override
  State<HostEditor> createState() => _HostEditorState();
}

class _HostEditorState extends State<HostEditor> {
  final name = TextEditingController(),
      address = TextEditingController(),
      port = TextEditingController(text: '22'),
      username = TextEditingController(text: 'root'),
      group = TextEditingController(),
      password = TextEditingController(),
      privateKey = TextEditingController(),
      passphrase = TextEditingController();
  late final int authority;
  late final String hostId;
  late final List<String> initialValues;
  final fieldErrors = <TextEditingController, String>{};
  final fieldKeys = <TextEditingController, GlobalKey>{};
  Protocol protocol = Protocol.ssh;
  bool probeEnabled = false;
  int probeInterval = 300;
  List<String> jumps = [];
  bool saving = false, useAgent = false, closing = false;
  String? error;
  final errorKey = GlobalKey();
  Host? jumpHost(String id) =>
      widget.repository.hosts.where((host) => host.id == id).firstOrNull;
  bool canJump(Host? host) =>
      host != null &&
      (host.protocol == Protocol.ssh || host.protocol == Protocol.mosh);
  List<String> get values => [
    name.text,
    address.text,
    port.text,
    username.text,
    group.text,
    password.text,
    privateKey.text,
    passphrase.text,
    protocol.name,
    '$useAgent',
    '$probeEnabled:$probeInterval',
    ...jumps,
  ];
  int defaultPort(Protocol value) => switch (value) {
    Protocol.ssh || Protocol.mosh => 22,
    Protocol.telnet => 23,
    Protocol.vnc => 5900,
    Protocol.rdp => 3389,
  };

  @override
  void initState() {
    super.initState();
    authority = widget.repository.epoch;
    hostId = widget.host != null && !widget.duplicate
        ? widget.host!.id
        : Host.newId();
    final host = widget.host;
    if (host != null) {
      protocol = host.protocol;
      probeEnabled = host.probe.enabled;
      probeInterval = host.probe.intervalSeconds;
      name.text = host.name;
      if (widget.duplicate) {
        final existing = widget.repository.hosts.map((h) => h.label).toSet();
        var label = '${host.label} 副本';
        for (var suffix = 2; existing.contains(label); suffix++) {
          label = '${host.label} 副本 $suffix';
        }
        name.text = label;
      }
      address.text = host.address;
      port.text = '${host.port}';
      username.text = host.username;
      group.text = host.group;
      jumps = [...host.jumpIds];
      final c = widget.repository.credentials[host.id];
      useAgent = c?.useAgent ?? false;
      password.text = c?.password ?? '';
      privateKey.text = c?.privateKey ?? '';
      passphrase.text = c?.passphrase ?? '';
    }
    initialValues = values;
  }

  @override
  void dispose() {
    for (final c in [
      name,
      address,
      port,
      username,
      group,
      password,
      privateKey,
      passphrase,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    fieldErrors.clear();
    final hostAddress = address.text.trim();
    if (hostAddress.isEmpty) {
      fieldErrors[address] = '请输入主机名或 IP 地址';
    } else if (hostAddress.contains(RegExp(r'[\s\x00-\x1f/\\@]'))) {
      fieldErrors[address] = '地址不应包含协议、路径、用户名或空格';
    }
    final hostPort = int.tryParse(port.text.trim());
    if (hostPort == null || hostPort < 1 || hostPort > 65535) {
      fieldErrors[port] = '端口须为 1–65535 的整数';
    }
    if ((protocol == Protocol.ssh || protocol == Protocol.mosh) &&
        username.text.trim().isEmpty) {
      fieldErrors[username] = '请输入登录用户名';
    }
    if (fieldErrors.isNotEmpty) {
      setState(() => error = null);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || fieldErrors.isEmpty) return;
        final target = fieldKeys[fieldErrors.keys.first]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 150),
            alignment: 0.2,
          );
        }
      });
      return;
    }
    if (jumps.any((id) => !canJump(jumpHost(id)))) {
      setState(() => error = '存在不可用的跳板，请移除或重新选择后保存。');
      showSaveError();
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      widget.repository.checkAuthority(authority);
      final host = Host(
        id: hostId,
        name: name.text.trim(),
        address: address.text.trim(),
        port: hostPort!,
        username: username.text.trim(),
        group: group.text.trim(),
        jumpIds: List.of(jumps),
        protocol: protocol,
        probe: HostProbeSettings(
          enabled:
              probeEnabled &&
              (protocol == Protocol.ssh || protocol == Protocol.mosh),
          intervalSeconds: probeInterval,
        ),
      );
      await widget.repository.upsert(
        host,
        Credential(
          password: password.text,
          privateKey: privateKey.text,
          passphrase: passphrase.text,
          useAgent: useAgent,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error =
              widget.repository.locked || widget.repository.epoch != authority
              ? '编辑已失效，请关闭窗口后重新打开。'
              : e is FormatException
              ? e.message
              : '保存失败，请检查系统安全存储和磁盘空间';
        });
        showSaveError();
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void showSaveError() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final target = errorKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 150),
        alignment: 1,
      );
    }
  });

  Future<void> requestClose() async {
    if (saving || closing) return;
    closing = true;
    try {
      if (!listEquals(initialValues, values)) {
        final discard = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('放弃未保存的主机？'),
            content: const Text('关闭后将丢弃这次修改，已保存的主机不受影响。'),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.pop(context, false),
                child: const Text('继续编辑'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('放弃修改'),
              ),
            ],
          ),
        );
        if (!mounted || discard != true) return;
      }
      if (mounted) Navigator.pop(context);
    } finally {
      closing = false;
    }
  }

  double get controlHeight => MediaQuery.sizeOf(context).width < 600
      ? SalpTokens.controlTouch
      : SalpTokens.controlDesktop;

  Widget field(TextEditingController c, String label, {bool secret = false}) =>
      Padding(
        key: fieldKeys.putIfAbsent(c, GlobalKey.new),
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: secret,
          enabled: !saving,
          autocorrect: false,
          keyboardType: c == port ? TextInputType.number : null,
          onChanged: (_) {
            if (fieldErrors.containsKey(c)) {
              setState(() => fieldErrors.remove(c));
            }
          },
          decoration: InputDecoration(
            labelText: label,
            errorText: fieldErrors[c],
            errorMaxLines: 3,
            visualDensity: VisualDensity.standard,
            contentPadding: EdgeInsets.symmetric(
              horizontal: SalpTokens.space3,
              vertical: MediaQuery.sizeOf(context).width < 600
                  ? SalpTokens.space4
                  : SalpTokens.space3,
            ),
            constraints: BoxConstraints(minHeight: controlHeight),
            suffixIconConstraints: BoxConstraints.tightFor(
              width: controlHeight,
              height: controlHeight,
            ),
            suffixIcon: c == group
                ? PopupMenuButton<String>(
                    tooltip: '选择已有分组',
                    enabled: !saving,
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.expand_more),
                    onSelected: (value) => setState(() => group.text = value),
                    itemBuilder: (_) {
                      final groups =
                          widget.repository.hosts
                              .map((host) => host.group)
                              .where((value) => value.isNotEmpty)
                              .toSet()
                              .toList()
                            ..sort();
                      return [
                        const PopupMenuItem(value: '', child: Text('未分组')),
                        for (final value in groups)
                          PopupMenuItem(value: value, child: Text(value)),
                      ];
                    },
                  )
                : null,
          ),
        ),
      );

  Widget pair(Widget first, Widget second, {int firstFlex = 1}) {
    final compact =
        MediaQuery.sizeOf(context).width < 600 ||
        MediaQuery.textScalerOf(context).scale(14) > 19;
    return compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, second],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: firstFlex, child: first),
              const SizedBox(width: SalpTokens.space3),
              Expanded(child: second),
            ],
          );
  }

  Widget section(String title) => Padding(
    padding: const EdgeInsets.only(
      top: SalpTokens.space3,
      bottom: SalpTokens.space3,
    ),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(title, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) requestClose();
    },
    child: FormSurface(
      embedded: widget.embedded,
      backLabel: '返回主机',
      onBack: requestClose,
      insetPadding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 600
            ? SalpTokens.space4
            : SalpTokens.space10,
        vertical: SalpTokens.space6,
      ),
      title: Text(
        widget.duplicate
            ? '复制主机'
            : widget.host == null
            ? '新建主机'
            : '编辑主机',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.duplicate)
                Text(
                  '复用“${widget.host!.label}”的连接与认证信息，保存为可单独修改的副本。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              section('连接'),
              field(name, '名称'),
              DropdownButtonFormField<Protocol>(
                initialValue: protocol,
                decoration: const InputDecoration(labelText: '协议'),
                items: Protocol.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.name.toUpperCase()),
                      ),
                    )
                    .toList(),
                onChanged: saving
                    ? null
                    : (p) {
                        if (p != null) {
                          setState(() {
                            if (int.tryParse(port.text.trim()) ==
                                defaultPort(protocol)) {
                              port.text = '${defaultPort(p)}';
                              fieldErrors.remove(port);
                            }
                            protocol = p;
                            fieldErrors.remove(username);
                          });
                        }
                      },
              ),
              const SizedBox(height: 12),
              pair(field(address, '地址'), field(port, '端口'), firstFlex: 3),
              pair(field(username, '用户名'), field(group, '分组')),
              if (protocol == Protocol.ssh || protocol == Protocol.mosh) ...[
                SwitchListTile(
                  key: const Key('host-probe-enabled'),
                  title: const Text('定时探测服务器状态'),
                  subtitle: const Text('默认关闭；采集失败后暂停，等待手动重试'),
                  value: probeEnabled,
                  onChanged: saving
                      ? null
                      : (v) => setState(() => probeEnabled = v),
                ),
                if (probeEnabled) ...[
                  DropdownButtonFormField<int>(
                    initialValue: probeInterval,
                    decoration: const InputDecoration(labelText: '探测间隔'),
                    items: HostProbeSettings.intervals
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(v < 60 ? '$v 秒' : '${v ~/ 60} 分钟'),
                          ),
                        )
                        .toList(),
                    onChanged: saving
                        ? null
                        : (v) => setState(() => probeInterval = v!),
                  ),
                  Text(
                    probeInterval < 60
                        ? '保持独立 SSH 连接；意外断开后需手动重试。'
                        : '每次采集后释放临时 SSH 连接，下个周期重新连接。',
                  ),
                ],
              ],
              section('认证'),
              if (protocol == Protocol.ssh || protocol == Protocol.mosh) ...[
                if (!Platform.isAndroid)
                  SwitchListTile(
                    title: const Text('使用本机 ssh-agent'),
                    subtitle: const Text('使用已加载密钥进行本机签名'),
                    value: useAgent,
                    onChanged: saving
                        ? null
                        : (value) => setState(() => useAgent = value),
                  ),
                field(password, '密码', secret: true),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        privateKey.text.isEmpty ? '未选择私钥' : '已加载私钥（加密保存）',
                      ),
                    ),
                    TextButton(
                      onPressed: saving
                          ? null
                          : () async {
                              void check() {
                                if (!mounted) throw StateError('窗口已关闭');
                                if (saving) throw StateError('正在保存');
                                widget.repository.checkAuthority(authority);
                              }

                              try {
                                check();
                                final files = await PlatformFiles.pickFiles();
                                check();
                                if (files.isEmpty) return;
                                final bytes = await readBounded(
                                  files.first.readAsByteStream(),
                                  maxBytes: 1024 * 1024,
                                  authorize: check,
                                );
                                setState(
                                  () => privateKey.text = utf8.decode(bytes),
                                );
                              } catch (_) {
                                if (mounted) {
                                  setState(
                                    () => error = '私钥读取失败、超过 1 MiB 或授权已失效',
                                  );
                                }
                              }
                            },
                      child: const Text('选择私钥'),
                    ),
                    if (privateKey.text.isNotEmpty)
                      IconButton(
                        tooltip: '移除私钥',
                        onPressed: saving
                            ? null
                            : () => setState(() => privateKey.clear()),
                        icon: const Icon(Icons.clear),
                      ),
                  ],
                ),
                field(passphrase, '私钥口令', secret: true),
              ] else if (protocol == Protocol.vnc ||
                  protocol == Protocol.rdp) ...[
                field(password, '密码', secret: true),
                Text(
                  '${protocol.name.toUpperCase()} 仅使用密码认证；不会使用 SSH 私钥或本机 ssh-agent。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else ...[
                Text(
                  'Telnet 不内置认证；连接后在终端输入登录凭据。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (jumps.isNotEmpty ||
                  widget.repository.hosts.any(
                    (h) => h.id != hostId && canJump(h),
                  )) ...[
                section('跳板'),
                Text(
                  '按添加顺序建立 SSH 路径，最多 8 台。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                for (var i = 0; i < jumps.length; i++)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Text('${i + 1}'),
                    title: Text(
                      jumpHost(jumps[i])?.label ?? '跳板主机已不存在',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle:
                        jumpHost(jumps[i]) != null &&
                            !canJump(jumpHost(jumps[i]))
                        ? const Text('请选择 SSH 或 Mosh 主机')
                        : null,
                    trailing: IconButton(
                      tooltip: '移除跳板 ${i + 1}',
                      onPressed: saving
                          ? null
                          : () => setState(() => jumps.removeAt(i)),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                DropdownButton<String>(
                  isExpanded: true,
                  hint: const Text('添加跳板主机'),
                  value: null,
                  items: widget.repository.hosts
                      .where(
                        (h) =>
                            h.id != hostId &&
                            canJump(h) &&
                            !jumps.contains(h.id),
                      )
                      .map(
                        (h) =>
                            DropdownMenuItem(value: h.id, child: Text(h.label)),
                      )
                      .toList(),
                  onChanged: saving || jumps.length >= 8
                      ? null
                      : (id) {
                          if (id != null && jumps.length < 8) {
                            setState(() => jumps.add(id));
                          }
                        },
                ),
              ],
              if (error != null)
                Text(
                  error!,
                  key: errorKey,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : requestClose,
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? '正在保存…' : '保存主机'),
        ),
      ],
    ),
  );
}
