import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/forwarding_rule.dart';
import '../core/forwarding_starter.dart';
import '../core/host.dart';
import '../core/repository.dart';
import '../core/tunnels.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'forwarding_editor.dart';

class ForwardingRulesPage extends StatefulWidget {
  const ForwardingRulesPage({
    super.key,
    required this.repository,
    required this.sessions,
    required this.live,
    this.onConnectHost,
  });
  final Repository repository;
  final List<TerminalSession> sessions;
  final Widget live;
  final Future<TerminalSession?> Function(Host)? onConnectHost;
  @override
  State<ForwardingRulesPage> createState() => _ForwardingRulesPageState();
}

class _ForwardingRulesPageState extends State<ForwardingRulesPage> {
  final _starter = ForwardingStarter();
  final _busy = <String>{};
  GlobalKey<ForwardingEditorState>? _editorKey;
  ForwardingRule? _editing;
  bool _live = false;
  String? _error;
  final _listeners = <Listenable>{};
  Repository get repo => widget.repository;
  List<Tunnel> get _tunnels => [
    for (final session in widget.sessions)
      ...session.tunnels.where((tunnel) => tunnel.active),
  ];
  Tunnel? _running(String id) =>
      _tunnels.where((tunnel) => tunnel.ruleId == id).firstOrNull;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(ForwardingRulesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bind();
  }

  void _bind() {
    final wanted = <Listenable>{repo.revision, ...widget.sessions, ..._tunnels};
    for (final item in _listeners.difference(wanted)) {
      item.removeListener(_changed);
    }
    for (final item in wanted.difference(_listeners)) {
      item.addListener(_changed);
    }
    _listeners
      ..clear()
      ..addAll(wanted);
  }

  void _changed() {
    if (mounted) {
      _bind();
      setState(() {});
    }
  }

  @override
  void dispose() {
    for (final item in _listeners) {
      item.removeListener(_changed);
    }
    super.dispose();
  }

  Future<bool> _close() async {
    if (_editorKey != null &&
        !await (_editorKey!.currentState?.canClose() ?? Future.value(false))) {
      return false;
    }
    if (!mounted) return false;
    setState(() {
      _editorKey = null;
      _editing = null;
    });
    return true;
  }

  Future<void> _edit(ForwardingRule? rule) async {
    if (!await _close() || repo.locked) return;
    setState(() {
      _live = false;
      _editing = rule;
      _editorKey = GlobalKey<ForwardingEditorState>();
    });
  }

  Future<void> _toggle(ForwardingRule rule) async {
    if (repo.locked || !_busy.add(rule.id)) return;
    setState(() => _error = null);
    try {
      if (_editing?.id == rule.id &&
          (_editorKey?.currentState?.hasChanges ?? false) &&
          !await _close()) {
        return;
      }
      final running = _running(rule.id);
      if (running != null) {
        await running.close();
      } else {
        await _starter.start(
          repo,
          rule,
          (host) async {
            if (widget.onConnectHost != null) {
              return widget.onConnectHost!(host);
            }
            return widget.sessions
                .where(
                  (session) =>
                      session.host?.id == host.id &&
                      session.connected &&
                      !session.closed,
                )
                .firstOrNull;
          },
          authorize: () {
            if (!mounted) throw StateError('Forwarding page closed');
          },
        );
      }
    } catch (e) {
      if (mounted && !repo.locked) {
        setState(
          () => _error = e is StateError
              ? e.toString()
              : context.l10n.toolsForwardingCreateFailed,
        );
      }
    } finally {
      _busy.remove(rule.id);
      if (mounted) _changed();
    }
  }

  Future<void> _delete(ForwardingRule rule) async {
    if (_running(rule.id) != null || _busy.contains(rule.id)) return;
    final authority = repo.epoch;
    if (!await confirmDialog(
      context,
      context.l10n.forwardingRuleDelete,
      context.l10n.forwardingRuleDeleteNote,
    )) {
      return;
    }
    try {
      await repo.removeForwardingRule(rule.id, authority);
      if (mounted && _editing?.id == rule.id) {
        setState(() {
          _editorKey = null;
          _editing = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.hostEditorSaveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final rules = repo.forwardingRules;
    final editor = _editorKey == null
        ? null
        : ForwardingEditor(
            key: _editorKey,
            repository: repo,
            rule: _editing,
            running:
                _editing != null &&
                (_running(_editing!.id) != null ||
                    _busy.contains(_editing!.id)),
            onClose: _close,
            onSaved: (rule) => setState(() => _editing = rule),
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 740;
        final inventory = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: colors.surfaceContainerLow,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('forwarding-new'),
                    onPressed: () => _edit(null),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(l10n.forwardingRuleNew),
                  ),
                  TextButton.icon(
                    key: const Key('forwarding-live'),
                    onPressed: () async {
                      if (await _close()) setState(() => _live = !_live);
                    },
                    icon: const Icon(Icons.route_outlined, size: 18),
                    label: Text(
                      _live
                          ? l10n.forwardingRuleSaved
                          : l10n.toolsForwardingRunning,
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  key: const Key('forwarding-start-error'),
                  style: TextStyle(color: colors.error),
                ),
              ),
            Expanded(
              child: _live
                  ? widget.live
                  : rules.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.route_outlined,
                              size: 40,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(height: 24),
                            Text(
                              l10n.forwardingRuleEmpty,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: Text(
                                l10n.forwardingRuleNote,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text(
                          l10n.forwardingRuleSaved,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, box) {
                            final columns = ((box.maxWidth + 12) / 332)
                                .floor()
                                .clamp(1, 20);
                            final width =
                                (box.maxWidth - (columns - 1) * 12) / columns;
                            return Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final rule in rules)
                                  SizedBox(width: width, child: _card(rule)),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
            ),
          ],
        );
        if (narrow) {
          return Stack(
            fit: StackFit.expand,
            children: [
              Offstage(offstage: editor != null, child: inventory),
              ?editor,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: inventory),
            if (editor != null) ...[
              const VerticalDivider(width: 1),
              SizedBox(width: 340, child: editor),
            ],
          ],
        );
      },
    );
  }

  Widget _card(ForwardingRule rule) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final running = _running(rule.id);
    final busy = _busy.contains(rule.id);
    final host = repo.hosts
        .where(
          (host) => host.id == rule.hostId && host.protocol == Protocol.ssh,
        )
        .firstOrNull;
    final selected = _editing?.id == rule.id;
    final route = rule.kind == TunnelKind.dynamic
        ? 'SOCKS5 · 127.0.0.1:${running?.listenPort ?? rule.listenPort}'
        : '${rule.kind == TunnelKind.local ? "L" : "R"} · 127.0.0.1:${running?.listenPort ?? rule.listenPort} → ${rule.target}:${rule.targetPort}';
    return Material(
      color: colors.surfaceContainer,
      borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
      child: InkWell(
        key: ValueKey('forwarding-rule-${rule.id}'),
        onTap: () => _edit(rule),
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
            border: Border.all(
              color: selected ? colors.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.route_outlined, color: colors.primary, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      rule.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    key: ValueKey('forwarding-toggle-${rule.id}'),
                    tooltip: running == null
                        ? l10n.forwardingRuleStart
                        : l10n.forwardingRuleStop,
                    onPressed: busy || (running == null && host == null)
                        ? null
                        : () => _toggle(rule),
                    icon: Icon(
                      busy
                          ? Icons.hourglass_empty
                          : running == null
                          ? Icons.play_arrow
                          : Icons.stop,
                      size: 20,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: l10n.toolsEdit,
                    onSelected: (_) => _delete(rule),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'delete',
                        enabled: running == null && !busy,
                        child: Text(l10n.forwardingRuleDelete),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                route,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontFamily: SalpTokens.monoFontFamily),
              ),
              const SizedBox(height: 8),
              Text(
                '${host?.label ?? l10n.forwardingRuleHostMissing} · ${busy
                    ? l10n.forwardingRuleBusy
                    : running == null
                    ? l10n.forwardingRuleStopped
                    : l10n.forwardingRuleRunning}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: running == null
                      ? colors.onSurfaceVariant
                      : colors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
