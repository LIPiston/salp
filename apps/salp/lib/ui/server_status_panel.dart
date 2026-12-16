import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/host.dart';
import '../core/session_containers.dart';
import '../core/session_probe.dart';
import '../l10n/localization.dart';
import 'session_containers_panel.dart';

const double kServerStatusPanelWidth = 320;

/// A server panel beside a single terminal pane. It owns its
/// sampling and container controllers: commands run on independent SSH channels through
/// `runWithResult`, so the interactive shell and the shared SSH transport are
/// never written to or closed here.
class ServerStatusPanel extends StatefulWidget {
  const ServerStatusPanel({
    super.key,
    required this.session,
    required this.enabled,
    required this.authorize,
    this.probe,
    this.onAlert,
  });

  final ValueChanged<String>? onAlert;
  final TerminalSession session;

  /// False while the session is not visible (locked, other section, ...).
  final bool enabled;

  /// Authority guard supplied by the workbench.
  final void Function() authorize;

  /// Test seam. When supplied the panel uses it instead of creating one from
  /// the session's SSH transport and leaves ownership with the caller.
  @visibleForTesting
  final SessionProbeController? probe;

  @override
  State<ServerStatusPanel> createState() => _ServerStatusPanelState();
}

class _ServerStatusPanelState extends State<ServerStatusPanel> {
  late final SessionProbeController _probe;
  late final bool _ownsProbe;
  double _cpuThreshold = 85;
  double _memoryThreshold = 90;
  double _temperatureThreshold = 80;
  bool _alertActive = false;
  final List<String> _alertHistory = <String>[];
  late final SessionContainers _containers;

  @override
  void initState() {
    super.initState();
    _ownsProbe = widget.probe == null;
    _probe =
        widget.probe ??
        SessionProbeController(
          run: _runOnSession,
          authorize: widget.authorize,
          canRun: () =>
              mounted &&
              widget.enabled &&
              _transportReady &&
              widget.session.connected,
        );
    _containers = SessionContainers(
      run: (command, authorize) => _probe.run(command, authorize),
      authorize: () => widget.authorize(),
      canRun: () => mounted && _canCollect,
    );
    widget.session.addListener(_onSession);
    if (_canCollect) _probe.start();
  }

  @override
  void didUpdateWidget(ServerStatusPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      _containers.invalidate();
      oldWidget.session.removeListener(_onSession);
      widget.session.addListener(_onSession);
    }
    // didUpdateWidget runs during build; synchronising can notify listeners of
    // the probe, so defer it until the frame is complete.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void dispose() {
    _containers.dispose();
    widget.session.removeListener(_onSession);
    if (_ownsProbe) {
      _probe.dispose();
    } else {
      // The injected probe outlives this panel; no localized reason is frozen
      // here because the reason is only meaningful while the panel is shown.
      _probe.pause();
    }
    super.dispose();
  }

  void _onSession() {
    if (mounted) _sync();
  }

  bool get _isInjected => widget.probe != null;

  bool get _sshLike {
    final protocol = widget.session.host?.protocol;
    return protocol == Protocol.ssh || protocol == Protocol.mosh;
  }

  bool get _protocolSupported => _sshLike;

  bool get _transportReady =>
      !widget.session.closed &&
      widget.session.connected &&
      (_isInjected || widget.session.ssh != null);

  bool get _canCollect =>
      widget.enabled && _protocolSupported && _transportReady;

  /// Structural pause reason. The localized text is resolved in the build so
  /// a language change does not leave a frozen message in the probe.
  bool get _connecting =>
      widget.session.phase == TerminalConnectionPhase.connecting ||
      widget.session.connected;

  void _sync() {
    if (!_canCollect) _containers.invalidate();
    if (!_protocolSupported) {
      _probe.pause();
    } else if (!widget.enabled) {
      _probe.pause();
    } else if (!_transportReady) {
      _probe.pause();
    } else if (!_probe.running) {
      _probe.start();
    }
  }

  Future<ProbeCommandResult> _runOnSession(
    String command,
    void Function() authorize,
  ) async {
    final ssh = widget.session.ssh;
    if (ssh == null || widget.session.closed || !widget.session.connected) {
      throw LocalizedStateError((l10n) => l10n.auxServerStatusDisconnected);
    }
    final result = await ssh.client.runWithResult(
      command,
      authorize: authorize,
    );
    return ProbeCommandResult(
      stdout: utf8.decode(result.stdout, allowMalformed: true),
      stderr: utf8.decode(result.stderr, allowMalformed: true),
      exitCode: result.exitCode,
    );
  }

  String _statusText(AppLocalizations l10n) {
    if (!_protocolSupported) return l10n.auxServerStatusUnsupported;
    if (!widget.enabled) return l10n.auxServerStatusPaused;
    if (!_transportReady) {
      return _connecting
          ? l10n.auxServerStatusConnectingProbe
          : l10n.auxServerStatusDisconnectedPaused;
    }
    return _probe.status;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    return Container(
      key: const Key('session-panel'),
      width: kServerStatusPanelWidth,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(left: BorderSide(color: colors.outlineVariant)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.monitor_heart_outlined,
                    size: 16,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.auxServerStatusTitle,
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _statusDot(colors, l10n),
                ],
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Expanded(
              child: ListenableBuilder(
                listenable: _probe,
                builder: (context, _) => Scrollbar(
                  child: ListView(
                    key: const Key('session-panel-list'),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                    children: [
                      _statusLine(context),
                      const SizedBox(height: 10),
                      _metricCard(
                        context,
                        key: const Key('session-panel-cpu'),
                        label: 'CPU',
                        value: _probe.metrics == null
                            ? '—'
                            : '${_probe.metrics!.cpu.toStringAsFixed(0)}%',
                        progress: _probe.metrics == null
                            ? null
                            : (_probe.metrics!.cpu / 100).clamp(0, 1),
                      ),
                      if (_probe.metrics != null) ...[
                        const SizedBox(height: 8),
                        _historyChart(context),
                        const SizedBox(height: 8),
                        _extendedMetrics(context),
                        const SizedBox(height: 8),
                        _alerts(context),
                      ],
                      const SizedBox(height: 8),
                      _metricCard(
                        context,
                        key: const Key('session-panel-memory'),
                        label: l10n.auxServerStatusMemory,
                        value: _probe.metrics == null
                            ? '—'
                            : '${_gib(_probe.metrics!.memoryUsed)} / ${_gib(_probe.metrics!.memoryTotal)} GiB',
                        progress: _probe.metrics == null
                            ? null
                            : (_probe.metrics!.memoryUsed /
                                      _probe.metrics!.memoryTotal)
                                  .clamp(0, 1),
                      ),
                      if (_probe.metrics != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _probe.metrics!.network,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          l10n.auxServerStatusUptime(_probe.metrics!.uptime),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _processes(context, l10n),
                      const SizedBox(height: 4),
                      SessionContainersPanel(
                        controller: _containers,
                        enabled: _canCollect,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusDot(ColorScheme colors, AppLocalizations l10n) {
    final active = _probe.running && _transportReady;
    return Tooltip(
      message: _statusText(l10n),
      child: Icon(
        Icons.circle,
        size: 8,
        color: active ? colors.primary : colors.onSurfaceVariant,
      ),
    );
  }

  Widget _statusLine(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            Icons.info_outline,
            size: 14,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            _statusText(l10n),
            key: const Key('session-panel-status'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _metricCard(
    BuildContext context, {
    required Key key,
    required String label,
    required String value,
    required double? progress,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(value, style: theme.textTheme.titleMedium),
          if (progress != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: colors.surfaceContainerHighest,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _historyChart(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final values = _probe.history.map((m) => m.cpu).toList();
    final memory = _probe.history
        .map(
          (m) => (m.memoryUsed / m.memoryTotal * 100).clamp(0, 100).toDouble(),
        )
        .toList();
    return Container(
      key: const Key('session-panel-history'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.auxServerHistory,
                  style: theme.textTheme.labelMedium,
                ),
              ),
              Text('${values.length}', style: theme.textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 34,
            child: CustomPaint(
              painter: _HistoryPainter(
                values,
                memory,
                colors.primary,
                colors.tertiary,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _extendedMetrics(BuildContext context) {
    final m = _probe.metrics!;
    final l10n = context.l10n;
    final rows = <String>[
      if (m.diskTotal != null && m.diskUsed != null)
        '${l10n.auxServerDisk}: ${_gib(m.diskUsed!)} / ${_gib(m.diskTotal!)} GiB',
      if (m.readRate != null && m.writeRate != null)
        '${l10n.auxServerIo}: ↓ ${_rate(m.readRate!)} · ↑ ${_rate(m.writeRate!)}',
      if (m.gpuPercent != null) 'GPU: ${m.gpuPercent!.toStringAsFixed(0)}%',
      if (m.temperatureC != null)
        '${l10n.auxServerTemperature}: ${m.temperatureC!.toStringAsFixed(1)}°C',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows
          .map(
            (line) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                line,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _alerts(BuildContext context) {
    final l10n = context.l10n;
    final m = _probe.metrics!;
    final warning =
        m.cpu >= _cpuThreshold ||
        m.memoryUsed / m.memoryTotal * 100 >= _memoryThreshold ||
        (m.temperatureC ?? 0) >= _temperatureThreshold;
    if (warning && !_alertActive) {
      _alertHistory.add(m.at.toIso8601String());
      if (_alertHistory.length > 20) _alertHistory.removeAt(0);
      _alertActive = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled) {
          widget.onAlert?.call(l10n.auxServerAlertTriggered);
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(l10n.auxServerAlertTriggered),
              duration: const Duration(seconds: 3),
            ),
          );
        }
      });
    }
    if (!warning) _alertActive = false;
    return ExpansionTile(
      key: const Key('session-panel-alerts'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      leading: Icon(
        warning ? Icons.warning_amber_outlined : Icons.notifications_none,
        size: 18,
        color: warning ? Theme.of(context).colorScheme.error : null,
      ),
      title: Text(
        l10n.auxServerAlerts,
        style: Theme.of(context).textTheme.titleSmall,
      ),
      subtitle: Text(
        warning ? l10n.auxServerAlertTriggered : l10n.auxServerAlertClear,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      children: [
        _thresholdSlider(
          l10n.auxServerCpuThreshold,
          _cpuThreshold,
          (v) => setState(() => _cpuThreshold = v),
        ),
        _thresholdSlider(
          l10n.auxServerMemoryThreshold,
          _memoryThreshold,
          (v) => setState(() => _memoryThreshold = v),
        ),
        _thresholdSlider(
          l10n.auxServerTemperatureThreshold,
          _temperatureThreshold,
          (v) => setState(() => _temperatureThreshold = v),
        ),
        Text(
          '${l10n.auxServerAlertHistory}: ${_alertHistory.length}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        for (final stamp in _alertHistory.reversed.take(3))
          Text(stamp, style: Theme.of(context).textTheme.labelSmall),
        if (warning)
          TextButton.icon(
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.auxServerAlertTriggered)),
            ),
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(l10n.auxServerNotify),
          ),
      ],
    );
  }

  Widget _thresholdSlider(
    String label,
    double value,
    ValueChanged<double> changed,
  ) => Row(
    children: [
      Expanded(
        child: Text(
          '$label ${value.toStringAsFixed(0)}%',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      SizedBox(
        width: 110,
        child: Slider(
          value: value,
          min: 50,
          max: 100,
          divisions: 10,
          onChanged: changed,
        ),
      ),
    ],
  );

  String _rate(double bytes) => bytes >= 1048576
      ? '${(bytes / 1048576).toStringAsFixed(1)} MiB/s'
      : '${(bytes / 1024).toStringAsFixed(1)} KiB/s';

  Widget _processes(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final list = _probe.processes ?? const <ProcessInfo>[];
    final summary = _probe.loadingProcesses
        ? l10n.auxServerStatusLoading
        : _probe.processError != null
        ? _probe.processError!
        : _probe.processesLoaded
        ? l10n.auxServerStatusProcessCount(list.length)
        : l10n.auxServerStatusCollapsed;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('session-panel-processes'),
        initiallyExpanded: false,
        enabled: _canCollect,
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        leading: const Icon(Icons.list_alt_outlined, size: 18),
        title: Text(
          l10n.auxServerStatusProcesses,
          style: theme.textTheme.titleSmall,
        ),
        subtitle: Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis),
        onExpansionChanged: (open) {
          if (open && _canCollect) _probe.loadProcesses();
        },
        children: [
          if (_probe.loadingProcesses) const LinearProgressIndicator(),
          if (_probe.processError != null)
            _retryRow(
              context,
              l10n,
              _probe.processError!,
              _probe.processesLoaded
                  ? () => _probe.loadProcesses(retry: true)
                  : null,
            )
          else if (list.isEmpty)
            Text(
              _probe.processesLoaded
                  ? l10n.auxServerStatusNoProcesses
                  : l10n.auxServerStatusExpandProcesses,
              style: theme.textTheme.bodySmall,
            )
          else
            for (final process in list)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '${process.pid} · ${process.cpu.toStringAsFixed(1)}% · ${process.memory.toStringAsFixed(1)}% · ${process.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
        ],
      ),
    );
  }

  Widget _retryRow(
    BuildContext context,
    AppLocalizations l10n,
    String message,
    VoidCallback? retry,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
        if (retry != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: retry,
              child: Text(l10n.auxServerStatusRetry),
            ),
          ),
      ],
    );
  }

  String _gib(int bytes) => (bytes / 1073741824).toStringAsFixed(1);
}

class _HistoryPainter extends CustomPainter {
  const _HistoryPainter(this.values, this.memory, this.color, this.memoryColor);
  final List<double> values, memory;
  final Color color, memoryColor;
  @override
  void paint(Canvas canvas, Size size) {
    void draw(List<double> series, Color stroke) {
      if (series.length < 2) return;
      final path = Path();
      for (var i = 0; i < series.length; i++) {
        final point = Offset(
          size.width * i / (series.length - 1),
          size.height * (1 - series[i].clamp(0, 100) / 100),
        );
        if (i == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }

    draw(values, color);
    draw(memory, memoryColor);
  }

  @override
  bool shouldRepaint(_HistoryPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.memory != memory ||
      oldDelegate.color != color ||
      oldDelegate.memoryColor != memoryColor;
}
