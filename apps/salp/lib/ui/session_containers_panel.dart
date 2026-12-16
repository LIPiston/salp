import 'package:material_ui/material_ui.dart';

import '../core/session_containers.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

class SessionContainersPanel extends StatefulWidget {
  const SessionContainersPanel({
    super.key,
    required this.controller,
    required this.enabled,
  });
  final SessionContainers controller;
  final bool enabled;

  @override
  State<SessionContainersPanel> createState() => _SessionContainersPanelState();
}

class _SessionContainersPanelState extends State<SessionContainersPanel> {
  String? selected;

  String _actionLabel(ContainerAction action) => switch (action) {
    ContainerAction.start => context.l10n.containerStart,
    ContainerAction.stop => context.l10n.containerStop,
    ContainerAction.restart => context.l10n.containerRestart,
  };

  Future<void> _confirm(
    ManagedContainer container,
    ContainerAction action,
  ) async {
    final controller = widget.controller;
    final engine = controller.engine;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
        ),
        title: Text(
          context.l10n.containerConfirmAction(
            _actionLabel(action),
            container.name,
          ),
        ),
        content: Text('${engine.name} · ${container.id}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.containerCancel),
          ),
          TextButton(
            key: const Key('container-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.containerConfirm),
          ),
        ],
      ),
    );
    if (accepted == true &&
        mounted &&
        widget.enabled &&
        controller.engine == engine) {
      await controller.act(container, action);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final l = context.l10n;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final available = widget.enabled && !controller.busy;
      return ExpansionTile(
        key: const Key('session-panel-docker'),
        enabled: widget.enabled,
        tilePadding: const EdgeInsets.symmetric(horizontal: SalpTokens.space2),
        title: Text(l.containerTitle, style: theme.textTheme.titleSmall),
        leading: const Icon(Icons.widgets_outlined, size: 18),
        onExpansionChanged: (open) {
          if (open && !controller.loaded) controller.refresh();
        },
        children: [
          Wrap(
            spacing: SalpTokens.space1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final engine in ContainerEngine.values)
                TextButton(
                  onPressed: !available
                      ? null
                      : () {
                          setState(() => selected = null);
                          controller.selectEngine(engine);
                          controller.refresh();
                        },
                  child: Text(
                    engine.name == 'docker' ? 'Docker' : 'Podman',
                    style: TextStyle(
                      color: controller.engine == engine
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      decoration: controller.engine == engine
                          ? TextDecoration.underline
                          : null,
                    ),
                  ),
                ),
              IconButton(
                tooltip: l.containerRefresh,
                onPressed: available ? controller.refresh : null,
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
          Text(l.containerOwnership, style: theme.textTheme.bodySmall),
          if (controller.busy) const LinearProgressIndicator(),
          if (controller.error != null)
            Text(
              '${controller.error}',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          if (controller.loaded && controller.containers.isEmpty)
            Text(l.containerEmpty),
          for (final container in controller.containers)
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              padding: const EdgeInsets.symmetric(vertical: SalpTokens.space1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${container.name} · ${container.state}',
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(container.image, style: theme.textTheme.labelSmall),
                  Wrap(
                    spacing: SalpTokens.space1,
                    children: [
                      TextButton(
                        key: Key('container-details-${container.id}'),
                        onPressed: !available
                            ? null
                            : () {
                                setState(() => selected = container.id);
                                controller.details(container);
                              },
                        child: Text(l.containerDetails),
                      ),
                      for (final action
                          in container.running
                              ? [ContainerAction.stop, ContainerAction.restart]
                              : [ContainerAction.start])
                        TextButton(
                          key: Key('container-${action.name}-${container.id}'),
                          onPressed: available && container.owned
                              ? () => _confirm(container, action)
                              : null,
                          child: Text(_actionLabel(action)),
                        ),
                    ],
                  ),
                  if (selected == container.id) ...[
                    Text(l.containerSamples, style: theme.textTheme.labelSmall),
                    if ((controller.history[container.id] ?? []).isEmpty)
                      Text(
                        l.containerNoSamples,
                        style: theme.textTheme.bodySmall,
                      )
                    else ...[
                      _chart(
                        context,
                        'CPU',
                        controller.history[container.id]!
                            .map((s) => s.cpu)
                            .toList(),
                      ),
                      _chart(
                        context,
                        l.containerMemory,
                        controller.history[container.id]!
                            .map((s) => s.memory)
                            .toList(),
                      ),
                    ],
                    Text(l.containerLogs, style: theme.textTheme.labelSmall),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 180),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          controller.logs.isEmpty
                              ? l.containerNoLogs
                              : controller.logs,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: SalpTokens.monoFontFamily,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      );
    },
  );

  Widget _chart(BuildContext context, String label, List<double> values) {
    final colors = Theme.of(context).colorScheme;
    final max = values.fold<double>(100, (a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$label · ${values.last.toStringAsFixed(1)}%',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Semantics(
          label:
              '$label: ${values.map((v) => '${v.toStringAsFixed(1)}%').join(', ')}',
          child: SizedBox(
            height: 48,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final value in values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Container(
                        height: (value / max * 48).clamp(1, 48),
                        color: colors.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
