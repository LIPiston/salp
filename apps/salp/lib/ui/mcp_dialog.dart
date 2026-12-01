import 'form_surface.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mcp.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'dialogs.dart';
import 'logs_dialog.dart';

String _modeLabel(AppLocalizations l10n, Object? mode) => switch (mode) {
  McpMode.approve || 'approve' => l10n.mcpModeApprove,
  McpMode.smart || 'smart' => l10n.mcpModeSmart,
  McpMode.yolo || 'yolo' => l10n.mcpModeYolo,
  _ => '$mode',
};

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
    this.onClose,
  });
  final Repository repository;
  final McpServer server;
  final bool embedded;
  final VoidCallback? onClose;
  @override
  State<McpDialog> createState() => _McpDialogState();
}

class _McpDialogState extends State<McpDialog> {
  final name = TextEditingController(), port = TextEditingController(text: '0');
  final address = TextEditingController(text: '127.0.0.1');
  final allowedHosts = TextEditingController();
  final allowedOrigins = TextEditingController();
  final hosts = <String>{};
  McpMode mode = McpMode.approve;
  late final authority = widget.repository.epoch;
  bool busy = false;
  String? createdToken;
  String Function(AppLocalizations)? message;
  @override
  void dispose() {
    name.dispose();
    port.dispose();
    address.dispose();
    allowedHosts.dispose();
    allowedOrigins.dispose();
    super.dispose();
  }

  Future<void> create() async {
    final repo = widget.repository;
    if (hosts.isEmpty || name.text.trim().isEmpty) {
      setState(
        () => message = (AppLocalizations l10n) => l10n.mcpNameRequired,
      );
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
          message = (AppLocalizations l10n) => l10n.mcpCreated;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => message = (AppLocalizations l10n) => l10n.mcpCreateFailed,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggle() async {
    setState(() => busy = true);
    try {
      widget.repository.checkAuthority(authority);
      if (widget.server.running) {
        await widget.server.close();
      } else {
        final value = int.tryParse(port.text);
        if (value == null || value < 0 || value > 65535) {
          throw LocalizedFormatException((l10n) => l10n.mcpInvalidPort);
        }
        final ip = InternetAddress.tryParse(address.text.trim());
        if (ip == null) {
          throw LocalizedFormatException((l10n) => l10n.mcpInvalidListenIp);
        }
        final hostList = _entries(allowedHosts.text);
        final originList = _entries(allowedOrigins.text);
        var confirmed = false;
        if (!ip.isLoopback) {
          confirmed = await confirmDialog(
            context,
            context.l10n.mcpNonLoopbackTitle,
            context.l10n.mcpNonLoopbackBody(
              ip.address,
              value,
              hostList.isEmpty ? ip.address : hostList.join(', '),
            ),
          );
          if (!confirmed || !mounted) return;
        }
        widget.repository.checkAuthority(authority);
        await widget.server.start(
          port: value,
          address: ip.address,
          allowedHosts: hostList,
          allowedOrigins: originList,
          confirmedNonLoopback: confirmed,
        );
        try {
          widget.repository.checkAuthority(authority);
        } catch (_) {
          await widget.server.close();
          rethrow;
        }
      }
      if (mounted) setState(() => message = null);
    } catch (e) {
      if (mounted) {
        setState(
          () => message = e is FormatException
              ? (AppLocalizations _) => e.message
              : (AppLocalizations l10n) => l10n.mcpServiceOpFailed,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static List<String> _entries(String text) =>
      text.split(RegExp(r'[,\s]+')).where((s) => s.isNotEmpty).toList();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormSurface(
      embedded: widget.embedded,
      onBack: widget.onClose,
      title: Text(l10n.mcpTitle),
      content: SizedBox(
        width: 700,
        height: widget.embedded ? null : MediaQuery.sizeOf(context).height * .7,
        child: ListView(
          children: [
            Text(l10n.mcpIntro),
            const SizedBox(height: 12),
            TextField(
              controller: address,
              enabled: !busy && !widget.server.running,
              decoration: InputDecoration(labelText: l10n.mcpListenIpLabel),
            ),
            TextField(
              controller: port,
              enabled: !busy && !widget.server.running,
              decoration: InputDecoration(labelText: l10n.mcpPortLabel),
            ),
            TextField(
              controller: allowedHosts,
              enabled: !busy && !widget.server.running,
              decoration: InputDecoration(
                labelText: l10n.mcpAllowedHostsLabel,
                helperText: l10n.mcpAllowedHostsHelper,
                helperMaxLines: 3,
              ),
            ),
            TextField(
              controller: allowedOrigins,
              enabled: !busy && !widget.server.running,
              decoration: InputDecoration(
                labelText: l10n.mcpAllowedOriginsLabel,
                helperText: l10n.mcpAllowedOriginsHelper,
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: busy ? null : toggle,
              child: Text(widget.server.running ? l10n.mcpStop : l10n.mcpStart),
            ),
            if (widget.server.running) SelectableText(widget.server.url),
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) =>
                    LogsDialog(repository: widget.repository, audit: true),
              ),
              child: Text(l10n.mcpViewAudit),
            ),
            const Divider(),
            for (final record in widget.repository.mcpAgents)
              ListTile(
                title: Text(record['name'] as String),
                subtitle: Text(
                  l10n.mcpAgentSummary(
                    _modeLabel(l10n, record['mode']),
                    (record['hosts'] as List).length,
                  ),
                ),
                trailing: IconButton(
                  tooltip: l10n.mcpRevokeAgent,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: busy
                      ? null
                      : () async {
                          try {
                            widget.repository.checkAuthority(authority);
                            await widget.server.revoke(record['id'] as String);
                            if (mounted) setState(() {});
                          } catch (_) {
                            if (mounted) {
                              setState(
                                () => message =
                                    (AppLocalizations l10n) =>
                                        l10n.mcpRevokeFailed,
                              );
                            }
                          }
                        },
                ),
              ),
            TextField(
              controller: name,
              enabled: !busy,
              decoration: InputDecoration(labelText: l10n.mcpNewAgentLabel),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<McpMode>(
              initialValue: mode,
              decoration: InputDecoration(
                labelText: l10n.mcpApprovalModeLabel,
              ),
              items: [
                DropdownMenuItem(
                  value: McpMode.approve,
                  child: Text(l10n.mcpModeApprove),
                ),
                DropdownMenuItem(
                  value: McpMode.smart,
                  child: Text(l10n.mcpModeSmart),
                ),
                DropdownMenuItem(
                  value: McpMode.yolo,
                  child: Text(l10n.mcpModeYolo),
                ),
              ],
              onChanged: busy ? null : (v) => setState(() => mode = v!),
            ),
            Text(l10n.mcpHostScopeLabel),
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
              child: Text(l10n.mcpCreateAgent),
            ),
            if (createdToken != null) ...[
              Text(l10n.mcpTokenWarning),
              SelectableText('Authorization: Bearer $createdToken'),
              TextButton(
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: createdToken!)),
                child: Text(l10n.mcpCopyKey),
              ),
            ],
            if (message != null) Text(message!(l10n)),
          ],
        ),
      ),
      actions: widget.embedded
          ? const []
          : [
              TextButton(
                onPressed: busy
                    ? null
                    : widget.onClose ?? () => Navigator.pop(context),
                child: Text(l10n.mcpClose),
              ),
            ],
    );
  }
}
