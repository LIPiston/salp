import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../core/bounded_read.dart';
import '../core/host.dart';
import '../core/host_groups.dart';
import '../core/platform_files.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'form_surface.dart';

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
        title: Text(
          previous == null
              ? context.l10n.hostEditorHostKeyFirstTitle
              : context.l10n.hostEditorHostKeyChangedTitle,
        ),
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
                    ? context.l10n.hostEditorHostKeyFirstBody
                    : context.l10n.hostEditorHostKeyChangedBody,
              ),
              const SizedBox(height: 16),
              SelectableText('$algorithm\n$fingerprint'),
              if (previous != null) ...[
                const SizedBox(height: 16),
                Text(context.l10n.hostEditorHostKeyPrevious),
                SelectableText(previous),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.hostEditorCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.hostEditorTrustAndSaveKey),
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
      title: Text(
        request.name.isEmpty ? context.l10n.hostEditorServerAuth : request.name,
      ),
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
          child: Text(context.l10n.hostEditorCancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, controllers.map((c) => c.text).toList()),
          child: Text(context.l10n.hostEditorContinue),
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
        child: Text(context.l10n.hostEditorCancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, controller.text),
        child: Text(context.l10n.hostEditorOk),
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
            child: Text(context.l10n.hostEditorCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.hostEditorConfirm),
          ),
        ],
      ),
    ) ??
    false;

/// Values prefilled into a new, still unsaved host draft. The user must save
/// before any connection is opened; no credential is inferred from the text.
class HostDraft {
  const HostDraft({
    this.name = '',
    this.address = '',
    this.username = '',
    this.port,
    this.protocol = Protocol.ssh,
  });

  final String name;
  final String address;
  final String username;
  final int? port;
  final Protocol protocol;
}

/// Result of leaving an embedded editor. [saved] means the repository write
/// completed; [cancelled] means the draft is still open and unmodified on disk.
enum HostEditorOutcome { saved, discarded, cancelled }

enum _DirtyChoice { save, discard, continueEditing }

class HostEditor extends StatefulWidget {
  const HostEditor({
    super.key,
    required this.repository,
    this.host,
    this.duplicate = false,
    this.embedded = false,
    this.draft,
    this.onSaved,
    this.onBack,
  }) : assert(!duplicate || host != null),
       assert(draft == null || (host == null && !duplicate));
  final Repository repository;
  final Host? host;
  final bool duplicate;

  /// Embedded editors fill their host surface; the legacy dialog form stays
  /// available for direct callers and tests.
  final bool embedded;
  final HostDraft? draft;

  /// Reports a completed repository save. [connect] is true only when the user
  /// chose save-and-connect, so the caller can reuse the normal connect path
  /// after persistence succeeded.
  final void Function(Host host, bool connect)? onSaved;

  /// Embedded back/cancel. The host shell owns the dirty save/discard/continue
  /// decision and removes the draft when it resolves.
  final VoidCallback? onBack;

  @override
  State<HostEditor> createState() => HostEditorState();
}

class HostEditorState extends State<HostEditor> {
  final name = TextEditingController(),
      address = TextEditingController(),
      port = TextEditingController(text: '22'),
      username = TextEditingController(text: 'root'),
      group = TextEditingController(),
      tags = TextEditingController(),
      password = TextEditingController(),
      privateKey = TextEditingController(),
      passphrase = TextEditingController();
  late final int authority;
  late final String hostId;
  late final List<String> initialValues;
  late final List<TextEditingController> _fields;
  final fieldErrors = <TextEditingController, String>{};
  final fieldKeys = <TextEditingController, GlobalKey>{};
  final inheritedFields = <String>{};
  Protocol protocol = Protocol.ssh;
  bool probeEnabled = false;
  int probeInterval = 300;
  List<String> jumps = [];
  bool saving = false, useAgent = false, closing = false;
  String keyId = '';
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
    tags.text,
    password.text,
    privateKey.text,
    passphrase.text,
    protocol.name,
    (inheritedFields.toList()..sort()).join(','),
    '$useAgent',
    keyId,
    '$probeEnabled:$probeInterval',
    ...jumps,
  ];
  bool get dirty => !listEquals(initialValues, values);

  AppLocalizations get l10n => context.l10n;

  bool get _canSaveAndConnect =>
      widget.embedded &&
      widget.onSaved != null &&
      widget.host == null &&
      !widget.duplicate;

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
      inheritedFields.addAll(host.inheritedFields);
      protocol = host.protocol;
      probeEnabled = host.probe.enabled;
      probeInterval = host.probe.intervalSeconds;
      name.text = host.name;
      if (widget.duplicate) {
        final existing = widget.repository.hosts.map((h) => h.label).toSet();
        var label = appStrings.hostEditorCopyName(host.label);
        for (var suffix = 2; existing.contains(label); suffix++) {
          label = appStrings.hostEditorCopyNameIndex(host.label, suffix);
        }
        name.text = label;
      }
      address.text = host.address;
      port.text = '${host.port}';
      username.text = host.username;
      group.text = host.group;
      tags.text = host.tags.join(', ');
      jumps = [...host.jumpIds];
      final c = widget.repository.credentials[host.id];
      useAgent = c?.useAgent ?? false;
      keyId = c?.keyId ?? '';
      password.text = c?.password ?? '';
      privateKey.text = c?.privateKey ?? '';
      passphrase.text = c?.passphrase ?? '';
    } else if (widget.draft != null) {
      final draft = widget.draft!;
      protocol = draft.protocol;
      name.text = draft.name;
      address.text = draft.address;
      port.text = draft.port?.toString() ?? '${defaultPort(draft.protocol)}';
      // An omitted user from explicit input must stay empty so the form can
      // require it instead of silently connecting as the local default.
      username.text = draft.username;
    }
    if (host == null && widget.draft == null) {
      inheritedFields.addAll(['username', 'port', 'protocol']);
      _applyDefaults();
    }
    group.addListener(_applyDefaults);
    _fields = [
      name,
      address,
      port,
      username,
      group,
      tags,
      password,
      privateKey,
      passphrase,
    ];
    for (final field in _fields) {
      field.addListener(_fieldChanged);
    }
    initialValues = values;
  }

  void _applyDefaults() {
    final defaults = widget.repository.inheritedHostDefaults(group.text.trim());
    if (inheritedFields.contains('username')) {
      username.text = defaults['username'] as String;
    }
    if (inheritedFields.contains('port')) port.text = '${defaults['port']}';
    if (inheritedFields.contains('protocol')) {
      protocol = Protocol.values.byName(defaults['protocol'] as String);
    }
  }

  Widget inheritance(String key) => CheckboxListTile(
    key: Key('host-inherit-$key'),
    contentPadding: EdgeInsets.zero,
    dense: true,
    value: inheritedFields.contains(key),
    title: Text(l10n.hostDefaultsUseInherited),
    onChanged: saving
        ? null
        : (value) => setState(() {
            if (value == true) {
              inheritedFields.add(key);
            } else {
              inheritedFields.remove(key);
            }
            _applyDefaults();
          }),
  );

  void _fieldChanged() {
    if (mounted && !saving) setState(() {});
  }

  @override
  void dispose() {
    group.removeListener(_applyDefaults);
    for (final c in _fields) {
      c.removeListener(_fieldChanged);
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save({bool connect = false}) =>
      _save(connect: connect, close: !widget.embedded);

  Future<void> _save({required bool connect, required bool close}) async {
    final host = await _persist(connect: connect);
    if (host == null) return;
    if (widget.embedded) {
      widget.onSaved?.call(host, connect);
    } else if (close && mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<Host?> _persist({required bool connect}) async {
    if (saving) return null;
    fieldErrors.clear();
    final hostAddress = address.text.trim();
    if (hostAddress.isEmpty) {
      fieldErrors[address] = l10n.hostEditorAddressRequired;
    } else if (hostAddress.contains(RegExp(r'[\s\x00-\x1f/\\@]'))) {
      fieldErrors[address] = l10n.hostEditorAddressInvalid;
    }
    final hostPort = int.tryParse(port.text.trim());
    if (hostPort == null || hostPort < 1 || hostPort > 65535) {
      fieldErrors[port] = l10n.hostEditorPortInvalid;
    }
    if ((protocol == Protocol.ssh || protocol == Protocol.mosh) &&
        username.text.trim().isEmpty) {
      fieldErrors[username] = l10n.hostEditorUsernameRequired;
    }
    List<String> hostTags = const [];
    try {
      hostTags = Host.parseTags(tags.text);
    } on FormatException {
      fieldErrors[tags] = l10n.hostTagsInvalid;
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
      return null;
    }
    if (jumps.any((id) => !canJump(jumpHost(id)))) {
      setState(() => error = l10n.hostEditorJumpUnavailable);
      showSaveError();
      return null;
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
        address: hostAddress,
        port: hostPort!,
        username: username.text.trim(),
        group: group.text.trim(),
        tags: hostTags,
        jumpIds: List.of(jumps),
        protocol: protocol,
        inheritedFields: List.unmodifiable(inheritedFields),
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
          privateKey: keyId.isEmpty ? privateKey.text : '',
          passphrase: keyId.isEmpty ? passphrase.text : '',
          useAgent: useAgent,
          keyId: protocol == Protocol.ssh || protocol == Protocol.mosh
              ? keyId
              : '',
        ),
      );
      return widget.repository.host(hostId);
    } catch (e) {
      if (mounted) {
        setState(() {
          error =
              widget.repository.locked || widget.repository.epoch != authority
              ? l10n.hostEditorEditExpired
              : e is FormatException
              ? e.message
              : l10n.hostEditorSaveFailed;
        });
        showSaveError();
      }
      return null;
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
            title: Text(context.l10n.hostEditorDiscardNewTitle),
            content: Text(context.l10n.hostEditorDiscardBody),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.l10n.hostEditorContinueEditing),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(context.l10n.hostEditorDiscardChanges),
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

  /// Embedded close path used when switching edit targets, opening another
  /// resource or leaving the host library. Never pops a route.
  Future<HostEditorOutcome> closeEmbedded() async {
    if (saving || closing) return HostEditorOutcome.cancelled;
    if (!dirty) return HostEditorOutcome.discarded;
    closing = true;
    try {
      final choice = await showDialog<_DirtyChoice>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            widget.host == null && !widget.duplicate
                ? context.l10n.hostEditorSaveNewTitle
                : context.l10n.hostEditorSaveChangesTitle,
          ),
          content: Text(context.l10n.hostEditorSaveChoiceBody),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () =>
                  Navigator.pop(context, _DirtyChoice.continueEditing),
              child: Text(context.l10n.hostEditorContinueEditing),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, _DirtyChoice.discard),
              child: Text(context.l10n.hostEditorDiscardChanges),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, _DirtyChoice.save),
              child: Text(context.l10n.hostEditorSave),
            ),
          ],
        ),
      );
      if (!mounted ||
          choice == null ||
          choice == _DirtyChoice.continueEditing) {
        return HostEditorOutcome.cancelled;
      }
      if (choice == _DirtyChoice.discard) return HostEditorOutcome.discarded;
      final host = await _persist(connect: false);
      if (host == null) return HostEditorOutcome.cancelled;
      widget.onSaved?.call(host, false);
      return HostEditorOutcome.saved;
    } finally {
      closing = false;
    }
  }

  void _cancel() {
    final back = widget.onBack;
    if (back != null) {
      back();
    } else if (widget.embedded) {
      unawaited(closeEmbedded());
    } else {
      unawaited(requestClose());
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
          key: c == name
              ? const Key('host-editor-name')
              : c == tags
              ? const Key('host-editor-tags')
              : null,
          controller: c,
          obscureText: secret,
          enabled: !saving,
          autocorrect: false,
          keyboardType: c == port ? TextInputType.number : null,
          onChanged: (_) {
            if (c == port) inheritedFields.remove('port');
            if (c == username) inheritedFields.remove('username');
            if (fieldErrors.containsKey(c)) {
              setState(() => fieldErrors.remove(c));
            }
          },
          decoration: InputDecoration(
            labelText: label,
            helperText: c == tags
                ? l10n.hostTagsHelper
                : c == group
                ? l10n.hostGroupsHelper
                : null,
            helperMaxLines: 3,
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
                    tooltip: l10n.hostEditorChooseGroup,
                    enabled: !saving,
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.expand_more),
                    onSelected: (value) => setState(() => group.text = value),
                    itemBuilder: (_) {
                      final groups = HostGroups(
                        widget.repository.hosts,
                        paths: widget.repository.hostGroups,
                      ).paths.where((value) => value.isNotEmpty);
                      return [
                        PopupMenuItem(
                          value: '',
                          child: Text(l10n.workspaceUngrouped),
                        ),
                        for (final value in groups)
                          PopupMenuItem(value: value, child: Text(value)),
                      ];
                    },
                  )
                : c == tags
                ? PopupMenuButton<String>(
                    tooltip: l10n.hostTagsChoose,
                    enabled: !saving,
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.expand_more),
                    onSelected: (value) {
                      try {
                        tags.text = Host.normalizeTags([
                          ...Host.parseTags(tags.text),
                          value,
                        ]).join(', ');
                        setState(() => fieldErrors.remove(tags));
                      } on FormatException {
                        setState(
                          () => fieldErrors[tags] = l10n.hostTagsInvalid,
                        );
                      }
                    },
                    itemBuilder: (_) {
                      final labels = <String, String>{};
                      for (final host in widget.repository.hosts) {
                        for (final tag in host.tags) {
                          labels.putIfAbsent(tag.toLowerCase(), () => tag);
                        }
                      }
                      final keys = labels.keys.toList()..sort();
                      return [
                        for (final key in keys)
                          PopupMenuItem(
                            value: labels[key],
                            child: Text(labels[key]!),
                          ),
                        if (keys.isEmpty)
                          PopupMenuItem(
                            enabled: false,
                            child: Text(l10n.hostTagsNoExisting),
                          ),
                      ];
                    },
                  )
                : null,
          ),
        ),
      );

  Widget pair(
    Widget first,
    Widget second, {
    required double width,
    int firstFlex = 1,
  }) {
    final compact =
        width < 240 || MediaQuery.textScalerOf(context).scale(14) > 19;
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

  String get _title => widget.duplicate
      ? l10n.hostEditorCopyTitle
      : widget.host == null
      ? l10n.hostEditorCreateTitle
      : l10n.hostEditorEditTitle;

  Widget _formContent(BuildContext context, double width) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.duplicate)
          Text(
            l10n.hostEditorCopyNote(widget.host!.label),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        section(l10n.workspaceSectionConnection),
        field(name, l10n.workspaceFieldName),
        DropdownButtonFormField<Protocol>(
          initialValue: protocol,
          decoration: InputDecoration(labelText: l10n.workspaceFieldProtocol),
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
                      inheritedFields.remove('protocol');
                      inheritedFields.remove('port');
                      protocol = p;
                      fieldErrors.remove(username);
                    });
                  }
                },
        ),
        inheritance('protocol'),
        const SizedBox(height: 12),
        pair(
          field(address, l10n.workspaceFieldAddress),
          Column(
            children: [
              field(port, l10n.workspaceFieldPort),
              inheritance('port'),
            ],
          ),
          width: width,
          firstFlex: 3,
        ),
        pair(
          Column(
            children: [
              field(username, l10n.workspaceFieldUsername),
              inheritance('username'),
            ],
          ),
          field(group, l10n.workspaceFieldGroup),
          width: width,
        ),
        field(tags, l10n.workspaceHostTags),
        if (protocol == Protocol.ssh || protocol == Protocol.mosh) ...[
          SwitchListTile(
            key: const Key('host-probe-enabled'),
            title: Text(l10n.workspaceProbeSetting),
            subtitle: Text(l10n.hostEditorProbeSubtitle),
            value: probeEnabled,
            onChanged: saving ? null : (v) => setState(() => probeEnabled = v),
          ),
          if (probeEnabled) ...[
            DropdownButtonFormField<int>(
              initialValue: probeInterval,
              decoration: InputDecoration(
                labelText: l10n.hostEditorProbeInterval,
              ),
              items: HostProbeSettings.intervals
                  .map(
                    (v) => DropdownMenuItem(
                      value: v,
                      child: Text(
                        v < 60
                            ? l10n.hostEditorSeconds(v)
                            : l10n.hostEditorMinutes(v ~/ 60),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: saving
                  ? null
                  : (v) => setState(() => probeInterval = v!),
            ),
            Text(
              probeInterval < 60
                  ? l10n.hostEditorProbePersistent
                  : l10n.hostEditorProbeRelease,
            ),
          ],
        ],
        section(l10n.workspaceSectionAuth),
        if (protocol == Protocol.ssh || protocol == Protocol.mosh) ...[
          if (!Platform.isAndroid)
            SwitchListTile(
              title: Text(l10n.hostEditorUseAgent),
              subtitle: Text(l10n.hostEditorUseAgentSubtitle),
              value: useAgent,
              onChanged: saving
                  ? null
                  : (value) => setState(() {
                      useAgent = value;
                      if (value) keyId = '';
                    }),
            ),
          field(password, l10n.hostEditorPassword, secret: true),
          KeyedSubtree(
            key: const Key('host-saved-key'),
            child: DropdownButtonFormField<String>(
              key: ValueKey(('saved-key-selection', keyId)),
              initialValue: keyId,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.keyLibraryChoose),
              items: [
                DropdownMenuItem(value: '', child: Text(l10n.keyLibraryNone)),
                for (final key in widget.repository.sshKeys)
                  DropdownMenuItem(
                    value: key.id,
                    child: Text(
                      key.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (keyId.isNotEmpty && widget.repository.sshKey(keyId) == null)
                  DropdownMenuItem(
                    value: keyId,
                    enabled: false,
                    child: Text(l10n.keyLibraryMissing),
                  ),
              ],
              onChanged: saving
                  ? null
                  : (value) => setState(() {
                      keyId = value ?? '';
                      if (keyId.isNotEmpty) {
                        useAgent = false;
                        privateKey.clear();
                        passphrase.clear();
                      }
                    }),
            ),
          ),
          const SizedBox(height: 12),
          if (keyId.isEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    privateKey.text.isEmpty
                        ? l10n.hostEditorNoKey
                        : l10n.hostEditorKeyLoaded,
                  ),
                ),
                TextButton(
                  onPressed: saving
                      ? null
                      : () async {
                          void check() {
                            if (!mounted) throw StateError('closed');
                            if (saving) throw StateError('saving');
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
                                () => error = l10n.hostEditorKeyReadFailed,
                              );
                            }
                          }
                        },
                  child: Text(l10n.hostEditorChooseKey),
                ),
                if (privateKey.text.isNotEmpty)
                  IconButton(
                    tooltip: l10n.hostEditorRemoveKey,
                    onPressed: saving
                        ? null
                        : () => setState(() => privateKey.clear()),
                    icon: const Icon(Icons.clear),
                  ),
              ],
            ),
            field(passphrase, l10n.hostEditorPassphrase, secret: true),
          ],
        ] else if (protocol == Protocol.vnc || protocol == Protocol.rdp) ...[
          field(password, l10n.hostEditorPassword, secret: true),
          Text(
            l10n.hostEditorProtocolPasswordOnly(protocol.name.toUpperCase()),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ] else ...[
          Text(
            l10n.hostEditorTelnetNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (jumps.isNotEmpty ||
            widget.repository.hosts.any(
              (h) => h.id != hostId && canJump(h),
            )) ...[
          section(l10n.hostEditorSectionJumps),
          Text(
            l10n.hostEditorJumpHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          for (var i = 0; i < jumps.length; i++)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Text('${i + 1}'),
              title: Text(
                jumpHost(jumps[i])?.label ?? l10n.hostEditorJumpMissingRow,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle:
                  jumpHost(jumps[i]) != null && !canJump(jumpHost(jumps[i]))
                  ? Text(l10n.hostEditorChooseJump)
                  : null,
              trailing: IconButton(
                tooltip: l10n.hostEditorRemoveJump(i + 1),
                onPressed: saving
                    ? null
                    : () => setState(() => jumps.removeAt(i)),
                icon: const Icon(Icons.close),
              ),
            ),
          DropdownButton<String>(
            isExpanded: true,
            hint: Text(l10n.hostEditorAddJump),
            value: null,
            items: widget.repository.hosts
                .where(
                  (h) => h.id != hostId && canJump(h) && !jumps.contains(h.id),
                )
                .map((h) => DropdownMenuItem(value: h.id, child: Text(h.label)))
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
    );
  }

  Widget _dialog(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) requestClose();
      },
      child: FormSurface(
        embedded: false,
        backLabel: l10n.workspaceBackToHosts,
        onBack: requestClose,
        insetPadding: EdgeInsets.symmetric(
          horizontal: MediaQuery.sizeOf(context).width < 600
              ? SalpTokens.space4
              : SalpTokens.space10,
          vertical: SalpTokens.space6,
        ),
        title: Text(_title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: _formContent(context, 520)),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : requestClose,
            child: Text(l10n.hostEditorCancel),
          ),
          FilledButton(
            onPressed: saving ? null : () => save(),
            child: Text(
              saving ? l10n.hostEditorSaving : l10n.hostEditorSaveHost,
            ),
          ),
        ],
      ),
    );
  }

  Widget _embedded(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final horizontal = MediaQuery.sizeOf(context).width < 600
        ? SalpTokens.space4
        : SalpTokens.space4;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Material(
        key: const Key('host-editor'),
        color: theme.colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  IconButton(
                    key: const Key('host-editor-back'),
                    tooltip: l10n.workspaceBackToHosts,
                    onPressed: saving ? null : _cancel,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Text(
                      _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (dirty)
                    Padding(
                      padding: const EdgeInsets.only(right: SalpTokens.space3),
                      child: Container(
                        key: const Key('host-editor-unsaved'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: SalpTokens.space2,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(
                            SalpTokens.radiusBadge,
                          ),
                        ),
                        child: Text(
                          l10n.hostEditorUnsaved,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = (constraints.maxWidth - horizontal * 2).clamp(
                    0.0,
                    720.0,
                  );
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      SalpTokens.space3,
                      horizontal,
                      SalpTokens.space3,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: _formContent(context, width),
                      ),
                    ),
                  );
                },
              ),
            ),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.all(SalpTokens.space3),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: SalpTokens.space2,
                overflowSpacing: SalpTokens.space2,
                children: [
                  TextButton(
                    key: const Key('host-editor-cancel'),
                    onPressed: saving ? null : _cancel,
                    child: Text(l10n.hostEditorCancel),
                  ),
                  if (_canSaveAndConnect)
                    OutlinedButton(
                      key: const Key('host-editor-save'),
                      onPressed: saving
                          ? null
                          : () => _save(connect: false, close: false),
                      child: Text(
                        saving ? l10n.hostEditorSaving : l10n.hostEditorSave,
                      ),
                    )
                  else
                    FilledButton(
                      key: const Key('host-editor-save'),
                      onPressed: saving
                          ? null
                          : () => _save(connect: false, close: false),
                      child: Text(
                        saving
                            ? l10n.hostEditorSaving
                            : l10n.hostEditorSaveHost,
                      ),
                    ),
                  if (_canSaveAndConnect)
                    FilledButton(
                      key: const Key('host-editor-save-connect'),
                      onPressed: saving
                          ? null
                          : () => _save(connect: true, close: false),
                      child: Text(
                        saving
                            ? l10n.hostEditorSaving
                            : l10n.hostEditorSaveAndConnect,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      widget.embedded ? _embedded(context) : _dialog(context);
}
