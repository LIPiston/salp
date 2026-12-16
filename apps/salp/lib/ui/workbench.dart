import 'shortcut_dispatch.dart';

import 'dart:convert';

import '../core/host_probe.dart';
import 'background_surface.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart' show BufferRangeLine, CellOffset;

import '../core/host.dart';
import '../core/host_search.dart';
import '../core/host_target.dart';
import '../core/repository.dart';
import '../core/master_password.dart';
import '../core/sensitive_authentication.dart';
import '../core/connection.dart';
import '../core/auto_reconnect_policy.dart';
import '../core/appearance.dart';
import '../core/workspace.dart';
import '../core/sftp_session.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'settings_page.dart';
import 'host_library.dart';
import 'fleet.dart';
import 'host_exchange.dart';
import 'task_center.dart';
import 'alerts_center.dart';
import 'remote_files.dart';
import 'sftp_view.dart';
import 'tunnel_dialog.dart';
import 'import_dialog.dart';
import 'snippets_dialog.dart';
import 'scripts_panel.dart' show ScriptTarget;
import 'logs_dialog.dart';
import 'mcp_dialog.dart';
import 'serial_dialog.dart';
import 'split_pane.dart';
import '../core/mcp.dart';
import '../core/platform_lock.dart';
import '../core/android_documents.dart';
import '../core/platform_files.dart';
import '../core/vnc.dart';
import '../core/rdp.dart';
import 'vnc_view.dart';
import 'highlight_dialog.dart';
import 'sensitive_authentication.dart';
import 'terminal_pane.dart';
import 'mcp_execution_frame.dart';
import 'server_status_panel.dart';
import 'connection_overlay.dart';
import 'quick_switch.dart';

class _Tab {
  _Tab.terminal(this.terminal, {this.agent = false, this.localShell = false})
    : files = null,
      desktop = null;
  _Tab.files(this.files)
    : agent = false,
      localShell = false,
      terminal = null,
      desktop = null;
  _Tab.desktop(this.desktop)
    : agent = false,
      localShell = false,
      terminal = null,
      files = null;
  Map<String, dynamic>? restoredPane;
  final bool agent;

  /// True only for a shell started by `local()`. Serial devices, MCP agent
  /// sessions and remote terminals have a different lifecycle and must not be
  /// labelled or searched as local terminals.
  final bool localShell;
  final VncSession? desktop;
  final TerminalSession? terminal;
  final SftpSession? files;
  final paneKey = GlobalKey();
  final paneFocus = FocusScopeNode();
  final terminalPane = GlobalKey<TerminalPaneState>();
  String get title =>
      terminal?.title ??
      (files != null
          ? '${files!.host.label} · SFTP'
          : '${desktop!.host.label} · ${desktop!.host.protocol.name.toUpperCase()}');
  Listenable get listenable => terminal ?? files ?? desktop!;
  String get status => terminal?.status ?? files?.status ?? desktop!.status;
  bool get connected =>
      terminal?.connected ??
      (files != null
          ? files!.phase == SftpPhase.connected
          : desktop!.connected);
  Future<void> close() =>
      terminal?.close() ?? files?.close() ?? desktop!.close();
}

/// User-visible title for a locally opened shell. Windows names the real shell
/// so it is not mistaken for a POSIX terminal; quick switch still adds the
/// localized label as a search keyword on every platform.
String localSessionTitle(String localizedLabel, int sequence) =>
    '${Platform.isWindows ? 'PowerShell' : localizedLabel} $sequence';

typedef MasterPasswordCheck = Future<bool> Function(
  String password,
  Map<String, String> verifier,
);

/// Owns the workbench resource shutdown so the desktop tray can wait for MCP
/// and its audit log before the native window destroys the isolate. The close
/// hook runs at most once; every caller awaits the same future.
class WorkbenchShutdown {
  Future<void> Function()? _close;
  Future<void>? _done;

  /// Registers the mounted workbench's closer. A shutdown that already ran
  /// cannot be undone, so the new hook is left unregistered.
  @visibleForTesting
  void attach(Future<void> Function() close) {
    if (_done == null) _close = close;
  }

  /// Forgets [close] when that workbench is disposed without quitting.
  @visibleForTesting
  void detach(Future<void> Function() close) {
    if (_close == close) _close = null;
  }

  /// Closes workbench resources once. Reentrant calls share the first future,
  /// including calls made after it completed.
  Future<void> shutdown() {
    final done = _done;
    if (done != null) return done;
    return _done = _runClose();
  }

  Future<void> _runClose() async {
    final close = _close;
    _close = null;
    if (close != null) await close();
  }
}

class Workbench extends StatefulWidget {
  const Workbench({
    super.key,
    required this.repository,
    this.verifyPassword,
    this.shutdown,
  });
  final Repository repository;

  /// Lets the desktop quit path await MCP/audit shutdown while the window may
  /// still be hidden. Normal widget disposal also uses it, exactly once.
  final WorkbenchShutdown? shutdown;

  /// Overridable only so lock-race tests can hold verification open at a
  /// deterministic barrier. Production always uses [MasterPassword.verify].
  @visibleForTesting
  final MasterPasswordCheck? verifyPassword;
  @override
  State<Workbench> createState() => _WorkbenchState();
}

enum _View { library, session, fleet }

enum _NewConnectionAction { target, local, serial, quickSwitch }

/// Explicit target input for the new-connection menu. Returns an unsaved
/// [HostTarget]; ambiguous text stays in the dialog instead of creating a
/// draft or a connection.
class _NewConnectionDialog extends StatefulWidget {
  const _NewConnectionDialog();

  @override
  State<_NewConnectionDialog> createState() => _NewConnectionDialogState();
}

class _NewConnectionDialogState extends State<_NewConnectionDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final target = HostTarget.parse(_controller.text);
    if (target == null) {
      // Ambiguous text must never create a draft or a connection.
      setState(() => _error = context.l10n.workspaceSearchOnlyHint);
      return;
    }
    Navigator.of(context).pop(target);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(l10n.workspaceNewConnection),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('new-connection-target-field'),
            controller: _controller,
            autofocus: true,
            autocorrect: false,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: l10n.workspaceNewConnectionHint,
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: SalpTokens.space2),
              child: Text(
                _error!,
                key: const Key('new-connection-target-error'),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          key: const Key('new-connection-target-submit'),
          onPressed: _submit,
          child: Text(l10n.workspaceNewConnection),
        ),
      ],
    );
  }
}

class _WorkbenchState extends State<Workbench>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  bool locked = false, osLocked = false, manualLock = false;
  bool _osLockObserved = false;
  bool _osLockCycleObserved = false;
  _View view = _View.library;
  String? fleetHost;
  bool wall = false;
  FleetLayout get layout =>
      FleetLayout.values
          .where((v) => v.name == repo.workspaceLayout)
          .firstOrNull ??
      FleetLayout.classic;
  void showFleet([Host? host]) {
    if (repo.locked) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      fleetHost = host?.id;
      wall = false;
      settingsSelected = false;
      view = _View.fleet;
      _pendingSplit = null;
    });
  }

  Future<void> changeLayout(FleetLayout next) async {
    try {
      await repo.update(
        (draft) => draft.workspaceLayout = next.name,
        authority: repo.epoch,
      );
    } catch (_) {
      if (mounted && !repo.locked) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.fleetSaveError)));
      }
      return;
    }
    if (!mounted || repo.locked) return;
    if (next == FleetLayout.host) {
      showFleet();
    } else if (next == FleetLayout.focus && tabs.isNotEmpty) {
      selectTab(currentTab ?? tabs.first);
    } else {
      setState(() {});
    }
  }

  LibrarySection section = LibrarySection.hosts;
  final _libraryKey = GlobalKey<HostLibraryState>();
  late final AnimationController _sessionEntry;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late final McpServer mcp;
  Future<void>? _shutdownFuture;
  bool _pendingMcpAutoStart = false;
  String? _mcpAutoStartMessage;
  Future<void>? _mcpAutoStartTask;

  /// Test seam: lets lifecycle tests start/observe the MCP server owned here.
  @visibleForTesting
  McpServer get mcpServer => mcp;
  @visibleForTesting
  bool get pendingMcpAutoStart => _pendingMcpAutoStart;
  @visibleForTesting
  String? get mcpAutoStartMessage => _mcpAutoStartMessage;
  @visibleForTesting
  Future<void>? get mcpAutoStartTask => _mcpAutoStartTask;
  @visibleForTesting
  int get autoReconnectTimerCountForTesting => _autoReconnectTimers.length;

  /// Opens terminal/SFTP tabs with their host metadata but without dialing
  /// either endpoint. Quick-switch tests need the tabs' labels and keywords,
  /// not a live transport, and a real SSH connect would leave its 15-second
  /// timeout pending in the fake test zone after the widget is gone.
  @visibleForTesting
  void openSessionForTesting({Host? terminal, Host? files}) {
    if (files != null) openTab(_Tab.files(SftpSession(files)));
    if (terminal != null) {
      final session = TerminalSession(terminal.label, host: terminal);
      session.configureHighlight(repo);
      openTab(_Tab.terminal(session));
    }
  }

  bool _approving = false;
  bool _recoveryReported = false;
  int _authGeneration = 0;
  int _authAttempt = 0;
  DateTime lastActivity = DateTime.now();
  Timer? idleTimer;
  final _probes = <String, HostProbeController>{};
  final _probeSignatures = <String, String>{};
  final _resumeProbes = <String>{};
  @visibleForTesting
  Map<String, HostProbeController> get probes => _probes;
  void reconcileProbes() {
    final eligible = repo.hosts
        .where(
          (h) =>
              h.probe.enabled &&
              (h.protocol == Protocol.ssh || h.protocol == Protocol.mosh),
        )
        .toList();
    for (final id in _probes.keys.toList()) {
      final host = eligible.where((h) => h.id == id).firstOrNull;
      final signature = host == null
          ? ''
          : jsonEncode([
              host.toJson(),
              repo.credentials[id]?.toJson(),
              repo.sshKey(repo.credentials[id]?.keyId ?? '')?.toJson(),
            ]);
      if (host == null || signature != _probeSignatures[id]) {
        _probes.remove(id)?.dispose();
        _probeSignatures.remove(id);
      }
    }
    for (final host in eligible) {
      if (_probes.containsKey(host.id)) continue;
      final authority = repo.epoch;
      final probe = HostProbeController(
        settings: host.probe,
        connect: (check) => SshProbeTransport.connect(repo, host, check),
        authorize: () => repo.checkAuthority(authority),
      );
      probe.addListener(() {
        if (mounted) setState(() {});
      });
      _probes[host.id] = probe;
      _probeSignatures[host.id] = jsonEncode([
        host.toJson(),
        repo.credentials[host.id]?.toJson(),
        repo.sshKey(repo.credentials[host.id]?.keyId ?? '')?.toJson(),
      ]);
    }
  }

  void restartProbe(Host host) {
    if (!repo.locked) unawaited(_probes[host.id]?.retry());
  }

  Widget probeControl(Host host) {
    final probe = _probes[host.id];
    if (probe == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: probe,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final l10n = context.l10n;
        final metrics = probe.metrics;
        final style = theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        );
        return Tooltip(
          message: probe.status,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      metrics?.summary ?? l10n.workspaceProbeCpuUnknown,
                      key: Key('host-metrics-${host.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                    Text(
                      l10n.workspaceProbeUptime(metrics?.uptime ?? '—'),
                      key: Key('host-uptime-${host.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 36,
                height: 36,
                child: IconButton(
                  tooltip: probe.running
                      ? l10n.workspaceProbeSampling
                      : l10n.workspaceRetryProbe,
                  onPressed: probe.running ? null : () => restartProbe(host),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  icon: Icon(
                    probe.running
                        ? Icons.monitor_heart_outlined
                        : Icons.refresh,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    widget.shutdown?.attach(_shutdownResources);
    if (layout == FleetLayout.host) view = _View.fleet;
    _sessionEntry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1,
    );
    WidgetsBinding.instance.addObserver(this);
    PlatformLock.listen((value) {
      if (!mounted) return;
      osLocked = value;
      if (value) {
        _osLockObserved = true;
        if (!locked) {
          lock(manual: false, osEvent: true);
        } else {
          // After a manual lock, an observed OS session lock/unlock cycle is
          // the configured resume path, but the event alone does not prove
          // that a credential challenge occurred. A bare OS unlock is not
          // enough.
          if (manualLock && repo.masterPassword == null) {
            _osLockCycleObserved = true;
          }
          _authGeneration++;
          setState(() {});
        }
      } else if (locked) {
        // Only an OS-only lock, or a manual lock with an observed OS
        // lock/unlock cycle, may resume without an application password.
        if (_osLockObserved &&
            repo.masterPassword == null &&
            (!manualLock || _osLockCycleObserved)) {
          resumeUnlocked();
        } else {
          // The OS lock has ended. A remaining password challenge is an
          // application lock, even if the OS locks again before it is solved.
          if (!repo.mcpLocked) repo.setLockState(true);
          setState(() {});
        }
      } else {
        setState(() {});
      }
    });
    mcp = McpServer(
      repo,
      approve: (approval) async {
        if (_approving || !mounted || repo.locked) return false;
        _approving = true;
        try {
          return await mcpApprovalDialog(context, approval);
        } finally {
          _approving = false;
        }
      },
      openSession: (host, label, authorize) async {
        authorize();
        if (!mounted || repo.mcpLocked) {
          throw StateError(appStrings.workspaceLockNeedsUnlock);
        }
        final session = TerminalSession('Agent · $label', host: host);
        session.configureHighlight(repo);
        final tab = _Tab.terminal(session, agent: true);
        if (repo.locked) {
          session.setLocked(true, preserveSession: true);
          tabs.add(tab);
          workspaces.add(SessionWorkspace(Host.newId(), tab));
        } else {
          openTab(tab);
        }
        if (host.protocol == Protocol.mosh) {
          await session.openMosh(
            repo,
            (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
            (r) => authDialog(context, r),
            authorize: authorize,
          );
        } else {
          await session.openSsh(
            repo,
            (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
            (r) => authDialog(context, r),
            authorize: authorize,
            mcp: true,
          );
        }
        return session;
      },
    );
    locked = repo.startupAuthentication && repo.masterPassword != null;
    manualLock = locked;
    repo.locked = locked;
    _evaluateMcpAutoStart();
    WidgetsBinding.instance.addPostFrameCallback((_) => reportRecovery());
    reconcileProbes();
    repo.revision.addListener(reconcileProbes);
    idleTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!repo.mcpLocked &&
          repo.masterPassword != null &&
          repo.autoLockMinutes > 0 &&
          DateTime.now().difference(lastActivity).inMinutes >=
              repo.autoLockMinutes) {
        lock();
      }
    });
  }

  @override
  void didUpdateWidget(Workbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shutdown != widget.shutdown) {
      oldWidget.shutdown?.detach(_shutdownResources);
      widget.shutdown?.attach(_shutdownResources);
    }
  }

  Future<void> _shutdownResources() => _shutdownFuture ??= mcp.close();

  Future<void> reportRecovery() async {
    if (!Platform.isAndroid || _recoveryReported || locked || !mounted) return;
    try {
      final status = await AndroidDocuments.recoveryStatus();
      if (!mounted || locked) return;
      _recoveryReported = true;
      final recovered = status['recovered'] ?? 0;
      final uncertain = status['uncertain'] ?? 0;
      final pending = status['pending'] ?? 0;
      if (recovered + uncertain + pending == 0) return;
      final l10n = context.l10n;
      final message = [
        l10n.workspaceRecoveryCleaned(recovered),
        if (uncertain > 0) l10n.workspaceRecoveryUncertain(uncertain),
        if (pending > 0) l10n.workspaceRecoveryPending(pending),
      ].join(' ');
      ScaffoldMessenger.of(context).showMaterialBanner(
        MaterialBanner(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () =>
                  ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
              child: Text(l10n.workspaceDismiss),
            ),
          ],
        ),
      );
    } catch (_) {
      /* Native provider errors stay in its journal for next startup. */
    }
  }

  static String _mcpFailureText(Object error) => switch (error) {
    FormatException() => error.message,
    StateError() => error.message.toString(),
    UnsupportedError() => error.message ?? '当前平台不支持',
    _ => '服务操作失败',
  };

  McpListenConfig? _savedMcpConfig() {
    try {
      final listen = repo.mcpListen;
      final address = listen['address'];
      final port = listen['port'];
      if (address is! String || port is! int) return null;
      return McpServer.validateListen(
        address: address,
        port: port,
        allowedHosts: (listen['allowedHosts'] as List? ?? const [])
            .whereType<String>()
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }

  void _evaluateMcpAutoStart() {
    if (Platform.isAndroid || !repo.mcpAutoStart) return;
    final config = _savedMcpConfig();
    if (config == null) {
      _mcpAutoStartMessage = 'MCP 自启配置无效，已跳过自动启动；请在设置中重新保存。';
      return;
    }
    if (!config.isLoopback) {
      _mcpAutoStartMessage = '已保存的 MCP 监听地址不是回环地址，已跳过自动启动；请在设置中确认后手动启动。';
      return;
    }
    if (mcp.running) return;
    if (repo.mcpLocked) {
      _pendingMcpAutoStart = true;
      return;
    }
    _mcpAutoStartTask = _startMcpAuto(config);
  }

  Future<void> _startMcpAuto(McpListenConfig config) async {
    final authority = repo.mcpEpoch;
    try {
      repo.checkMcpAuthority(authority);
      if (mcp.running) return;
      await mcp.start(
        port: config.port,
        address: config.bind.address,
        allowedHosts: config.allowedHosts,
      );
      if (mounted) setState(() => _mcpAutoStartMessage = null);
    } catch (error) {
      if (mounted && repo.mcpAutoStart && repo.mcpEpoch != authority) {
        _evaluateMcpAutoStart();
        return;
      }
      if (mounted) {
        setState(
          () => _mcpAutoStartMessage = 'MCP 自动启动失败：${_mcpFailureText(error)}',
        );
      }
    }
  }

  void _consumePendingMcpAutoStart() {
    if (!_pendingMcpAutoStart) return;
    _pendingMcpAutoStart = false;
    _evaluateMcpAutoStart();
  }

  @override
  void dispose() {
    widget.shutdown?.detach(_shutdownResources);
    _authGeneration++;
    idleTimer?.cancel();
    for (final entry in _autoReconnectListeners.entries) {
      entry.key.terminal?.removeListener(entry.value);
    }
    for (final timer in _autoReconnectTimers.values) {
      timer.cancel();
    }
    _autoReconnectListeners.clear();
    _autoReconnectTimers.clear();
    _autoReconnectAttempts.clear();
    repo.revision.removeListener(reconcileProbes);
    for (final probe in _probes.values) {
      probe.dispose();
    }
    PlatformLock.stop();
    unawaited(_shutdownResources());
    _activityFocus.dispose();
    for (final tab in tabs) {
      tab.paneFocus.dispose();
    }
    _sessionEntry.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      for (final entry in _probes.entries) {
        if (entry.value.running) {
          _resumeProbes.add(entry.key);
          entry.value.pause(appStrings.workspaceProbePausedHidden);
        }
      }
    } else if (state == AppLifecycleState.resumed && !repo.locked) {
      for (final id in _resumeProbes) {
        unawaited(_probes[id]?.retry());
      }
      _resumeProbes.clear();
    }
    if (Platform.isAndroid &&
        state == AppLifecycleState.paused &&
        !PlatformFiles.active &&
        repo.masterPassword != null) {
      lock();
    }
  }

  void lock({bool manual = true, bool osEvent = false}) {
    if (manual && repo.masterPassword == null) return;
    manualLock = manual;
    _authGeneration++;
    _osLockObserved = osEvent;
    _osLockCycleObserved = false;
    repo.setLockState(true, system: osEvent && !manual);
    _resumeProbes.clear();
    for (final timer in _autoReconnectTimers.values) {
      timer.cancel();
    }
    _autoReconnectTimers.clear();
    _autoReconnectAttempts.clear();
    for (final probe in _probes.values) {
      probe.pause(appStrings.workspaceProbePausedLocked);
    }
    _settingsKey.currentState?.invalidate();
    _removeSettings();
    Navigator.of(context).popUntil((route) => route.isFirst);
    for (final tab in tabs) {
      tab.terminal?.setLocked(
        true,
        preserveSession: tab.agent && !repo.mcpLocked,
      );
      tab.files?.setLocked(true);
      tab.desktop?.setLocked(true);
    }
    if (mounted) setState(() => locked = true);
  }

  bool _authIsCurrent({
    required int epoch,
    required int generation,
    required int attempt,
    required Map<String, String>? verifier,
  }) =>
      mounted &&
      locked &&
      repo.locked &&
      !osLocked &&
      repo.epoch == epoch &&
      _authGeneration == generation &&
      _authAttempt == attempt &&
      identical(repo.masterPassword, verifier);

  Future<void> unlock(String password) async {
    final verifier = repo.masterPassword;
    final epoch = repo.epoch;
    final generation = _authGeneration;
    final attempt = ++_authAttempt;
    final verify = widget.verifyPassword ?? MasterPassword.verify;
    final verified = verifier != null && await verify(password, verifier);
    // Check the attempt context before interpreting any verification result.
    // A relock, dispose, verifier change or OS lock owns the newer context and
    // must neither resume nor display this attempt's outcome.
    if (!_authIsCurrent(
      epoch: epoch,
      generation: generation,
      attempt: attempt,
      verifier: verifier,
    )) {
      throw _AuthAttemptStale();
    }
    if (!verified) {
      throw StateError(appStrings.workspaceMasterPasswordIncorrect);
    }
    resumeUnlocked();
  }

  void resumeUnlocked() {
    manualLock = false;
    _osLockObserved = false;
    _osLockCycleObserved = false;
    repo.setLockState(false);
    for (final tab in tabs) {
      tab.terminal?.setLocked(false);
      tab.files?.setLocked(false);
      tab.desktop?.setLocked(false);
    }
    for (final probe in _probes.values) {
      probe.dispose();
    }
    _probes.clear();
    _probeSignatures.clear();
    reconcileProbes();
    lastActivity = DateTime.now();
    if (mounted) setState(() => locked = false);
    _consumePendingMcpAutoStart();
    unawaited(reportRecovery());
  }

  Future<void> importHosts() async {
    final authority = repo.epoch;
    final imported = await showDialog<bool>(
      context: context,
      builder: (_) => ImportDialog(repository: repo),
    );
    if (imported == true &&
        mounted &&
        !repo.locked &&
        repo.epoch == authority) {
      reconcileProbes();
      setState(() {});
    }
  }

  final _settingsKey = GlobalKey<SettingsPageState>();
  bool settingsOpen = false, settingsSelected = false;
  bool _closingSettings = false;
  bool _settingsOpenDetail = false;
  SettingsSection lastSettingsSection = SettingsSection.appearance;

  void mcpSettings() {
    lastSettingsSection = SettingsSection.mcp;
    settings(detail: true);
  }

  void settings({bool detail = false}) {
    if (repo.locked) return;
    _pendingSplit = null;
    FocusManager.instance.primaryFocus?.unfocus();
    _settingsOpenDetail = detail;
    setState(() {
      settingsOpen = true;
      settingsSelected = true;
      _sessionEntry.value = 1;
    });
    closeDrawerIfNarrow();
  }

  void _removeSettings() {
    settingsOpen = false;
    settingsSelected = false;
  }

  Future<void> closeSettings() async {
    if (_closingSettings || !settingsOpen) return;
    _closingSettings = true;
    final page = _settingsKey.currentState;
    try {
      if (await (page?.requestClose() ?? Future.value(true)) &&
          mounted &&
          settingsOpen &&
          identical(page, _settingsKey.currentState)) {
        setState(_removeSettings);
        final tab = currentTab;
        if (tab != null) requestPaneFocus(tab);
      }
    } finally {
      _closingSettings = false;
    }
  }

  void settingsChanged() {
    for (final tab in tabs) {
      tab.terminal?.configureHighlight(repo);
      _scheduleAutoReconnect(tab);
    }
    if (mounted) setState(() {});
  }

  final _activityFocus = FocusNode();
  final tabs = <_Tab>[];
  final workspaces = <SessionWorkspace<_Tab>>[];
  SessionWorkspace<_Tab>? _workspace;
  final _closingTabs = <_Tab>{};
  final _reconnectingTabs = <_Tab>{};
  final _autoReconnectListeners = <_Tab, VoidCallback>{};
  final _autoReconnectTimers = <_Tab, Timer>{};
  final _autoReconnectAttempts = <_Tab, int>{};
  static const _autoReconnectPolicy = AutoReconnectPolicy();

  /// Workspaces whose server inspector is open. Closed by default so a plain
  /// terminal keeps the full width, matching the Termius terminal surface.
  final _serverInspectors = <String>{};
  bool _quickSwitchOpen = false;
  int get active => _workspace == null ? 0 : tabs.indexOf(_workspace!.first);
  int? get split {
    final second = _workspace?.second;
    return second == null ? null : tabs.indexOf(second);
  }

  _Tab? _focusedPane;
  int _localSequence = 0;
  Axis get splitAxis => _workspace?.axis ?? Axis.horizontal;
  set splitAxis(Axis value) {
    _workspace?.axis = value;
  }

  Repository get repo => widget.repository;

  SessionWorkspace<_Tab>? workspaceFor(_Tab tab) =>
      workspaces.where((group) => group.contains(tab)).firstOrNull;

  _Tab? get currentTab {
    if (tabs.isEmpty) return null;
    final focused = _focusedPane == null ? -1 : tabs.indexOf(_focusedPane!);
    if (focused >= 0 && (_workspace?.contains(_focusedPane!) == true)) {
      return _focusedPane;
    }
    return tabs[active.clamp(0, tabs.length - 1)];
  }

  bool get _libraryVisible =>
      !locked && !repo.locked && !settingsSelected && view == _View.library;

  bool get _sessionsVisible =>
      !locked &&
      !repo.locked &&
      !settingsSelected &&
      view == _View.session &&
      _workspace != null;

  void focusPane(_Tab tab) {
    if (!_sessionsVisible || ModalRoute.of(context)?.isCurrent != true) return;
    final index = tabs.indexOf(tab);
    if (index < 0 || (_workspace?.contains(tab) != true)) return;
    if (_focusedPane != tab) {
      setState(() {
        _focusedPane = tab;
        _workspace?.focus(tab);
      });
    }
  }

  void toggleServerInspector(_Tab tab) {
    final group = workspaceFor(tab);
    if (group == null || group.divided) return;
    setState(() {
      if (!_serverInspectors.remove(group.id)) {
        _serverInspectors.add(group.id);
      }
    });
    // Unmounting the panel gives the pane its width back; either way keyboard
    // input belongs to the terminal that owns the toolbar.
    focusPane(tab);
    requestPaneFocus(tab);
  }

  void requestPaneFocus(_Tab tab) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_sessionsVisible ||
          currentTab != tab ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (tab.terminal != null) {
        tab.terminalPane.currentState?.focusInput();
      } else {
        tab.paneFocus.requestFocus();
      }
    });
  }

  void toggleSplit() {
    final current = currentTab;
    final group = _workspace;
    if (current == null || group == null) return;
    if (group.divided) {
      separateWorkspace(group);
      return;
    }
    final candidate = workspaces
        .where((other) => other != group && !other.divided)
        .firstOrNull;
    if (candidate != null) mergeWorkspace(candidate.first);
  }

  void mergeWorkspace(_Tab other) {
    final group = _workspace, source = workspaceFor(other);
    if (repo.locked ||
        group == null ||
        source == null ||
        identical(group, source) ||
        source.divided) {
      return;
    }
    setState(() {
      group.attach(other);
      workspaces.remove(source);
      _serverInspectors.remove(source.id);
      _focusedPane = group.focused;
    });
    requestPaneFocus(group.focused);
  }

  void separateWorkspace(SessionWorkspace<_Tab> group) {
    if (!group.divided) return;
    final focused = group.focused;
    setState(() {
      final detached = group.panes.length == 2 ? group.second! : group.focused;
      group.remove(detached);
      final next = SessionWorkspace(Host.newId(), detached);
      workspaces.insert(workspaces.indexOf(group) + 1, next);
      _workspace = identical(focused, detached) ? next : group;
      _focusedPane = focused;
    });
    requestPaneFocus(focused);
  }

  Future<void> chooseSplit({bool add = false}) async {
    final group = _workspace;
    if (group == null || repo.locked) return;
    if (group.divided && !add) {
      separateWorkspace(group);
      return;
    }
    final l10n = context.l10n;
    final authority = repo.epoch;
    final candidates = workspaces
        .where((g) => g != group && !g.divided)
        .toList();
    final selection = await showDialog<_Tab>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.workspaceSplitChoose),
        children: [
          for (final candidate in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, candidate.first),
              child: Text(candidate.first.title),
            ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(context);
              if (!mounted ||
                  repo.locked ||
                  repo.epoch != authority ||
                  !workspaces.contains(group)) {
                return;
              }
              openLibrary(LibrarySection.hosts);
              _pendingSplit = group;
            },
            child: Text(l10n.workspaceSplitFromHosts),
          ),
        ],
      ),
    );
    if (selection != null &&
        mounted &&
        repo.epoch == authority &&
        !repo.locked &&
        identical(group, _workspace)) {
      mergeWorkspace(selection);
    }
  }

  SessionWorkspace<_Tab>? _pendingSplit;

  void selectTab(_Tab tab) {
    final index = tabs.indexOf(tab);
    if (index < 0 || repo.locked) return;
    setState(() {
      _sessionEntry.value = 1;
      _workspace = workspaceFor(tab);
      _workspace?.focus(tab);
      _focusedPane = tab;
      settingsSelected = false;
      view = _View.session;
    });
    requestPaneFocus(tab);
  }

  int get _currentTabIndex {
    if (settingsSelected) return _tabCount - 1;
    if (view != _View.session) return 0;
    final index = _workspace == null ? -1 : workspaces.indexOf(_workspace!);
    return index < 0 ? 0 : 1 + index;
  }

  int get _tabCount => 1 + workspaces.length + (settingsOpen ? 1 : 0);

  void cycleTabs(int delta) {
    final count = _tabCount;
    if (count <= 0) return;
    final next = ((_currentTabIndex + delta) % count + count) % count;
    if (next == 0) {
      openLibrary(section);
    } else if (next < 1 + workspaces.length) {
      selectTab(workspaces[next - 1].focused);
    } else {
      settings();
    }
  }

  Future<void> navigateBack() async {
    if (_scaffoldKey.currentState?.isDrawerOpen == true) {
      Navigator.pop(context);
      return;
    }
    if (settingsSelected) {
      if (_settingsKey.currentState?.backCategory() != true) {
        await closeSettings();
      }
      return;
    }
    if (view == _View.fleet && (wall || fleetHost != null)) {
      showFleet();
      return;
    }
    if (view == _View.library) {
      await _libraryKey.currentState?.back();
      return;
    }
    openLibrary(section);
  }

  KeyEventResult workspaceKey(KeyEvent event) {
    if (repo.locked || ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    final result = dispatchShortcuts(
      owner: repo.appearance,
      appearance: repo.appearance.value,
      l10n: context.l10n,
      event: event,
      actions: {
        'workspace-quick-switch-global': () => unawaited(quickSwitch()),
        if (!_sessionsVisible)
          'workspace-quick-switch': () => unawaited(quickSwitch()),
        'workspace-tabs': () => cycleTabs(-1),
        'workspace-tabs-next': () => cycleTabs(1),
      },
    );
    if (result != KeyEventResult.ignored) return result;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        !_sessionsVisible) {
      unawaited(navigateBack());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String _quickSwitchKeywords(_Tab tab, AppLocalizations l10n) {
    if (tab.localShell) {
      return '${l10n.workspaceLocalTerminal} ${l10n.workspaceNewLocalSession}';
    }
    // Preserve the original scope: only a plain terminal session contributes
    // host keywords. SFTP and desktop tabs keep an empty keyword set.
    final host = tab.terminal?.host;
    return host == null ? '' : hostSearchText(host);
  }

  Future<void> quickSwitch() async {
    if (_quickSwitchOpen || repo.locked) return;
    final l10n = context.l10n;
    final authority = repo.epoch;
    _quickSwitchOpen = true;
    closeDrawerIfNarrow();
    try {
      final item = await showDialog<QuickSwitchItem>(
        context: context,
        builder: (_) => QuickSwitchDialog(
          items: [
            for (final tab in tabs)
              QuickSwitchItem(
                title: tab.title,
                group: l10n.workspaceSwitchSessions,
                subtitle: l10n.workspaceQuickSwitchSession(tab.status),
                keywords: _quickSwitchKeywords(tab, l10n),
                icon: tab.files != null
                    ? Icons.folder_outlined
                    : tab.desktop != null
                    ? Icons.desktop_windows_outlined
                    : Icons.terminal,
                onActivate: () => selectTab(tab),
              ),
            for (final host in repo.hosts)
              QuickSwitchItem(
                title: host.label,
                group: l10n.workspaceSavedHosts,
                subtitle:
                    '${l10n.workspaceNewConnection} · ${host.username}@${host.address}:${host.port}',
                keywords: hostSearchText(host),
                icon: Icons.dns_outlined,
                onActivate: () {
                  if (repo.hosts.contains(host)) unawaited(terminal(host));
                },
              ),
            for (final value in LibrarySection.values)
              QuickSwitchItem(
                title: value.label(context),
                group: l10n.workspaceSwitchNavigation,
                subtitle: l10n.workspaceLibraryTab,
                icon: value.icon,
                onActivate: () => openLibrary(value),
              ),
            QuickSwitchItem(
              title: l10n.workspaceSftpTitle,
              group: l10n.workspaceSwitchActions,
              subtitle: l10n.workspaceSftpChooseHost,
              icon: Icons.folder_outlined,
              onActivate: () => unawaited(chooseFilesHost()),
            ),
            QuickSwitchItem(
              title: l10n.workspaceNewHost,
              group: l10n.workspaceSwitchActions,
              subtitle: l10n.workspaceNewConnectionDraftNote,
              icon: Icons.add,
              onActivate: () => unawaited(edit()),
            ),
            if (!Platform.isAndroid)
              QuickSwitchItem(
                title: l10n.workspaceLocalTerminal,
                group: l10n.workspaceSwitchActions,
                subtitle: l10n.workspaceNewLocalSession,
                icon: Icons.add,
                onActivate: local,
              ),
            if (!Platform.isAndroid)
              QuickSwitchItem(
                title: l10n.workspaceSerial,
                group: l10n.workspaceSwitchActions,
                subtitle: l10n.workspaceNewConnection,
                icon: Icons.usb,
                onActivate: () => unawaited(serial()),
              ),
            QuickSwitchItem(
              title: l10n.workspaceSettings,
              group: l10n.workspaceSwitchActions,
              subtitle: l10n.workspaceSettingsSubtitle,
              icon: Icons.settings_outlined,
              onActivate: settings,
            ),
          ],
        ),
      );
      if (item != null && mounted && !repo.locked && repo.epoch == authority) {
        item.onActivate();
      }
    } finally {
      _quickSwitchOpen = false;
    }
  }

  void observeSuccess(_Tab tab) {
    final host = tab.terminal?.host ?? tab.files?.host ?? tab.desktop?.host;
    if (host == null || tab.agent) return;
    final authority = repo.epoch;
    var recorded = false;
    void changed() {
      if (recorded ||
          !tab.connected ||
          repo.locked ||
          authority != repo.epoch) {
        return;
      }
      recorded = true;
      unawaited(
        repo
            .recordConnection(
              host.id,
              tab.files != null ? 'files' : 'terminal',
              authority: authority,
            )
            .then(
              (_) {
                if (mounted) setState(() {});
              },
              onError: (Object _) {
                if (mounted && !repo.locked) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(context.l10n.workspaceRecentRecordFailed),
                    ),
                  );
                }
              },
            ),
      );
    }

    tab.listenable.addListener(changed);
    changed();
  }

  Future<void> removeRecent(String? id) async {
    try {
      await repo.removeRecent(id);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.workspaceHistoryUnchanged)),
        );
      }
    }
  }

  void openTab(_Tab tab, {_Tab? replacing}) {
    observeSuccess(tab);
    if (replacing != null && tabs.contains(replacing)) {
      final group = workspaceFor(replacing)!;
      setState(() {
        tabs[tabs.indexOf(replacing)] = tab;
        group.replace(replacing, tab);
        group.focus(tab);
        _workspace = group;
        _focusedPane = tab;
      });
      unawaited(replacing.close());
      replacing.paneFocus.dispose();
      requestPaneFocus(tab);
      _watchAutoReconnect(tab);
      return;
    }
    setState(() {
      settingsSelected = false;
      view = _View.session;
      tabs.add(tab);
      final pending = _pendingSplit;
      _pendingSplit = null;
      if (pending != null && workspaces.contains(pending)) {
        pending.attach(tab);
        pending.focus(tab);
        _workspace = pending;
      } else {
        _workspace = SessionWorkspace(Host.newId(), tab);
        workspaces.add(_workspace!);
      }
      _focusedPane = tab;
    });
    requestPaneFocus(tab);
    _watchAutoReconnect(tab);
    closeDrawerIfNarrow();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sessionEntry.value = 1;
    } else {
      _sessionEntry.forward(from: 0);
    }
  }

  void openLibrary(LibrarySection value) {
    setState(() {
      if (value != LibrarySection.hosts) _pendingSplit = null;
      view = _View.library;
      section = value;
      settingsSelected = false;
    });
    closeDrawerIfNarrow();
  }

  void newConnection(_NewConnectionAction action) {
    if (repo.locked) return;
    _pendingSplit = null;
    switch (action) {
      case _NewConnectionAction.target:
        unawaited(_newConnectionTarget());
        break;
      case _NewConnectionAction.local:
        local();
        break;
      case _NewConnectionAction.serial:
        unawaited(serial());
        break;
      case _NewConnectionAction.quickSwitch:
        unawaited(quickSwitch());
        break;
    }
  }

  Future<void> _newConnectionTarget() async {
    final target = await showDialog<HostTarget>(
      context: context,
      builder: (_) => const _NewConnectionDialog(),
    );
    if (target != null && mounted && !repo.locked) await openTarget(target);
  }

  /// Explicit target input opens one unsaved draft and never writes or
  /// connects by itself.
  Future<void> openTarget(HostTarget target) async {
    if (repo.locked) return;
    openLibrary(LibrarySection.hosts);
    await _libraryKey.currentState?.edit(
      null,
      false,
      HostDraft(
        name: target.address,
        address: target.address,
        username: target.username,
        port: target.port,
      ),
    );
  }

  Future<void> edit([Host? host, bool duplicate = false]) async {
    if (repo.locked) return;
    openLibrary(LibrarySection.hosts);
    await _libraryKey.currentState?.edit(host, duplicate);
  }

  Future<void> highlightHost(Host host) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => HighlightDialog(repository: repo, hostId: host.id),
    );
    if (!mounted) return;
    for (final tab in tabs) {
      tab.terminal?.configureHighlight(repo);
    }
  }

  Future<void> terminal(Host host, {_Tab? replacing}) async {
    if (repo.locked) return;
    if (host.protocol == Protocol.vnc || host.protocol == Protocol.rdp) {
      final authority = repo.epoch;
      if (host.protocol == Protocol.vnc &&
          host.jumpIds.isEmpty &&
          !await confirmDialog(
            context,
            context.l10n.workspaceVncConfirmTitle,
            context.l10n.workspaceVncConfirmBody,
          )) {
        return;
      }
      if (!mounted || repo.locked || repo.epoch != authority) return;
      final session = host.protocol == Protocol.rdp
          ? RdpSession(
              host,
              verifyCertificate: (details) => confirmDialog(
                context,
                context.l10n.workspaceRdpCertTitle,
                context.l10n.workspaceRdpCertBody(details),
              ),
            )
          : VncSession(host);
      openTab(_Tab.desktop(session), replacing: replacing);
      await session.open(
        repo,
        (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
        (r) => authDialog(context, r),
      );
      return;
    }
    final session = TerminalSession(host.label, host: host);
    session.configureHighlight(repo);
    openTab(_Tab.terminal(session), replacing: replacing);
    startTerminal(session);
  }

  void startTerminal(TerminalSession session) {
    final host = session.host!;
    if (host.protocol == Protocol.telnet) {
      unawaited(session.openTelnet());
    } else if (host.protocol == Protocol.mosh) {
      unawaited(
        session.openMosh(
          repo,
          (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
          (request) => authDialog(context, request),
        ),
      );
    } else {
      unawaited(
        session.openSsh(
          repo,
          (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
          (request) => authDialog(context, request),
        ),
      );
    }
  }

  Future<TerminalSession?> connectForwardingHost(Host host) async {
    if (repo.locked || host.protocol != Protocol.ssh) return null;
    final existing = tabs
        .map((tab) => tab.terminal)
        .whereType<TerminalSession>()
        .where(
          (session) =>
              !session.closed &&
              session.connected &&
              session.ssh != null &&
              jsonEncode(session.host?.toJson()) == jsonEncode(host.toJson()),
        )
        .firstOrNull;
    if (existing != null) return existing;
    final authority = repo.epoch;
    final session = TerminalSession(host.label, host: host);
    session.configureHighlight(repo);
    openTab(_Tab.terminal(session));
    openLibrary(LibrarySection.tunnels);
    await session.openSsh(
      repo,
      (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
      (request) => authDialog(context, request),
    );
    if (!mounted ||
        repo.locked ||
        repo.epoch != authority ||
        session.closed ||
        !session.connected) {
      return null;
    }
    return session;
  }

  bool _autoReconnectEligible(_Tab tab) {
    final session = tab.terminal;
    final protocol = session?.host?.protocol;
    return session != null &&
        !tab.agent &&
        (protocol == Protocol.ssh || protocol == Protocol.mosh);
  }

  void _watchAutoReconnect(_Tab tab, {int attempts = 0}) {
    if (!_autoReconnectEligible(tab) ||
        _autoReconnectListeners.containsKey(tab)) {
      return;
    }
    final session = tab.terminal!;
    void changed() => _scheduleAutoReconnect(tab);
    _autoReconnectAttempts[tab] = attempts;
    _autoReconnectListeners[tab] = changed;
    session.addListener(changed);
    _scheduleAutoReconnect(tab);
  }

  void _unwatchAutoReconnect(_Tab tab, {bool clearAttempts = true}) {
    final listener = _autoReconnectListeners.remove(tab);
    if (listener != null) tab.terminal?.removeListener(listener);
    _autoReconnectTimers.remove(tab)?.cancel();
    if (clearAttempts) _autoReconnectAttempts.remove(tab);
  }

  void _scheduleAutoReconnect(_Tab tab) {
    final session = tab.terminal;
    if (session == null || !_autoReconnectEligible(tab)) return;
    if (repo.locked ||
        !repo.appearance.value.autoReconnect ||
        session.closed ||
        !session.everConnected ||
        !tabs.contains(tab) ||
        _closingTabs.contains(tab) ||
        session.connected ||
        session.phase == TerminalConnectionPhase.connecting ||
        _reconnectingTabs.contains(tab)) {
      _autoReconnectTimers.remove(tab)?.cancel();
      if (session.connected) _autoReconnectAttempts[tab] = 0;
      return;
    }
    if (_autoReconnectTimers.containsKey(tab)) return;
    final attempt = _autoReconnectAttempts[tab] ?? 0;
    final delay = _autoReconnectPolicy.delayFor(attempt);
    if (delay == null) return;
    _autoReconnectTimers[tab] = Timer(delay, () {
      _autoReconnectTimers.remove(tab);
      final current = tab.terminal;
      if (!mounted ||
          repo.locked ||
          !repo.appearance.value.autoReconnect ||
          current == null ||
          current.closed ||
          !current.everConnected ||
          !tabs.contains(tab) ||
          _closingTabs.contains(tab) ||
          current.connected ||
          current.phase == TerminalConnectionPhase.connecting ||
          _reconnectingTabs.contains(tab)) {
        return;
      }
      _autoReconnectAttempts[tab] = attempt + 1;
      unawaited(reconnect(tab, automatic: true));
    });
  }

  Future<void> reconnect(_Tab tab, {bool automatic = false}) async {
    final previous = tab.terminal;
    if (repo.locked ||
        previous == null ||
        previous.host == null ||
        previous.closed ||
        previous.connected ||
        previous.phase == TerminalConnectionPhase.connecting ||
        _closingTabs.contains(tab) ||
        !_reconnectingTabs.add(tab)) {
      return;
    }
    final authority = repo.epoch;
    final attempts = automatic ? (_autoReconnectAttempts[tab] ?? 0) : 0;
    _unwatchAutoReconnect(tab, clearAttempts: false);
    setState(() {});
    try {
      await previous.close();
      if (!mounted ||
          repo.locked ||
          repo.epoch != authority ||
          _closingTabs.contains(tab) ||
          !tabs.contains(tab)) {
        return;
      }
      final host =
          repo.hosts.where((h) => h.id == previous.host!.id).firstOrNull ??
          previous.host!;
      // A changed protocol may need desktop confirmation; it cannot silently
      // reuse a terminal slot or bypass that protocol's connection dialog.
      if (host.protocol != previous.host!.protocol) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.workspaceProtocolChangedReopen)),
        );
        return;
      }
      final session = TerminalSession(host.label, host: host);
      // Copy plain output into a fresh emulator as well as a fresh transport.
      // An interrupted vim/mouse/bracketed-paste mode must not leak into SSH.
      final oldTerminal = previous.terminal;
      final history = oldTerminal.buffer.getText(
        BufferRangeLine(
          const CellOffset(0, 0),
          CellOffset(oldTerminal.viewWidth, oldTerminal.buffer.height - 1),
        ),
      );
      session.terminal.resize(oldTerminal.viewWidth, oldTerminal.viewHeight);
      session.terminal.write(
        history.replaceFirst(RegExp(r'\n+$'), '').replaceAll('\n', '\r\n'),
      );
      session.terminal.write(
        '\r\n\x1b[0m── ${context.l10n.workspaceReconnect} ──\r\n',
      );
      session.configureHighlight(repo);
      session.everConnected = previous.everConnected;
      final replacement = _Tab.terminal(session);
      observeSuccess(replacement);
      final wasFocused = currentTab == tab;
      setState(() {
        tabs[tabs.indexOf(tab)] = replacement;
        workspaceFor(tab)?.replace(tab, replacement);
        if (wasFocused) _focusedPane = replacement;
      });
      tab.paneFocus.dispose();
      if (wasFocused) requestPaneFocus(replacement);
      _watchAutoReconnect(replacement, attempts: attempts);
      startTerminal(session);
    } finally {
      _reconnectingTabs.remove(tab);
      _autoReconnectAttempts.remove(tab);
      if (mounted) setState(() {});
    }
  }

  void files(Host host, {_Tab? replacing}) {
    if (repo.locked) return;
    if (host.protocol != Protocol.ssh && host.protocol != Protocol.mosh) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.workspaceFilesNeedSsh)),
      );
      return;
    }
    final session = SftpSession(host);
    openTab(_Tab.files(session), replacing: replacing);
    unawaited(
      session.open(
        repo,
        (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
        (request) => authDialog(context, request),
      ),
    );
  }

  bool _filesPickerOpen = false;

  Future<void> chooseFilesHost() async {
    if (_filesPickerOpen || repo.locked) return;
    _filesPickerOpen = true;
    final authority = repo.epoch;
    final l10n = context.l10n;
    try {
      final hosts =
          repo.hosts
              .where(
                (host) =>
                    host.protocol == Protocol.ssh ||
                    host.protocol == Protocol.mosh,
              )
              .toList()
            ..sort(
              (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
            );
      final item = await showDialog<QuickSwitchItem>(
        context: context,
        builder: (_) => QuickSwitchDialog(
          title: l10n.workspaceSftpChooseHost,
          searchHint: l10n.workspaceSearchHostsHint,
          items: [
            for (final tab in tabs.where((tab) => tab.files != null))
              QuickSwitchItem(
                title: tab.title,
                group: l10n.workspaceSwitchSessions,
                subtitle: tab.status,
                icon: Icons.folder_outlined,
                keywords: hostSearchText(tab.files!.host),
                onActivate: () {
                  if (tabs.contains(tab)) selectTab(tab);
                },
              ),
            for (final host in hosts)
              QuickSwitchItem(
                title: host.label,
                group: l10n.workspaceSavedHosts,
                subtitle: '${host.username}@${host.address}:${host.port}',
                keywords: hostSearchText(host),
                icon: Icons.dns_outlined,
                onActivate: () {
                  if (repo.hosts.contains(host)) files(host);
                },
              ),
            if (hosts.isEmpty)
              QuickSwitchItem(
                title: l10n.workspaceNewHost,
                subtitle: l10n.workspaceFilesNeedSsh,
                icon: Icons.add,
                onActivate: () => unawaited(edit()),
              ),
          ],
        ),
      );
      if (item != null && mounted && !repo.locked && repo.epoch == authority) {
        item.onActivate();
      }
    } finally {
      _filesPickerOpen = false;
    }
  }

  Future<void> reconnectFiles(_Tab tab) async {
    final session = tab.files;
    if (session == null ||
        repo.locked ||
        session.connecting ||
        _closingTabs.contains(tab) ||
        !tabs.contains(tab)) {
      return;
    }
    await session.open(
      repo,
      (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
      (request) => authDialog(context, request),
    );
  }

  void local({_Tab? replacing}) {
    final label = localSessionTitle(
      context.l10n.workspaceLocalTerminal,
      ++_localSequence,
    );
    final session = TerminalSession(label);
    session.configureHighlight(repo);
    openTab(_Tab.terminal(session, localShell: true), replacing: replacing);
    unawaited(session.openLocal());
  }

  Future<void> serial() async {
    final authority = repo.epoch;
    final settings = await showDialog<SerialSettings>(
      context: context,
      builder: (_) => SerialDialog(repository: repo),
    );
    if (settings == null ||
        !mounted ||
        repo.locked ||
        repo.epoch != authority) {
      return;
    }
    final session = TerminalSession(settings.path);
    session.configureHighlight(repo);
    openTab(_Tab.terminal(session));
    await session.openSerial(
      settings.path,
      baud: settings.baud,
      bits: settings.bits,
      stopBits: settings.stopBits,
      parity: settings.parity,
      flow: settings.flow,
    );
  }

  Future<void> close(int index) async {
    if (index < 0 || index >= tabs.length) return;
    final tab = tabs[index];
    if (!_closingTabs.add(tab)) return;
    _unwatchAutoReconnect(tab);
    try {
      await tab.close();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.workspaceCloseFailed)),
        );
      }
      _closingTabs.remove(tab);
      _watchAutoReconnect(tab);
      return;
    }
    if (!mounted) return;
    final focused = currentTab;
    setState(() {
      final group = workspaceFor(tab);
      final removedIndex = group == null ? 0 : workspaces.indexOf(group);
      tabs.remove(tab);
      if (group != null) {
        if (group.divided) {
          group.remove(tab);
        } else {
          workspaces.remove(group);
          _serverInspectors.remove(group.id);
          if (identical(_workspace, group)) {
            _workspace = workspaces.isEmpty
                ? null
                : workspaces[removedIndex.clamp(0, workspaces.length - 1)];
          }
        }
      }
      _focusedPane = _workspace?.focused;
      if (tabs.isEmpty && view == _View.session) view = _View.library;
      _closingTabs.remove(tab);
    });
    if (focused == tab && currentTab != null) requestPaneFocus(currentTab!);
    tab.paneFocus.dispose();
  }

  Future<void> closeWorkspace(SessionWorkspace<_Tab> group) async {
    final authority = repo.epoch;
    final members = group.panes;
    final l10n = context.l10n;
    if (members.length > 1 &&
        members.any((tab) => tab.connected) &&
        !await confirmDialog(
          context,
          l10n.workspaceCloseSplitTitle,
          l10n.workspaceCloseSplitBody(
            members.map((tab) => tab.title).join(' · '),
          ),
        )) {
      return;
    }
    if (!mounted || repo.locked || repo.epoch != authority) return;
    for (final tab in members) {
      if (!mounted || repo.locked || repo.epoch != authority) return;
      await close(tabs.indexOf(tab));
    }
  }

  void closeDrawerIfNarrow() {
    if (MediaQuery.sizeOf(context).width < 760) {
      _scaffoldKey.currentState?.closeDrawer();
    }
  }

  Widget hostMenu(Host host) {
    final l10n = context.l10n;
    return PopupMenuButton<String>(
      tooltip: l10n.workspaceHostActions,
      onSelected: (v) async {
        if (v == 'ssh') terminal(host);
        if (v == 'sftp') files(host);
        if (v == 'edit') await edit(host);
        if (v == 'duplicate') await edit(host, true);
        if (v == 'highlight') await highlightHost(host);
        if (v == 'delete' &&
            mounted &&
            await confirmDialog(
              context,
              l10n.workspaceDeleteHostTitle,
              l10n.workspaceDeleteHostBody(host.label),
            )) {
          if (repo.hosts.any((h) => h.jumpIds.contains(host.id))) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.workspaceJumpHostInUse)),
              );
            }
            return;
          }
          final authority = repo.epoch;
          try {
            await repo.update((draft) {
              if (draft.hosts.any((h) => h.jumpIds.contains(host.id))) {
                throw StateError(l10n.workspaceJumpHostInUse);
              }
              draft.hosts.removeWhere((h) => h.id == host.id);
              draft.credentials.remove(host.id);
              draft.hostHighlight.remove(host.id);
            }, authority: authority);
          } catch (_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.workspaceDeleteIncomplete)),
              );
            }
          }
          if (mounted) setState(() {});
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'ssh',
          child: Text(
            host.protocol == Protocol.rdp || host.protocol == Protocol.vnc
                ? l10n.workspaceConnectDesktop
                : l10n.workspaceConnectTerminal,
          ),
        ),
        if (host.protocol == Protocol.ssh || host.protocol == Protocol.mosh)
          PopupMenuItem(
            value: 'sftp',
            child: Text(l10n.workspaceOpenFileTransfer),
          ),
        PopupMenuItem(value: 'edit', child: Text(l10n.workspaceEdit)),
        PopupMenuItem(
          value: 'duplicate',
          child: Text(l10n.workspaceDuplicateConfig),
        ),
        if (host.protocol != Protocol.rdp && host.protocol != Protocol.vnc)
          PopupMenuItem(
            value: 'highlight',
            child: Text(l10n.workspaceHostHighlight),
          ),
        PopupMenuItem(value: 'delete', child: Text(l10n.workspaceDelete)),
      ],
    );
  }

  Widget workspaceActions(_Tab tab) {
    final l10n = context.l10n;
    return PopupMenuButton<String>(
      tooltip: l10n.workspaceSplitLayout,
      icon: const Icon(Icons.vertical_split_outlined),
      onSelected: (value) async {
        selectTab(tab);
        if (value == 'split') await chooseSplit();
        if (value == 'add') await chooseSplit(add: true);
        if (value == 'zoom') togglePaneZoom(tab);
        if (value == 'axis') {
          setState(
            () => splitAxis = splitAxis == Axis.horizontal
                ? Axis.vertical
                : Axis.horizontal,
          );
        }
        if (value == 'close') await close(tabs.indexOf(tab));
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'add', child: Text(l10n.workspaceAddPane)),
        if (workspaceFor(tab)?.divided == true)
          PopupMenuItem(
            value: 'zoom',
            child: Text(
              workspaceFor(tab)?.zoomed == null
                  ? l10n.workspaceZoomPane
                  : l10n.workspaceRestorePanes,
            ),
          ),
        PopupMenuItem(
          value: 'split',
          child: Text(
            workspaceFor(tab)?.divided == true
                ? l10n.workspaceSplitApart
                : l10n.workspaceSplitChoose,
          ),
        ),
        if (workspaceFor(tab)?.divided == true)
          PopupMenuItem(value: 'axis', child: Text(l10n.workspaceSplitAxis)),
        PopupMenuItem(value: 'close', child: Text(l10n.workspaceClosePane)),
      ],
    );
  }

  void togglePaneZoom(_Tab tab) {
    final group = workspaceFor(tab);
    if (group == null) return;
    setState(() {
      group.focus(tab);
      group.toggleZoom();
      _focusedPane = tab;
    });
    requestPaneFocus(tab);
  }

  Widget tabView(_Tab tab) {
    final restored = tab.restoredPane;
    if (restored != null) {
      final host = repo.hosts
          .where((h) => h.id == restored['host'])
          .firstOrNull;
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(tab.title, overflow: TextOverflow.ellipsis)),
              workspaceActions(tab),
            ],
          ),
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.l10n.workspaceLayoutDisconnected),
                  TextButton(
                    onPressed: restored['kind'] == 'local' || host != null
                        ? () {
                            if (repo.locked) return;
                            if (restored['kind'] == 'local') {
                              local(replacing: tab);
                            } else if (restored['kind'] == 'files') {
                              files(host!, replacing: tab);
                            } else {
                              unawaited(terminal(host!, replacing: tab));
                            }
                          }
                        : null,
                    child: Text(context.l10n.workspaceNewConnection),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    if (tab.desktop != null) {
      return VncView(
        key: ObjectKey(tab),
        session: tab.desktop!,
        workspaceActions: workspaceActions(tab),
      );
    }
    if (tab.files != null) {
      return SftpView(
        key: ObjectKey(tab),
        session: tab.files!,
        siblingSessions: [
          for (final t in tabs)
            if (t.files != null) t.files!,
        ],
        repository: repo,
        onReconnect: () => reconnectFiles(tab),
        workspaceActions: workspaceActions(tab),
      );
    }
    final session = tab.terminal!;
    final group = workspaceFor(tab);
    final canShowServerPanel =
        group != null &&
        !group.divided &&
        MediaQuery.sizeOf(context).width >= 760;
    final showServerPanel =
        canShowServerPanel && _serverInspectors.contains(group.id);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final l10n = context.l10n;
        final copyShortcut =
            tab.terminalPane.currentState?.copyShortcut ?? 'Ctrl+Shift+C';
        final pasteShortcut =
            tab.terminalPane.currentState?.pasteShortcut ?? 'Ctrl+Shift+V';
        final selectShortcut =
            tab.terminalPane.currentState?.selectShortcut ?? 'Ctrl+Shift+A';
        return Column(
          children: [
            Container(
              key: const Key('session-toolbar'),
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 440;
                  final tiny = constraints.maxWidth < 230;
                  return Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 8,
                        color: session.connected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            focusPane(tab);
                            requestPaneFocus(tab);
                          },
                          child: Text(
                            '${session.host == null ? l10n.workspaceLocalHost : '${session.host!.username}@${session.host!.endpoint}'} · ${session.status}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                      if (!compact && session.connected && session.ssh != null)
                        IconButton(
                          tooltip: l10n.workspaceSshTunnel,
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => TunnelDialog(session: session),
                          ),
                          icon: const Icon(Icons.route_outlined, size: 18),
                        ),
                      if (!tiny)
                        IconButton(
                          tooltip: l10n.workspaceFindTerminalShortcut,
                          onPressed: () =>
                              tab.terminalPane.currentState?.toggleSearch(),
                          icon: const Icon(Icons.search, size: 18),
                        ),
                      if (!tiny &&
                          repo.appearance.value.autocompleteMode ==
                              TerminalAutocomplete.shellHistory)
                        IconButton(
                          key: const Key('terminal-autocomplete-button'),
                          tooltip:
                              '${l10n.themeAutocomplete} · ${l10n.themeAutocompleteShortcut}',
                          onPressed: () => tab.terminalPane.currentState
                              ?.showHistorySuggestions(),
                          icon: const Icon(Icons.auto_awesome, size: 18),
                        ),
                      if (!compact &&
                          (session.host?.protocol == Protocol.ssh ||
                              session.host?.protocol == Protocol.mosh))
                        IconButton(
                          tooltip: l10n.workspaceOpenSftpTab,
                          onPressed: () => files(session.host!),
                          icon: const Icon(Icons.folder_outlined, size: 18),
                        ),
                      if (!tiny)
                        IconButton(
                          tooltip: l10n.workspaceToggleSplit,
                          onPressed: () {
                            focusPane(tab);
                            unawaited(chooseSplit());
                          },
                          icon: const Icon(
                            Icons.vertical_split_outlined,
                            size: 18,
                          ),
                        ),
                      if (canShowServerPanel)
                        IconButton(
                          key: const Key('session-server-panel-toggle'),
                          tooltip: l10n.workspaceSectionStatus,
                          isSelected: showServerPanel,
                          onPressed: () => toggleServerInspector(tab),
                          icon: const Icon(
                            Icons.monitor_heart_outlined,
                            size: 18,
                          ),
                        ),
                      PopupMenuButton<String>(
                        tooltip: l10n.workspaceSessionTools,
                        icon: const Icon(Icons.more_vert, size: 18),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'add-pane',
                            child: Text(l10n.workspaceAddPane),
                          ),
                          if (group?.divided == true)
                            PopupMenuItem(
                              value: 'zoom-pane',
                              child: Text(
                                group?.zoomed == null
                                    ? l10n.workspaceZoomPane
                                    : l10n.workspaceRestorePanes,
                              ),
                            ),
                          if (tiny)
                            PopupMenuItem(
                              value: 'split',
                              child: Text(l10n.workspaceSplit),
                            ),
                          if (_workspace?.divided == true) ...[
                            PopupMenuItem(
                              value: 'split-axis',
                              child: Text(l10n.workspaceSplitAxis),
                            ),
                            PopupMenuItem(
                              value: 'split-close-pane',
                              child: Text(l10n.workspaceCloseCurrentPane),
                            ),
                          ],
                          PopupMenuItem(
                            value: 'copy',
                            enabled:
                                tab.terminalPane.currentState?.canCopy == true,
                            child: Text(
                              l10n.workspaceCopySelectionShortcut(copyShortcut),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'paste',
                            enabled: session.connected,
                            child: Text(
                              l10n.workspacePasteShortcut(pasteShortcut),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'all',
                            child: Text(
                              l10n.workspaceSelectAllShortcut(selectShortcut),
                            ),
                          ),
                          if (tiny)
                            PopupMenuItem(
                              value: 'search',
                              child: Text(l10n.workspaceFindTerminal),
                            ),
                          const PopupMenuDivider(),
                          if (compact) ...[
                            if (session.host?.protocol == Protocol.ssh ||
                                session.host?.protocol == Protocol.mosh)
                              PopupMenuItem(
                                value: 'files',
                                child: Text(l10n.workspaceOpenSftpTab),
                              ),
                            if (session.connected && session.ssh != null)
                              PopupMenuItem(
                                value: 'tunnels',
                                child: Text(l10n.workspaceSshTunnel),
                              ),
                          ],
                          PopupMenuItem(
                            value: 'snippets',
                            child: Text(l10n.workspaceCommandSnippets),
                          ),
                          PopupMenuItem(
                            value: 'log',
                            child: Text(
                              session.log == null
                                  ? l10n.workspaceStartEncryptedLog
                                  : l10n.workspaceStopLogging,
                            ),
                          ),
                          PopupMenuItem(
                            value: 'logs',
                            child: Text(l10n.workspaceViewLocalLogs),
                          ),
                          if (session.host != null)
                            PopupMenuItem(
                              value: 'highlight',
                              child: Text(l10n.workspaceHostHighlight),
                            ),
                        ],
                        onSelected: (action) async {
                          if (action == 'add-pane') {
                            focusPane(tab);
                            await chooseSplit(add: true);
                          } else if (action == 'zoom-pane') {
                            togglePaneZoom(tab);
                          } else if (action == 'split') {
                            await chooseSplit();
                          } else if (action == 'split-axis') {
                            setState(
                              () => splitAxis = splitAxis == Axis.horizontal
                                  ? Axis.vertical
                                  : Axis.horizontal,
                            );
                          } else if (action == 'split-close-pane') {
                            await close(tabs.indexOf(tab));
                          } else if (action == 'search') {
                            tab.terminalPane.currentState?.toggleSearch();
                          } else if (action == 'copy') {
                            await tab.terminalPane.currentState
                                ?.copySelection();
                          } else if (action == 'all') {
                            tab.terminalPane.currentState?.selectAllOutput();
                          } else if (action == 'paste') {
                            await tab.terminalPane.currentState
                                ?.pasteClipboard();
                          } else if (action == 'files') {
                            files(session.host!);
                          } else if (action == 'tunnels') {
                            await showDialog<void>(
                              context: context,
                              builder: (_) => TunnelDialog(session: session),
                            );
                          } else if (action == 'snippets') {
                            await showDialog<void>(
                              context: context,
                              builder: (_) => SnippetsDialog(
                                repository: repo,
                                session: session,
                              ),
                            );
                          } else if (action == 'highlight') {
                            await highlightHost(session.host!);
                          } else if (action == 'logs') {
                            final check = await authorizeSensitiveDialog(
                              context,
                              repo,
                              SensitiveAction.logView,
                            );
                            if (check == null || !context.mounted) return;
                            check();
                            await showDialog<void>(
                              context: context,
                              builder: (_) => LogsDialog(repository: repo),
                            );
                          } else if (session.log != null) {
                            await session.stopLog();
                          } else {
                            final authority = repo.epoch;
                            final accepted = await confirmDialog(
                              context,
                              l10n.workspaceLogRecordTitle,
                              l10n.workspaceLogRecordBody(
                                repo.logPolicy.description,
                              ),
                            );
                            if (!accepted ||
                                !context.mounted ||
                                repo.locked ||
                                repo.epoch != authority) {
                              return;
                            }
                            try {
                              await session.startLog(repo);
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      l10n.workspaceLogCreateFailed,
                                    ),
                                  ),
                                );
                              }
                            }
                          }
                        },
                      ),
                      if (!compact)
                        IconButton(
                          tooltip: l10n.workspacePasteShortcut(pasteShortcut),
                          onPressed: session.connected
                              ? () => tab.terminalPane.currentState
                                    ?.pasteClipboard()
                              : null,
                          icon: const Icon(Icons.content_paste, size: 18),
                        ),
                    ],
                  );
                },
              ),
            ),
            if (session.error != null ||
                (!session.connected &&
                    session.phase != TerminalConnectionPhase.connecting))
              MaterialBanner(
                content: Text(
                  session.error ??
                      l10n.workspaceTerminalOutputKept(session.status),
                ),
                forceActionsBelow: true,
                actions: [
                  if (!session.connected && session.host != null)
                    TextButton(
                      onPressed:
                          _reconnectingTabs.contains(tab) ||
                              _closingTabs.contains(tab)
                          ? null
                          : () => reconnect(tab),
                      child: Text(
                        _reconnectingTabs.contains(tab)
                            ? l10n.workspaceReconnecting
                            : l10n.workspaceReconnect,
                      ),
                    ),
                  if (session.error != null)
                    TextButton(
                      onPressed: () => setState(() => session.error = null),
                      child: Text(l10n.workspaceCloseBanner),
                    ),
                  if (!session.connected)
                    TextButton(
                      onPressed: () => close(tabs.indexOf(tab)),
                      child: Text(l10n.workspaceCloseSession),
                    ),
                ],
              ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: BackgroundSurface(
                          repository: repo,
                          terminal: true,
                          child: McpExecutionFrame(
                            session: session,
                            child: TerminalPane(
                              key: tab.terminalPane,
                              autofocus: tab == currentTab,
                              session: session,
                              appearance: repo.appearance,
                              onWorkspaceKey: workspaceKey,
                            ),
                          ),
                        ),
                      ),
                      if (showServerPanel)
                        ServerStatusPanel(
                          onAlert: (message) {
                            final host = session.host;
                            if (host != null &&
                                !repo.locked &&
                                !session.closed) {
                              unawaited(notifyServerAlert(repo, host, message));
                            }
                          },
                          session: session,
                          enabled:
                              _sessionsVisible && identical(_workspace, group),
                          authorize: () {
                            if (repo.locked ||
                                session.closed ||
                                !session.connected) {
                              throw LocalizedStateError(
                                (l10n) => l10n.workspaceSessionUnavailable,
                              );
                            }
                          },
                        ),
                    ],
                  ),
                  ConnectionOverlay(
                    session: session,
                    onEditHost: session.host == null
                        ? null
                        : () => unawaited(edit(session.host)),
                  ),
                ],
              ),
            ),
            if (Platform.isAndroid)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final key in {
                      'Esc': '\x1b',
                      'Tab': '\t',
                      'Ctrl-C': '\x03',
                      'Ctrl-D': '\x04',
                      '↑': '\x1b[A',
                      '↓': '\x1b[B',
                      '←': '\x1b[D',
                      '→': '\x1b[C',
                    }.entries)
                      TextButton(
                        onPressed: () => session.send(key.value),
                        child: Text(key.key),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> saveWorkspaceLayouts() async {
    if (repo.locked) return;
    final layouts = workspaces
        .map(
          (group) => group.toJson((tab) {
            if (tab.restoredPane != null) return tab.restoredPane!;
            final host =
                tab.terminal?.host ?? tab.files?.host ?? tab.desktop?.host;
            return <String, dynamic>{
              'kind': tab.localShell
                  ? 'local'
                  : tab.files != null
                  ? 'files'
                  : 'terminal',
              'host': host?.id,
              'title': tab.title,
            };
          }),
        )
        .toList();
    try {
      await repo.update(
        (draft) => draft.workspaceLayouts = layouts,
        authority: repo.epoch,
      );
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.workspaceLayoutFailed)),
        );
      }
    }
  }

  void restoreWorkspaceLayouts() {
    if (repo.locked) return;
    final created = <_Tab>[];
    try {
      final restored = repo.workspaceLayouts.map((data) {
        final group = SessionWorkspace.fromJson<_Tab>(data, (pane) {
          if (!['local', 'terminal', 'files'].contains(pane['kind']) ||
              pane['title'] is! String) {
            throw const FormatException('Invalid pane');
          }
          final tab = _Tab.terminal(TerminalSession(pane['title'] as String))
            ..restoredPane = pane;
          created.add(tab);
          return tab;
        });
        // A restored copy needs a fresh tab identity even in the same process.
        final copy = SessionWorkspace<_Tab>(Host.newId(), group.first)
          ..root = group.root;
        copy.focused = group.focused;
        copy.zoomed = group.zoomed;
        return copy;
      }).toList();
      if (restored.isEmpty) return;
      setState(() {
        tabs.addAll(created);
        workspaces.addAll(restored);
        _workspace = restored.first;
        _focusedPane = _workspace!.focused;
        settingsSelected = false;
        view = _View.session;
      });
      requestPaneFocus(_workspace!.focused);
    } catch (_) {
      for (final tab in created) {
        unawaited(tab.close());
        tab.paneFocus.dispose();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.workspaceLayoutFailed)),
      );
    }
  }

  Widget workspace() {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final palette = SalpPalette.forAppearance(
      repo.appearance.value,
      brightness: colors.brightness,
    );
    Widget page(bool visible, Widget child) => Offstage(
      offstage: !visible,
      child: ExcludeFocus(
        excluding: !visible,
        child: TickerMode(enabled: visible, child: child),
      ),
    );
    final scriptTargets = [
      for (final tab in tabs)
        if (tab.terminal != null)
          ScriptTarget(label: tab.title, session: tab.terminal!),
    ];
    final fleet = view == _View.fleet && !settingsSelected;
    final board = fleet && wall;
    final selected = repo.hosts.where((h) => h.id == fleetHost).firstOrNull;
    final side =
        !board &&
        !settingsSelected &&
        (fleet || layout == FleetLayout.host && _sessionsVisible) &&
        MediaQuery.sizeOf(context).width >= 1050;
    FleetModel buildModel() => FleetModel(repo, _probes, [
      for (final t in tabs)
        if (!t.agent)
          (
            hostId:
                t.terminal?.host?.id ??
                t.files?.host.id ??
                t.desktop?.host.id ??
                '',
            title: t.title,
            connected: t.connected,
            select: () => selectTab(t),
          ),
    ], showFleet);
    Widget workspaceMenu() => PopupMenuButton<Object>(
      key: const Key('workspace-layout-menu'),
      tooltip: l10n.fleetLayout,
      icon: const Icon(Icons.view_sidebar_outlined, size: 18),
      onSelected: (action) async {
        if (repo.locked) return;
        if (action == 'exchange') {
          await showHostExchange(context, repo);
          if (mounted && !repo.locked) setState(reconcileProbes);
          return;
        }
        if (action == 'alerts') return showAlertsCenter(context, repo);
        if (action == 'remote') return showRemoteFiles(context, repo);
        if (action == 'tasks') {
          await showTaskCenter(
            context,
            [
              for (final t in tabs)
                if (t.files != null) t.files!,
            ],
            (session) {
              if (!mounted || repo.locked) return;
              for (final tab in tabs) {
                if (identical(tab.files, session)) {
                  selectTab(tab);
                  return;
                }
              }
            },
          );
        }
        if (action is FleetLayout) await changeLayout(action);
        if (action == 'save') await saveWorkspaceLayouts();
        if (action == 'restore') restoreWorkspaceLayouts();
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'tasks', child: Text(l10n.taskCenterTitle)),
        PopupMenuItem(value: 'remote', child: Text(l10n.remoteFilesTitle)),
        PopupMenuItem(value: 'exchange', child: Text(l10n.hostExchangeTitle)),
        PopupMenuItem(value: 'alerts', child: Text(l10n.alertsTitle)),
        const PopupMenuDivider(),
        for (final v in FleetLayout.values)
          CheckedPopupMenuItem<Object>(
            value: v,
            checked: v == layout,
            child: Text(v.label(context)),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'save',
          enabled: workspaces.isNotEmpty,
          child: Text(l10n.workspaceSaveLayout),
        ),
        PopupMenuItem(
          value: 'restore',
          enabled: repo.workspaceLayouts.isNotEmpty,
          child: Text(l10n.workspaceRestoreLayout),
        ),
      ],
    );
    final minimal = layout == FleetLayout.minimal;
    final narrowStrip = MediaQuery.sizeOf(context).width < 600;
    final focus = layout == FleetLayout.focus && _sessionsVisible;
    return Column(
      children: [
        if (!board)
          Container(
            key: const Key('session-tab-strip'),
            height: focus ? 40 : 44,
            color: palette.tabStrip,
            child: Row(
              children: [
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    scrollDirection: Axis.horizontal,
                    children: [
                      if (focus)
                        for (final group in workspaces) workspaceTab(group),
                      libraryTab(),
                      TextButton.icon(
                        key: const Key('sftp-open-button'),
                        onPressed: () => unawaited(chooseFilesHost()),
                        style: tabButtonStyle(false),
                        icon: const Icon(Icons.folder_outlined, size: 18),
                        label: Text(l10n.workspaceSftpTitle),
                      ),
                      if (narrowStrip) workspaceMenu(),
                      if (!focus)
                        for (final group in workspaces) workspaceTab(group),
                      if (settingsOpen) settingsTab(),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('fleet-open'),
                  tooltip: l10n.fleetDashboard,
                  isSelected: fleet,
                  onPressed: () => showFleet(),
                  icon: const Icon(Icons.dashboard_outlined, size: 18),
                ),
                if (!narrowStrip) workspaceMenu(),
                PopupMenuButton<_NewConnectionAction>(
                  key: const Key('new-connection-button'),
                  tooltip: l10n.workspaceNewConnection,
                  icon: const Icon(Icons.add),
                  onSelected: newConnection,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      key: const Key('new-connection-target'),
                      value: _NewConnectionAction.target,
                      child: _NewConnectionMenuItem(
                        icon: Icons.link,
                        label: l10n.workspaceNewConnection,
                      ),
                    ),
                    if (!Platform.isAndroid)
                      PopupMenuItem(
                        key: const Key('new-connection-local'),
                        value: _NewConnectionAction.local,
                        child: _NewConnectionMenuItem(
                          icon: Icons.terminal,
                          label: l10n.workspaceLocalTerminal,
                        ),
                      ),
                    if (!Platform.isAndroid)
                      PopupMenuItem(
                        key: const Key('new-connection-serial'),
                        value: _NewConnectionAction.serial,
                        child: _NewConnectionMenuItem(
                          icon: Icons.usb,
                          label: l10n.workspaceSerial,
                        ),
                      ),
                    PopupMenuItem(
                      key: const Key('new-connection-quick-switch'),
                      value: _NewConnectionAction.quickSwitch,
                      child: _NewConnectionMenuItem(
                        icon: Icons.search,
                        label: l10n.workspaceQuickSwitch,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  key: const Key('settings-open-button'),
                  tooltip: l10n.workspaceSettings,
                  onPressed: settings,
                  icon: const Icon(Icons.settings_outlined),
                ),
                IconButton(
                  key: const Key('lock-open-button'),
                  tooltip: repo.masterPassword == null
                      ? l10n.workspaceLockUnavailable
                      : l10n.workspaceLock,
                  onPressed: repo.masterPassword == null ? null : () => lock(),
                  icon: const Icon(Icons.lock_outline),
                ),
                const SizedBox(width: SalpTokens.space1),
              ],
            ),
          ),
        if (!board) Divider(height: 1, color: colors.outlineVariant),
        Expanded(
          child: Row(
            children: [
              SizedBox(
                width: side ? 232 : 0,
                child: side
                    ? FleetTree(
                        model: buildModel(),
                        active: fleet
                            ? fleetHost
                            : currentTab?.terminal?.host?.id ??
                                  currentTab?.files?.host.id,
                        home: () => showFleet(),
                      )
                    : null,
              ),
              if (side)
                const VerticalDivider(width: 1)
              else
                const SizedBox.shrink(),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    page(
                      _libraryVisible,
                      HostLibrary(
                        key: _libraryKey,
                        repository: repo,
                        section: section,
                        onSectionChanged: openLibrary,
                        onConnect: terminal,
                        onForwardingConnect: connectForwardingHost,
                        menuBuilder: hostMenu,
                        onSaved: (host) {
                          reconcileProbes();
                          restartProbe(host);
                        },
                        onImport: () => unawaited(importHosts()),
                        onTarget: (target) => unawaited(openTarget(target)),
                        onLocal: Platform.isAndroid ? null : local,
                        onSerial: Platform.isAndroid
                            ? null
                            : () => unawaited(serial()),
                        onOpenNavigation: () =>
                            _scaffoldKey.currentState?.openDrawer(),
                        sessions: [
                          for (final tab in tabs)
                            if (tab.terminal != null) tab.terminal!,
                        ],
                        scriptTargets: scriptTargets,
                        probeBuilder: probeControl,
                      ),
                    ),
                    for (final group in workspaces)
                      KeyedSubtree(
                        key: ObjectKey(group),
                        child: page(
                          _sessionsVisible && identical(_workspace, group),
                          ClipRect(
                            child: FadeTransition(
                              key: const Key('session-entry'),
                              opacity:
                                  _sessionsVisible &&
                                      identical(_workspace, group)
                                  ? _sessionEntry
                                  : const AlwaysStoppedAnimation(1.0),
                              child: sessionWorkspace(group),
                            ),
                          ),
                        ),
                      ),
                    if (fleet)
                      ListenableBuilder(
                        listenable: Listenable.merge([
                          for (final t in tabs) t.listenable,
                        ]),
                        builder: (context, _) {
                          final live = buildModel();
                          return FleetDashboard(
                            model: live,
                            selected: selected,
                            home: () => showFleet(),
                            connect: terminal,
                            files: files,
                            menu: hostMenu,
                            retry: restartProbe,
                            wall: board,
                            toggleWall: () => setState(() => wall = !wall),
                            tree: side
                                ? null
                                : Builder(
                                    builder: (ctx) => FleetTree(
                                      model: FleetModel(
                                        repo,
                                        _probes,
                                        live.sessions,
                                        (h) {
                                          Navigator.pop(ctx);
                                          showFleet(h);
                                        },
                                      ),
                                      active: fleetHost,
                                      home: () {
                                        Navigator.pop(ctx);
                                        showFleet();
                                      },
                                    ),
                                  ),
                          );
                        },
                      ),
                    if (settingsOpen)
                      page(
                        settingsSelected,
                        SettingsPage(
                          key: _settingsKey,
                          repository: repo,
                          initialSection: lastSettingsSection,
                          initialDetail: _settingsOpenDetail,
                          onSectionChanged: (value) =>
                              lastSettingsSection = value,
                          onClose: closeSettings,
                          onChanged: settingsChanged,
                          mcpServer: mcp,
                          mcpStartupMessage: _mcpAutoStartMessage,
                          onMcpStartupNoticeCleared: () {
                            if (_mcpAutoStartMessage != null && mounted) {
                              setState(() => _mcpAutoStartMessage = null);
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!board && !minimal && !focus) statusBar(),
      ],
    );
  }

  ButtonStyle tabButtonStyle(bool active) => TextButton.styleFrom(
    foregroundColor: active
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant,
    shape: const RoundedRectangleBorder(),
    minimumSize: const Size(0, 40),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  BoxDecoration tabDecoration(bool selected) {
    final colors = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: selected ? colors.surfaceContainerHigh : Colors.transparent,
      border: Border(
        right: BorderSide(color: colors.outlineVariant),
        bottom: BorderSide(
          color: selected ? colors.primary : Colors.transparent,
          width: 2,
        ),
      ),
    );
  }

  Widget libraryTab() => Container(
    key: const Key('library-tab'),

    decoration: tabDecoration(_libraryVisible),
    child: TextButton.icon(
      onPressed: () => openLibrary(section),
      style: tabButtonStyle(_libraryVisible),
      icon: const Icon(Icons.dns_outlined, size: 18),
      label: Text(context.l10n.workspaceLibraryTab),
    ),
  );

  Widget workspaceTab(SessionWorkspace<_Tab> group) => ListenableBuilder(
    key: ValueKey('workspace-session-${group.id}'),
    listenable: Listenable.merge(
      group.panes.map((tab) => tab.listenable).toList(),
    ),
    builder: (context, _) {
      final selected = _sessionsVisible && identical(_workspace, group);
      final colors = Theme.of(context).colorScheme;
      return Container(
        decoration: tabDecoration(selected && !group.divided),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Icon(
                group.divided
                    ? Icons.vertical_split_outlined
                    : group.first.files != null
                    ? Icons.folder_outlined
                    : Icons.terminal,
                size: 18,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
            for (final tab in group.panes) ...[
              if (!identical(tab, group.first))
                Text('│', style: TextStyle(color: colors.outlineVariant)),
              Stack(
                children: [
                  Tooltip(
                    message: '${tab.title} · ${tab.status}',
                    child: TextButton(
                      key: Key('session-tab-${tabs.indexOf(tab)}'),
                      onPressed: () => selectTab(tab),
                      style: tabButtonStyle(selected),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          tab.title,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected && identical(group.focused, tab)
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 0,
                    child: Container(
                      key: Key('session-tab-indicator-${tabs.indexOf(tab)}'),
                      height: 2,
                      decoration: BoxDecoration(
                        color:
                            group.divided &&
                                selected &&
                                identical(group.focused, tab)
                            ? colors.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            IconButton(
              tooltip: group.divided
                  ? context.l10n.workspaceCloseSplitSession
                  : context.l10n.workspaceCloseSession,
              onPressed: () => closeWorkspace(group),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              icon: const Icon(Icons.close, size: 16),
            ),
          ],
        ),
      );
    },
  );

  Widget settingsTab() {
    final l10n = context.l10n;
    return Container(
      key: const Key('settings-tab'),

      decoration: tabDecoration(settingsSelected),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('settings-tab-select'),
            onPressed: settings,
            style: tabButtonStyle(settingsSelected),
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: Text(l10n.workspaceSettings),
          ),
          IconButton(
            key: const Key('settings-tab-close'),
            tooltip: l10n.workspaceCloseSettings,
            onPressed: closeSettings,
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            icon: const Icon(Icons.close, size: 16),
          ),
        ],
      ),
    );
  }

  Widget sessionWorkspace(SessionWorkspace<_Tab> group) {
    Widget render(WorkspaceNode<_Tab> node) {
      if (node is WorkspaceLeaf<_Tab>) {
        return sessionPane(node.pane, divided: group.divided);
      }
      final branch = node as WorkspaceSplit<_Tab>;
      return SplitPane(
        key: ObjectKey(branch),
        axis: branch.axis,
        ratio: branch.ratio,
        onRatioChanged: (value) => branch.ratio = value,
        first: render(branch.first),
        second: render(branch.second),
      );
    }

    if (group.zoomed != null) return sessionPane(group.zoomed!);
    if (group.divided && MediaQuery.sizeOf(context).width >= 760) {
      return render(group.root);
    }
    return sessionPane(group.focused);
  }

  Widget sessionPane(_Tab tab, {bool divided = false}) {
    final selected = tab == currentTab;
    final colors = Theme.of(context).colorScheme;
    return FocusScope(
      key: tab.paneKey,
      node: tab.paneFocus,
      onFocusChange: (focused) {
        if (focused) focusPane(tab);
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => focusPane(tab),
        child: Semantics(
          selected: selected,
          label: divided
              ? context.l10n.workspacePaneSemantic(
                  tab.title,
                  selected
                      ? context.l10n.workspacePaneCurrent
                      : context.l10n.workspacePaneSplit,
                )
              : null,
          child: Container(
            foregroundDecoration: divided
                ? BoxDecoration(
                    border: Border.all(
                      color: selected ? colors.primary : colors.outlineVariant,
                      width: selected ? 2 : 1,
                    ),
                  )
                : null,
            child: tabView(tab),
          ),
        ),
      ),
    );
  }

  Widget statusBar() {
    final tab = !_sessionsVisible ? null : currentTab;
    return tab == null
        ? _statusBar()
        : ListenableBuilder(
            listenable: tab.listenable,
            builder: (_, _) => _statusBar(),
          );
  }

  Widget _statusBar() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final tab = _sessionsVisible ? currentTab : null;
    final host = tab?.terminal?.host ?? tab?.files?.host ?? tab?.desktop?.host;
    final probe = host == null ? null : _probes[host.id];
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 760;
    final hints = repo.appearance.value.showStatusBarHints;
    final probeText =
        host == null ||
            (host.protocol != Protocol.ssh && host.protocol != Protocol.mosh)
        ? null
        : probe == null
        ? l10n.workspaceProbeDisabled
        : !probe.running
        ? probe.status
        : probe.metrics == null
        ? probe.status
        : '${probe.metrics!.summary}${width >= 1100 ? ' · ${probe.metrics!.network}' : ''}';
    final kind = tab?.files != null
        ? 'SFTP'
        : tab?.desktop != null
        ? tab!.desktop!.host.protocol.name.toUpperCase()
        : l10n.workspaceKindTerminal;
    // Keep the default footer to a short status line. Probe metrics, retry and
    // counts are opt-in through AppearanceSettings.showStatusBarHints.
    final text = settingsSelected
        ? l10n.workspaceStatusSettings
        : tab != null
        ? narrow
              ? l10n.workspaceStatusSessionCompact(kind, tab.status)
              : l10n.workspaceStatusSession(kind, tab.title, tab.status)
        : view == _View.library
        ? l10n.workspaceStatusLibrary(repo.hosts.length)
        : l10n.workspaceReady;
    final counts = l10n.workspaceStatusCounts(
      repo.hosts.length,
      repo.snippets.length,
    );
    final connected = tab?.connected ?? true;
    return Container(
      key: const Key('status-bar'),
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.circle,
            size: 8,
            color: connected ? colors.primary : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (hints && probeText != null)
            Flexible(
              flex: 2,
              child: Text(
                probeText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall,
              ),
            ),
          if (hints && probe != null && !probe.running)
            IconButton(
              tooltip: l10n.workspaceRetryProbe,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: const Icon(Icons.refresh, size: 16),
              onPressed: () => restartProbe(host!),
            ),
          if (hints && probeText == null)
            Text(
              counts,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 760;
    if (locked) {
      if (osLocked) {
        final l10n = context.l10n;
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 36),
                const SizedBox(height: 16),
                Text(l10n.workspaceSystemLockTitle),
                const SizedBox(height: 12),
                Text(l10n.workspaceSystemLockBody),
              ],
            ),
          ),
        );
      }
      if (repo.masterPassword == null) {
        return const _SystemAuthRequiredScreen();
      }
      return _LockScreen(onUnlock: unlock);
    }
    return Listener(
      onPointerDown: (_) => lastActivity = DateTime.now(),
      onPointerSignal: (_) => lastActivity = DateTime.now(),
      child: Focus(
        focusNode: _activityFocus,
        autofocus: true,
        onKeyEvent: (_, event) {
          lastActivity = DateTime.now();
          return workspaceKey(event);
        },
        child: PopScope(
          canPop: _libraryVisible && section == LibrarySection.hosts,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) unawaited(navigateBack());
          },
          child: Scaffold(
            key: _scaffoldKey,
            drawer: narrow && _libraryVisible
                ? Drawer(
                    key: const Key('workbench-drawer'),
                    width: 320,
                    child: SafeArea(
                      child: LibraryNavigation(
                        section: section,
                        onSection: (value) {
                          _scaffoldKey.currentState?.closeDrawer();
                          openLibrary(value);
                        },
                      ),
                    ),
                  )
                : null,
            body: SafeArea(
              child: BackgroundSurface(repository: repo, child: workspace()),
            ),
          ),
        ),
      ),
    );
  }
}

class _SystemAuthRequiredScreen extends StatelessWidget {
  const _SystemAuthRequiredScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final body = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Scaffold(
      key: const Key('system-auth-required'),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 40,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.workspaceLockedTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.workspaceSystemAuthNoPassword,
                  textAlign: TextAlign.center,
                  style: body,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.workspaceSystemAuthEventsCannotVerify,
                  textAlign: TextAlign.center,
                  style: body,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.workspaceSystemAuthRecommend,
                  textAlign: TextAlign.center,
                  style: body,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.workspaceSystemAuthAppVerification,
                  textAlign: TextAlign.center,
                  style: body,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.workspaceSystemAuthConnectionsPreserved,
                  textAlign: TextAlign.center,
                  style: caption,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthAttemptStale extends StateError {
  _AuthAttemptStale() : super(appStrings.workspaceUnlockStale);
}

class _LockScreen extends StatefulWidget {
  const _LockScreen({required this.onUnlock});
  final Future<void> Function(String) onUnlock;
  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  final password = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.onUnlock(password.text);
      password.clear();
    } on _AuthAttemptStale {
      // The lock context changed (relock, OS lock, verifier change or dispose).
      // Never surface this old attempt as a password error.
    } catch (_) {
      if (mounted) {
        setState(() => error = context.l10n.workspaceUnlockFailed);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Scaffold(
      body: Center(
        child: SizedBox(
          width: 340,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 40,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.workspaceLockedTitle,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.workspaceLockKeepWorking,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: password,
                  obscureText: true,
                  autofocus: true,
                  onSubmitted: (_) => submit(),
                  decoration: InputDecoration(
                    labelText: l10n.workspaceMasterPassword,
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(
                    busy ? l10n.workspaceVerifying : l10n.workspaceUnlock,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NewConnectionMenuItem extends StatelessWidget {
  const _NewConnectionMenuItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: SalpTokens.space2),
      Text(label),
    ],
  );
}
