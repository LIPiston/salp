import 'package:material_ui/material_ui.dart';

import '../core/forwarding_rule.dart';
import '../core/host.dart';
import '../core/repository.dart';
import '../core/tunnels.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';

class ForwardingEditor extends StatefulWidget {
  const ForwardingEditor({
    super.key,
    required this.repository,
    this.rule,
    required this.running,
    required this.onClose,
    required this.onSaved,
  });
  final Repository repository;
  final ForwardingRule? rule;
  final bool running;
  final VoidCallback onClose;
  final ValueChanged<ForwardingRule> onSaved;

  @override
  State<ForwardingEditor> createState() => ForwardingEditorState();
}

class ForwardingEditorState extends State<ForwardingEditor> {
  late final id = widget.rule?.id ?? Host.newId();
  late final authority = widget.repository.epoch;
  late final name = TextEditingController(text: widget.rule?.name ?? '');
  late final listen = TextEditingController(
    text: '${widget.rule?.listenPort ?? 8080}',
  );
  late final target = TextEditingController(
    text: widget.rule?.target ?? '127.0.0.1',
  );
  late final port = TextEditingController(
    text: '${widget.rule?.targetPort ?? 80}',
  );
  late TunnelKind kind = widget.rule?.kind ?? TunnelKind.local;
  late String? hostId = widget.rule?.hostId ?? hosts.firstOrNull?.id;
  late String _saved = _signature;
  bool busy = false;
  String? error;
  late int? _step = widget.rule == null ? 0 : null;
  String? _invalidField;
  List<Host> get hosts => widget.repository.hosts
      .where((host) => host.protocol == Protocol.ssh)
      .toList();
  String get _signature =>
      '${name.text}\x00${listen.text}\x00${target.text}\x00${port.text}\x00$kind\x00$hostId';
  bool get hasChanges => _signature != _saved;

  @override
  void initState() {
    super.initState();
    _saved = _signature;
  }

  @override
  void dispose() {
    name.dispose();
    listen.dispose();
    target.dispose();
    port.dispose();
    super.dispose();
  }

  Future<bool> canClose() async =>
      !busy &&
      (_signature == _saved ||
          await confirmDialog(
            context,
            context.l10n.forwardingRuleDiscard,
            context.l10n.forwardingRuleDiscardNote,
          ));

  Future<void> save() async {
    if (busy || widget.running || !_validate(identity: true, endpoints: true)) {
      return;
    }
    final rule = ForwardingRule(
      id: id,
      name: name.text.trim(),
      hostId: hostId ?? '',
      kind: kind,
      listenPort: int.tryParse(listen.text.trim()) ?? -1,
      target: kind == TunnelKind.dynamic ? '' : target.text.trim(),
      targetPort: kind == TunnelKind.dynamic
          ? 0
          : int.tryParse(port.text.trim()) ?? -1,
    );
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.saveForwardingRule(rule, authority);
      if (!mounted) return;
      _saved = _signature;
      _step = null;
      widget.onSaved(rule);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException || e is StateError
              ? e.toString()
              : context.l10n.hostEditorSaveFailed,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool _validate({bool identity = false, bool endpoints = false}) {
    final l10n = context.l10n;
    String? field;
    String? message;
    if (identity &&
        (name.text.trim().isEmpty ||
            name.text.trim().length > 100 ||
            name.text.trim().contains(RegExp(r'[\x00-\x1f\x7f]')))) {
      field = 'name';
      message = l10n.forwardingWizardNameError;
    } else if (identity && !hosts.any((host) => host.id == hostId)) {
      field = 'host';
      message = l10n.forwardingRuleHostMissing;
    } else if (endpoints) {
      final listenPort = int.tryParse(listen.text.trim()) ?? -1;
      final targetPort = int.tryParse(port.text.trim()) ?? -1;
      if (listenPort < 0 || listenPort > 65535) {
        field = 'listen';
        message = l10n.forwardingWizardListenError;
      } else if (kind != TunnelKind.dynamic &&
          (target.text.trim().isEmpty ||
              target.text.trim().contains(RegExp(r'[\s\x00-\x1f\x7f]')))) {
        field = 'target';
        message = l10n.forwardingWizardTargetError;
      } else if (kind != TunnelKind.dynamic &&
          (targetPort < 1 || targetPort > 65535)) {
        field = 'port';
        message = l10n.forwardingWizardPortError;
      }
    }
    setState(() {
      _invalidField = field;
      error = message;
      if (field != null && _step != null) {
        _step = field == 'name' || field == 'host' ? 1 : 2;
      }
    });
    return field == null;
  }

  void _go(int? step) => setState(() {
    _step = step;
    error = null;
    _invalidField = null;
  });

  void _next() {
    if (_step == 1 && !_validate(identity: true)) return;
    if (_step == 2 && !_validate(endpoints: true)) return;
    _go(_step! + 1);
  }

  Widget _route() {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final remote = kind == TunnelKind.remote;
    Widget node(IconData icon, String label) => Expanded(
      child: Column(
        children: [
          Icon(icon, color: colors.primary, size: 24),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              node(
                remote ? Icons.dns_outlined : Icons.computer,
                remote ? l10n.forwardingRuleHost : l10n.forwardingWizardDevice,
              ),
              const Icon(Icons.arrow_forward, size: 16),
              node(
                remote ? Icons.computer : Icons.dns_outlined,
                remote ? l10n.forwardingWizardDevice : l10n.forwardingRuleHost,
              ),
              if (kind != TunnelKind.dynamic) ...[
                const Icon(Icons.arrow_forward, size: 16),
                node(Icons.route_outlined, l10n.forwardingWizardDestination),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Text(switch (kind) {
            TunnelKind.local => l10n.forwardingRuleLocalNote,
            TunnelKind.remote => l10n.forwardingRuleRemoteNote,
            TunnelKind.dynamic => l10n.forwardingRuleDynamicNote,
          }, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final enabled = !busy && !widget.running;
    return ColoredBox(
      color: colors.surface,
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
                      widget.rule == null
                          ? l10n.forwardingRuleNew
                          : l10n.forwardingRuleEdit,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    key: const Key('forwarding-editor-close'),
                    tooltip: l10n.toolsClose,
                    onPressed: busy ? null : widget.onClose,
                    icon: const Icon(Icons.close, size: 18),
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
                if (_step != null) ...[
                  Text(
                    '${_step! + 1} / 4',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  Text(switch (_step) {
                    0 => l10n.forwardingWizardType,
                    1 => l10n.forwardingWizardHost,
                    2 => l10n.forwardingWizardPorts,
                    _ => l10n.forwardingWizardReview,
                  }, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 16),
                ],
                if (_step == null || _step == 0) ...[
                  SegmentedButton<TunnelKind>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: TunnelKind.local,
                        label: Text(l10n.forwardingRuleLocal),
                      ),
                      ButtonSegment(
                        value: TunnelKind.remote,
                        label: Text(l10n.forwardingRuleRemote),
                      ),
                      ButtonSegment(
                        value: TunnelKind.dynamic,
                        label: Text(l10n.forwardingRuleDynamic),
                      ),
                    ],
                    selected: {kind},
                    onSelectionChanged: enabled
                        ? (value) => setState(() {
                            kind = value.first;
                            error = null;
                            _invalidField = null;
                          })
                        : null,
                  ),
                  const SizedBox(height: 16),
                ],
                if (_step == null || _step == 0 || _step == 3) _route(),
                if (_step == null || _step == 1) ...[
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('forwarding-name'),
                    controller: name,
                    enabled: enabled,
                    decoration: InputDecoration(
                      labelText: l10n.forwardingRuleName,
                      errorText: _invalidField == 'name' ? error : null,
                      errorMaxLines: 3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey(('forwarding-host', hostId)),
                    initialValue: hosts.any((host) => host.id == hostId)
                        ? hostId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.forwardingRuleHost,
                      errorText: _invalidField == 'host' ? error : null,
                      errorMaxLines: 3,
                    ),
                    items: [
                      for (final host in hosts)
                        DropdownMenuItem(
                          value: host.id,
                          child: Text(
                            host.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: enabled
                        ? (value) => setState(() => hostId = value)
                        : null,
                  ),
                  if (_invalidField != 'host' &&
                      !hosts.any((host) => host.id == hostId))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        l10n.forwardingRuleHostMissing,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                ],
                if (_step == null || _step == 2) ...[
                  if (_step == 2)
                    Text(
                      kind == TunnelKind.remote
                          ? l10n.forwardingWizardRemotePorts
                          : kind == TunnelKind.dynamic
                          ? l10n.forwardingRuleDynamicNote
                          : l10n.forwardingWizardLocalPorts,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('forwarding-listen'),
                    controller: listen,
                    enabled: enabled,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: kind == TunnelKind.remote
                          ? l10n.forwardingWizardRemoteListen
                          : l10n.forwardingWizardLocalListen,
                      helperText: l10n.forwardingWizardLoopback,
                      helperMaxLines: 2,
                      errorText: _invalidField == 'listen' ? error : null,
                      errorMaxLines: 3,
                    ),
                  ),
                  if (kind != TunnelKind.dynamic) ...[
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('forwarding-target'),
                      controller: target,
                      enabled: enabled,
                      decoration: InputDecoration(
                        labelText: l10n.toolsForwardingTargetHost,
                        errorText: _invalidField == 'target' ? error : null,
                        errorMaxLines: 3,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('forwarding-port'),
                      controller: port,
                      enabled: enabled,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: l10n.toolsForwardingTargetPort,
                        errorText: _invalidField == 'port' ? error : null,
                        errorMaxLines: 3,
                      ),
                    ),
                  ],
                ],
                if (_step == 3) ...[
                  const SizedBox(height: 16),
                  _summary(l10n.forwardingRuleName, name.text.trim()),
                  _summary(
                    l10n.forwardingRuleHost,
                    hosts
                            .where((host) => host.id == hostId)
                            .firstOrNull
                            ?.label ??
                        l10n.forwardingRuleHostMissing,
                  ),
                  _summary(
                    kind == TunnelKind.remote
                        ? l10n.forwardingWizardRemoteListen
                        : l10n.forwardingWizardLocalListen,
                    listen.text.trim() == '0'
                        ? l10n.forwardingWizardAutomatic
                        : '127.0.0.1:${listen.text.trim()}',
                  ),
                  if (kind != TunnelKind.dynamic)
                    _summary(
                      l10n.forwardingWizardDestination,
                      '${target.text.trim()}:${port.text.trim()}',
                    ),
                ],
                const SizedBox(height: 16),
                Text(
                  widget.running
                      ? l10n.forwardingRuleStopToEdit
                      : l10n.forwardingRuleNote,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                if (_step == null)
                  TextButton(
                    key: const Key('forwarding-open-wizard'),
                    onPressed: enabled ? () => _go(0) : null,
                    child: Text(l10n.forwardingWizardOpen),
                  ),
                if (error != null && _invalidField == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error!,
                      key: const Key('forwarding-editor-error'),
                      style: TextStyle(color: colors.error),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (_step != null && _step! > 0) ...[
                      TextButton(
                        key: const Key('forwarding-back'),
                        onPressed: enabled ? () => _go(_step! - 1) : null,
                        child: Text(l10n.forwardingWizardBack),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: _step != null && _step! < 3
                          ? FilledButton(
                              key: const Key('forwarding-next'),
                              onPressed: enabled ? _next : null,
                              child: Text(l10n.forwardingWizardContinue),
                            )
                          : FilledButton(
                              key: const Key('forwarding-save'),
                              onPressed: enabled ? save : null,
                              child: Text(l10n.hostEditorSave),
                            ),
                    ),
                  ],
                ),
                if (_step == 0)
                  TextButton(
                    key: const Key('forwarding-skip-wizard'),
                    onPressed: enabled ? () => _go(null) : null,
                    child: Text(l10n.forwardingWizardSkip),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );
}
