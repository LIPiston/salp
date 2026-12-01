import 'mcp_execution_view.dart';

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
import '../core/workspace.dart';
import '../core/sftp_session.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'settings_page.dart';
import 'host_library.dart';
import 'home_page.dart';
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
import 'server_status_panel.dart';
import 'quick_switch.dart';

class _Tab {
  _Tab.terminal(this.terminal, {this.agent = false})
    : files = null,
      desktop = null;
  _Tab.files(this.files) : agent = false, terminal = null, desktop = null;
  _Tab.desktop(this.desktop) : agent = false, terminal = null, files = null;
  final bool agent;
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

enum _View { library, home, session }

class _WorkbenchState extends State<Workbench>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  bool locked = false, osLocked = false, manualLock = false;
  bool _osLockObserved = false;
  bool _osLockCycleObserved = false;
  _View view = _View.library;
  LibrarySection section = LibrarySection.hosts;
  final _libraryKey = GlobalKey<HostLibraryState>();
  final _newConnectionFocus = FocusNode();
  late final AnimationController _sessionEntry;
  late final Animation<Offset> _sessionOffset;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late final McpServer mcp;
  Future<void>? _shutdownFuture;

  /// Test seam: lets lifecycle tests start/observe the MCP server owned here.
  @visibleForTesting
  McpServer get mcpServer => mcp;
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
          : jsonEncode([host.toJson(), repo.credentials[id]?.toJson()]);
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
    _sessionEntry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1,
    );
    _sessionOffset = Tween<Offset>(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(_sessionEntry);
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
        final session = TerminalSession('Agent · $label', host: host);
        if (!mounted || repo.locked) {
          throw StateError(appStrings.workspaceLockNeedsUnlock);
        }
        session.configureHighlight(repo);
        openTab(_Tab.terminal(session, agent: true));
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
          );
        }
        return session;
      },
    );
    locked = repo.startupAuthentication && repo.masterPassword != null;
    manualLock = locked;
    repo.locked = locked;
    WidgetsBinding.instance.addPostFrameCallback((_) => reportRecovery());
    reconcileProbes();
    repo.revision.addListener(reconcileProbes);
    idleTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!locked &&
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

  @override
  void dispose() {
    widget.shutdown?.detach(_shutdownResources);
    _authGeneration++;
    idleTimer?.cancel();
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
    repo.locked = true;
    repo.epoch++;
    _resumeProbes.clear();
    for (final probe in _probes.values) {
      probe.pause(appStrings.workspaceProbePausedLocked);
    }
    _settingsKey.currentState?.invalidate();
    _removeSettings();
    Navigator.of(context).popUntil((route) => route.isFirst);
    for (final tab in tabs) {
      tab.terminal?.setLocked(true);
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
    repo.locked = false;
    repo.epoch++;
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
    unawaited(reportRecovery());
  }

  Future<void> importHosts() async {
    final authority = repo.epoch;
    final imported = await showDialog<bool>(
      context: context,
      builder: (_) => ImportDialog(repository: repo),
    );
  }

  final _settingsKey = GlobalKey<SettingsPageState>();
  bool settingsOpen = false, settingsSelected = false;
  bool _closingSettings = false;
  SettingsSection lastSettingsSection = SettingsSection.appearance;

  void settings() {
    if (repo.locked) return;
    _pendingSplit = null;
    FocusManager.instance.primaryFocus?.unfocus();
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
    }
    if (mounted) setState(() {});
  }

  final _activityFocus = FocusNode();
  final tabs = <_Tab>[];
  final workspaces = <SessionWorkspace<_Tab>>[];
  SessionWorkspace<_Tab>? _workspace;
  final _closingTabs = <_Tab>{};
  final _reconnectingTabs = <_Tab>{};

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
    if (focused >= 0 && (focused == active || focused == split)) {
      return _focusedPane;
    }
    return tabs[active.clamp(0, tabs.length - 1)];
  }

  bool get _libraryVisible =>
      !locked && !repo.locked && !settingsSelected && view == _View.library;

  bool get _homeVisible =>
      !locked && !repo.locked && !settingsSelected && view == _View.home;

  bool get _sessionsVisible =>
      !locked &&
      !repo.locked &&
      !settingsSelected &&
      view == _View.session &&
      _workspace != null;

  void focusPane(_Tab tab) {
    if (!_sessionsVisible || ModalRoute.of(context)?.isCurrent != true) return;
    final index = tabs.indexOf(tab);
    if (index < 0 || (index != active && index != split)) return;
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
        group.divided ||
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
      final second = group.second!;
      group.second = null;
      group.focused = group.first;
      final next = SessionWorkspace(Host.newId(), second);
      workspaces.insert(workspaces.indexOf(group) + 1, next);
      _workspace = identical(focused, second) ? next : group;
      _focusedPane = focused;
    });
    requestPaneFocus(focused);
  }

  Future<void> chooseSplit() async {
    final group = _workspace;
    if (group == null || repo.locked) return;
    if (group.divided) {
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

  void cycleTabs(int delta) {
    final count = _tabCount;
    if (count <= 0) return;
    final next = ((_currentTabIndex + delta) % count + count) % count;
    if (next == 0) {
      openLibrary(section);
    } else if (next == 1) {
      showHome();
    } else if (next < 2 + workspaces.length) {
      selectTab(workspaces[next - 2].focused);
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
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        !_sessionsVisible) {
      unawaited(navigateBack());
      return KeyEventResult.handled;
    }
    if (const SingleActivator(
      LogicalKeyboardKey.keyK,
      control: true,
      shift: true,
    ).accepts(event, HardwareKeyboard.instance)) {
      unawaited(quickSwitch());
      return KeyEventResult.handled;
    }
    for (final entry in {
      LogicalKeyboardKey.pageDown: 1,
      LogicalKeyboardKey.pageUp: -1,
    }.entries) {
      if (SingleActivator(
        entry.key,
        control: true,
      ).accepts(event, HardwareKeyboard.instance)) {
        cycleTabs(entry.value);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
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
                subtitle: l10n.workspaceQuickSwitchSession(tab.status),
                keywords: tab.terminal?.host == null
                    ? ''
                    : hostSearchText(tab.terminal!.host!),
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
                subtitle:
                    '${l10n.workspaceNewConnection} · ${host.username}@${host.address}:${host.port}',
                keywords: hostSearchText(host),
                icon: Icons.dns_outlined,
                onActivate: () {
                  if (repo.hosts.contains(host)) unawaited(terminal(host));
                },
              ),
            QuickSwitchItem(
              title: l10n.workspaceAllHosts,
              subtitle: l10n.workspaceOpenHostOverview,
              icon: Icons.grid_view_outlined,
              onActivate: () => openLibrary(LibrarySection.hosts),
            ),
            if (!Platform.isAndroid)
              QuickSwitchItem(
                title: l10n.workspaceLocalTerminal,
                subtitle: l10n.workspaceNewLocalSession,
                icon: Icons.add,
                onActivate: local,
              ),
            QuickSwitchItem(
              title: l10n.workspaceSettings,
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

  String get lockTooltip => repo.masterPassword == null
      ? context.l10n.workspaceLockUnavailable
      : context.l10n.workspaceLockApp;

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
                    const SnackBar(content: Text('连接成功，但近期记录未保存')),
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

  List<HomeEntry> homeEntries() {
    final l10n = context.l10n;
    final represented = <String>{};
    final entries = <HomeEntry>[];
    final recentGroups = workspaces.toList()
      ..sort((a, b) => b.lastActiveAt.compareTo(a.lastActiveAt));
    for (final group in recentGroups) {
      for (final tab in group.panes) {
        final host = tab.terminal?.host ?? tab.files?.host ?? tab.desktop?.host;
        if (host != null) {
          represented.add(
            '${host.id}:${tab.files != null ? 'files' : 'terminal'}',
          );
        }
      }
      entries.add(
        HomeEntry(
          title: group.panes.map((p) => p.title).join(' │ '),
          subtitle: group.panes.map((p) => p.status).join(' · '),
          onOpen: () => selectTab(group.focused),
          active: true,
        ),
      );
    }
    for (final recent in repo.recentConnections) {
      if (represented.contains(recent.id)) continue;
      final host = repo.hosts.where((h) => h.id == recent.hostId).firstOrNull;
      if (host == null) continue;
      entries.add(
        HomeEntry(
          title: host.label,
          subtitle:
              '${recent.kind == 'files' ? 'SFTP' : host.protocol.name.toUpperCase()} · ${recent.lastConnectedAt.toLocal().toString().substring(0, 16)} · ${recent.count} 次',
          onOpen: () => recent.kind == 'files' ? files(host) : terminal(host),
          onRemove: () => removeRecent(recent.id),
        ),
      );
    }
    return entries;
  }

  void openTab(_Tab tab) {
    observeSuccess(tab);
    setState(() {
      settingsSelected = false;
      view = _View.session;
      tabs.add(tab);
      final pending = _pendingSplit;
      _pendingSplit = null;
      if (pending != null && workspaces.contains(pending) && !pending.divided) {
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

  void showHome({bool focusNewConnection = false}) {
    _sessionEntry.value = 1;
    _pendingSplit = null;
    setState(() {
      view = _View.home;
      settingsSelected = false;
    });
    closeDrawerIfNarrow();
    if (focusNewConnection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _homeVisible) _newConnectionFocus.requestFocus();
      });
    }
  }

  /// Explicit target input from home: opens one unsaved draft and never writes
  /// or connects by itself.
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

  Future<void> terminal(Host host) async {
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
      openTab(_Tab.desktop(session));
      await session.open(
        repo,
        (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
        (r) => authDialog(context, r),
      );
      return;
    }
    final session = TerminalSession(host.label, host: host);
    session.configureHighlight(repo);
    openTab(_Tab.terminal(session));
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

  Future<void> reconnect(_Tab tab) async {
    final previous = tab.terminal;
    if (repo.locked ||
        previous == null ||
        previous.host == null ||
        previous.connected ||
        previous.phase == TerminalConnectionPhase.connecting ||
        _closingTabs.contains(tab) ||
        !_reconnectingTabs.add(tab)) {
      return;
    }
    final authority = repo.epoch;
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
      startTerminal(session);
    } finally {
      _reconnectingTabs.remove(tab);
      if (mounted) setState(() {});
    }
  }

  void files(Host host) {
    if (host.protocol != Protocol.ssh && host.protocol != Protocol.mosh) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.workspaceFilesNeedSsh)),
      );
      return;
    }
    final session = SftpSession(host);
    openTab(_Tab.files(session));
    unawaited(
      session.open(
        repo,
        (h, a, f, p) => verifyHostDialog(context, h, a, f, p),
        (request) => authDialog(context, request),
      ),
    );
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

  void local() {
    final label = Platform.isWindows
        ? 'PowerShell'
        : context.l10n.workspaceLocalTerminal;
    final session = TerminalSession('$label ${++_localSequence}');
    session.configureHighlight(repo);
    openTab(_Tab.terminal(session));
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
    try {
      await tab.close();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.workspaceCloseFailed)),
        );
      }
      _closingTabs.remove(tab);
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
      if (tabs.isEmpty) view = _View.library;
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

  bool get showDrawerActions =>
      Platform.isAndroid || MediaQuery.sizeOf(context).width < 760;

  void choose(_Section value) {
    setState(() {
      if (value != _Section.hosts) _pendingSplit = null;
      section = value;
      if (value != _Section.home) _pageTabs.add(value);
      showHostOverview = true;
      settingsSelected = false;
      query = '';
    });
    closeDrawerIfNarrow();
  }

  void openScript(String name) {
    setState(() {
      section = _Section.scripts;
      _pageTabs.add(_Section.scripts);
      settingsSelected = false;
      scriptSelection = name;
      query = '';
    });
    closeDrawerIfNarrow();
  }

  int get keyHostCount => repo.hosts.where((host) {
    final credential = repo.credentials[host.id];
    return credential != null &&
        (credential.privateKey.isNotEmpty || credential.useAgent);
  }).length;

  String get sectionLabel => switch (section) {
    _Section.home => '主页',
    _Section.hosts => '主机  ${repo.hosts.length}',
    _Section.keys => '密钥主机  $keyHostCount',
    _Section.scripts => '脚本  ${repo.snippets.length}',
  };

  String get searchHint => switch (section) {
    _Section.home => '搜索近期连接',
    _Section.hosts => '搜索主机、地址或分组',
    _Section.keys => '搜索密钥主机',
    _Section.scripts => '搜索脚本',
  };

  Widget sidebarContent() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 12, 16),
        child: Row(
          children: [
            Icon(
              Icons.terminal,
              color: Theme.of(context).colorScheme.primary,
              size: 25,
            ),
            const SizedBox(width: 10),
            Text(
              'salp',
              key: const Key('workbench-brand'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '工作区',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (showDrawerActions)
              IconButton(
                tooltip: '新建主机',
                onPressed: edit,
                icon: const Icon(Icons.add),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          onChanged: (v) => setState(() => query = v.toLowerCase()),
          decoration: InputDecoration(
            hintText: searchHint,
            prefixIcon: const Icon(Icons.search, size: 20),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
          sectionLabel,
          key: const Key('tree-section-label'),
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
      const SizedBox(height: 8),
      Expanded(child: treeList()),
      if (showDrawerActions) ...[
        const Divider(height: 1),
        sidebarAction(Icons.search, '快速切换', quickSwitch),
        if (!Platform.isAndroid)
          sidebarAction(Icons.terminal_outlined, '本地终端', local),
        if (!Platform.isAndroid) sidebarAction(Icons.usb, '串口终端', serial),
        sidebarAction(Icons.add_circle_outline, '新建主机', edit),
        sidebarAction(Icons.file_open_outlined, '导入配置', importHosts),
        if (!Platform.isAndroid)
          sidebarAction(Icons.smart_toy_outlined, 'MCP 代理', mcpSettings),
        sidebarAction(Icons.settings_outlined, '设置', settings),
        sidebarAction(
          Icons.lock_outline,
          lockTooltip,
          repo.masterPassword == null ? null : () => lock(),
        ),
        const SizedBox(height: 12),
      ],
    ],
  );

  Widget sidebarAction(IconData icon, String label, VoidCallback? onTap) =>
      ListTile(
        leading: Icon(icon, size: 20),
        title: Text(label),
        minVerticalPadding: 4,
        enabled: onTap != null,
        onTap: onTap == null
            ? null
            : () {
                closeDrawerIfNarrow();
                onTap();
              },
      );

  Widget treeList() {
    if (section == _Section.keys) {
      final hosts = repo.hosts.where((host) {
        final credential = repo.credentials[host.id];
        if (credential == null ||
            (credential.privateKey.isEmpty && !credential.useAgent)) {
          return false;
        }
        return '${host.label} ${host.address} ${host.username}'
            .toLowerCase()
            .contains(query);
      }).toList()..sort((a, b) => a.label.compareTo(b.label));
      if (hosts.isEmpty) {
        return ListView(
          children: const [
            Padding(
              padding: EdgeInsets.all(20),
              child: Text('尚未配置密钥认证主机。可在主机编辑中选择 SSH Agent 或导入私钥。'),
            ),
          ],
        );
      }
      return ListView(
        children: [
          for (final host in hosts)
            ListTile(
              leading: const Icon(Icons.vpn_key_outlined, size: 20),
              title: Text(
                host.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${host.username}@${host.address}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: '编辑密钥主机',
                onPressed: () => edit(host),
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
              onTap: () => edit(host),
            ),
        ],
      );
    }
    if (section == _Section.scripts) {
      final names =
          repo.snippets.keys
              .where((name) => name.toLowerCase().contains(query))
              .toList()
            ..sort();
      if (names.isEmpty) {
        return ListView(
          children: const [
            Padding(
              padding: EdgeInsets.all(20),
              child: Text('还没有脚本。打开脚本管理新建并预览命令。'),
            ),
          ],
        );
      }
      return ListView(
        children: [
          for (final name in names)
            ListTile(
              leading: const Icon(Icons.article_outlined, size: 20),
              title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: const Text('打开预览与编辑'),
              onTap: () => openScript(name),
            ),
        ],
      );
    }
    if (repo.hosts.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text(
              '还没有保存的主机。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (showDrawerActions)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: edit,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('新建主机'),
                ),
              ),
            ),
          if (showDrawerActions && !Platform.isAndroid)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: local,
                  icon: const Icon(Icons.terminal_outlined, size: 18),
                  label: const Text('本地终端'),
                ),
              ),
            ),
        ],
      );
    }
    return ListView(
      children: [
        for (final host in repo.hosts.where(
          (h) => matchesWords(hostSearchText(h), query),
        ))
          ListTile(
            leading: const Icon(Icons.dns_outlined, size: 20),
            title: Text(
              host.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${host.group.isEmpty ? '' : '${host.group} · '}${host.username}@${host.address}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () {
              closeDrawerIfNarrow();
              terminal(host);
            },
            trailing: hostMenu(host),
          ),
      ],
    );
  }

  Widget hostMenu(Host host) => PopupMenuButton<String>(
    tooltip: '主机操作',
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
            '删除主机？',
            '${host.label}\n会移除主机配置和保存的凭据，不会删除远端数据。',
          )) {
        if (repo.hosts.any((h) => h.jumpIds.contains(host.id))) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('此主机仍被用作跳板，请先修改相关路径')));
          }
          return;
        }
        final authority = repo.epoch;
        try {
          await repo.update((draft) {
            if (draft.hosts.any((h) => h.jumpIds.contains(host.id))) {
              throw StateError('此主机仍被用作跳板');
            }
            draft.hosts.removeWhere((h) => h.id == host.id);
            draft.credentials.remove(host.id);
            draft.hostHighlight.remove(host.id);
          }, authority: authority);
        } catch (_) {
          if (mounted) {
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
              ? '连接桌面'
              : '连接终端',
        ),
      ),
      if (host.protocol == Protocol.ssh || host.protocol == Protocol.mosh)
        const PopupMenuItem(value: 'sftp', child: Text('打开文件传输')),
      const PopupMenuItem(value: 'edit', child: Text('编辑')),
      const PopupMenuItem(value: 'duplicate', child: Text('复制配置')),
      if (host.protocol != Protocol.rdp && host.protocol != Protocol.vnc)
        const PopupMenuItem(value: 'highlight', child: Text('此主机着色规则')),
      const PopupMenuItem(value: 'delete', child: Text('删除')),
    ],
  );

  Widget workspaceActions(_Tab tab) {
    final l10n = context.l10n;
    return PopupMenuButton<String>(
      tooltip: l10n.workspaceSplitLayout,
      icon: const Icon(Icons.vertical_split_outlined),
      onSelected: (value) async {
        selectTab(tab);
        if (value == 'split') await chooseSplit();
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
        PopupMenuItem(
          value: 'split',
          child: Text(
            workspaceFor(tab)?.divided == true
                ? l10n.workspaceSplitApart
                : l10n.workspaceSplitChoose,
          ),
        ),
      ],
    );
  }

  Widget tabView(_Tab tab) {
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
                final tiny = constraints.maxWidth < 150;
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
                          '${session.host == null ? '本机' : '${session.host!.username}@${session.host!.endpoint}'} · ${session.status}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    if (!compact && session.connected && session.ssh != null)
                      IconButton(
                        tooltip: 'SSH 隧道',
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => TunnelDialog(session: session),
                        ),
                        icon: const Icon(Icons.route_outlined, size: 18),
                      ),
                    if (!tiny)
                      IconButton(
                        tooltip: '查找终端（Ctrl+Shift+F）',
                        onPressed: () =>
                            tab.terminalPane.currentState?.toggleSearch(),
                        icon: const Icon(Icons.search, size: 18),
                      ),
                    if (!compact &&
                        (session.host?.protocol == Protocol.ssh ||
                            session.host?.protocol == Protocol.mosh))
                      IconButton(
                        tooltip: '打开独立 SFTP 标签',
                        onPressed: () => files(session.host!),
                        icon: const Icon(Icons.folder_outlined, size: 18),
                      ),
                    if (!tiny)
                      IconButton(
                        tooltip: '切换分屏',
                        onPressed: () {
                          focusPane(tab);
                          unawaited(chooseSplit());
                        },
                        icon: const Icon(
                          Icons.vertical_split_outlined,
                          size: 18,
                        ),
                      ),
                    PopupMenuButton<String>(
                      tooltip: '会话工具',
                      icon: const Icon(Icons.more_vert, size: 18),
                      itemBuilder: (_) => [
                        if (tiny)
                          const PopupMenuItem(
                            value: 'split',
                            child: Text('分屏'),
                          ),
                        if (_workspace?.divided == true) ...[
                          const PopupMenuItem(
                            value: 'split-axis',
                            child: Text('切换分屏方向'),
                          ),
                          const PopupMenuItem(
                            value: 'split-close-pane',
                            child: Text('关闭当前窗格'),
                          ),
                        ],
                        PopupMenuItem(
                          value: 'copy',
                          enabled:
                              tab.terminalPane.currentState?.canCopy == true,
                          child: Text(
                            '复制所选（${tab.terminalPane.currentState?.copyShortcut ?? 'Ctrl+Shift+C'}）',
                          ),
                        ),
                        PopupMenuItem(
                          value: 'paste',
                          enabled: session.connected,
                          child: Text(
                            '粘贴（${tab.terminalPane.currentState?.pasteShortcut ?? 'Ctrl+Shift+V'}）',
                          ),
                        ),
                        PopupMenuItem(
                          value: 'all',
                          child: Text(
                            '全选输出（${tab.terminalPane.currentState?.selectShortcut ?? 'Ctrl+Shift+A'}）',
                          ),
                        ),
                        if (tiny)
                          const PopupMenuItem(
                            value: 'search',
                            child: Text('查找终端'),
                          ),
                        const PopupMenuDivider(),
                        if (compact) ...[
                          if (session.host?.protocol == Protocol.ssh ||
                              session.host?.protocol == Protocol.mosh)
                            const PopupMenuItem(
                              value: 'files',
                              child: Text('打开独立 SFTP 标签'),
                            ),
                          if (session.connected && session.ssh != null)
                            const PopupMenuItem(
                              value: 'tunnels',
                              child: Text('SSH 隧道'),
                            ),
                        ],
                        const PopupMenuItem(
                          value: 'snippets',
                          child: Text('命令片段'),
                        ),
                        PopupMenuItem(
                          value: 'log',
                          child: Text(
                            session.log == null ? '开始本地加密日志' : '停止记录日志',
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'logs',
                          child: Text('查看本地日志'),
                        ),
                        if (session.host != null)
                          const PopupMenuItem(
                            value: 'highlight',
                            child: Text('此主机着色规则'),
                          ),
                      ],
                      onSelected: (action) async {
                        if (action == 'split') {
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
                          await tab.terminalPane.currentState?.copySelection();
                        } else if (action == 'all') {
                          tab.terminalPane.currentState?.selectAllOutput();
                        } else if (action == 'paste') {
                          await tab.terminalPane.currentState?.pasteClipboard();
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
                            '记录此会话的输出？',
                            '${repo.logPolicy.description} 可在“查看本地日志 → 日志设置”修改。',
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
                                const SnackBar(content: Text('日志创建失败')),
                              );
                            }
                          }
                        }
                      },
                    ),
                    if (!compact)
                      IconButton(
                        tooltip:
                            '粘贴（${tab.terminalPane.currentState?.pasteShortcut ?? 'Ctrl+Shift+V'}）',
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
              (!session.connected && session.status != '连接中'))
            MaterialBanner(
              content: Text(session.error ?? '${session.status}，终端输出已保留。'),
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
                      _reconnectingTabs.contains(tab) ? '正在重连…' : '重新连接',
                    ),
                  ),
                if (session.error != null)
                  TextButton(
                    onPressed: () => setState(() => session.error = null),
                    child: const Text('关闭提示'),
                  ),
                if (!session.connected)
                  TextButton(
                    onPressed: () => close(tabs.indexOf(tab)),
                    child: const Text('关闭此会话'),
                  ),
              ],
            ),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: BackgroundSurface(
                    repository: repo,
                    terminal: true,
                    child: McpExecutionView(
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
                    session: session,
                    enabled:
                        _sessionsVisible && identical(_workspace, group),
                    authorize: () {
                      if (repo.locked ||
                          session.closed ||
                          !session.connected) {
                        throw StateError('会话不可用');
                      }
                    },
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

  Widget workspace() {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final palette = SalpPalette.forPreset(repo.appearance.value.preset);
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
    return Column(
      children: [
        Container(
          key: const Key('session-tab-strip'),
          height: 48,
          color: palette.tabStrip,
          child: Row(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SalpTokens.space2,
                    vertical: SalpTokens.space1,
                  ),
                  scrollDirection: Axis.horizontal,
                  children: [
                    libraryTab(),
                    homeTab(),
                    for (final group in workspaces) workspaceTab(group),
                    if (settingsOpen) settingsTab(),
                  ],
                ),
              ),
              IconButton(
                key: const Key('new-connection-button'),
                tooltip: l10n.workspaceNewConnection,
                onPressed: () => showHome(focusNewConnection: true),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                key: const Key('settings-open-button'),
                tooltip: l10n.workspaceSettings,
                onPressed: settings,
                icon: const Icon(Icons.settings_outlined),
              ),
              const SizedBox(width: SalpTokens.space1),
            ],
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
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
                  onSettings: settings,
                  onLock: repo.masterPassword == null ? null : () => lock(),
                  onConnect: terminal,
                  menuBuilder: hostMenu,
                  onSaved: (host) {
                    reconcileProbes();
                    restartProbe(host);
                  },
                  onImport: () => unawaited(importHosts()),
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
              page(
                _homeVisible,
                HomePage(
                  hosts: repo.hosts,
                  onConnectHost: terminal,
                  onTarget: (target) => unawaited(openTarget(target)),
                  onLocal: local,
                  onSerial: () => unawaited(serial()),
                  onQuickSwitch: () => unawaited(quickSwitch()),
                  entries: homeEntries(),
                  onClear: () => removeRecent(null),
                  newConnectionFocus: _newConnectionFocus,
                ),
              ),
              for (final group in workspaces)
                KeyedSubtree(
                  key: ObjectKey(group),
                  child: page(
                    _sessionsVisible && identical(_workspace, group),
                    ClipRect(
                      child: SlideTransition(
                        key: const Key('session-entry'),
                        position:
                            _sessionsVisible && identical(_workspace, group)
                            ? _sessionOffset
                            : const AlwaysStoppedAnimation(Offset.zero),
                        child: sessionWorkspace(group),
                      ),
                    ),
                  ),
                ),
              if (settingsOpen)
                page(
                  settingsSelected,
                  SettingsPage(
                    key: _settingsKey,
                    repository: repo,
                    initialSection: lastSettingsSection,
                    onSectionChanged: (value) => lastSettingsSection = value,
                    onClose: closeSettings,
                    onChanged: settingsChanged,
                    mcpServer: mcp,
                  ),
                ),
            ],
          ),
        ),
        statusBar(),
      ],
    );
  }

  ButtonStyle get tabButtonStyle => TextButton.styleFrom(
    minimumSize: const Size(0, 40),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  BoxDecoration tabDecoration(bool selected) {
    final colors = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: selected
          ? colors.surfaceContainerHigh
          : colors.surfaceContainerLow,
      border: Border.all(
        color: selected ? colors.primary : colors.outlineVariant,
      ),
      borderRadius: BorderRadius.circular(12),
    );
  }

  Widget libraryTab() => Container(
    key: const Key('library-tab'),
    margin: const EdgeInsets.only(right: 4),
    decoration: tabDecoration(_libraryVisible),
    child: TextButton.icon(
      onPressed: () => openLibrary(section),
      style: tabButtonStyle,
      icon: const Icon(Icons.dns_outlined, size: 18),
      label: Text(context.l10n.workspaceLibraryTab),
    ),
  );

  Widget homeTab() => Container(
    key: const Key('home-tab'),
    margin: const EdgeInsets.only(right: 4),
    decoration: tabDecoration(_homeVisible),
    child: TextButton.icon(
      onPressed: showHome,
      style: tabButtonStyle,
      icon: const Icon(Icons.home_outlined, size: 18),
      label: Text(context.l10n.workspaceHomeTab),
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
        margin: const EdgeInsets.only(right: 4),
        decoration: tabDecoration(selected),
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
                      style: tabButtonStyle,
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
                      height: 3,
                      decoration: BoxDecoration(
                        color: selected && identical(group.focused, tab)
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
      margin: const EdgeInsets.only(right: 4),
      decoration: tabDecoration(settingsSelected),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('settings-tab-select'),
            onPressed: settings,
            style: tabButtonStyle,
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
    if (group.divided && MediaQuery.sizeOf(context).width >= 760) {
      return SplitPane(
        axis: group.axis,
        ratio: group.ratio,
        onRatioChanged: (value) => group.ratio = value,
        first: sessionPane(group.first, divided: true),
        second: sessionPane(group.second!, divided: true),
      );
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
        : view == _View.home
        ? l10n.workspaceStatusHome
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
          canPop: section == _Section.home && !settingsSelected,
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
                        onSettings: () {
                          _scaffoldKey.currentState?.closeDrawer();
                          settings();
                        },
                        onLock: repo.masterPassword == null
                            ? null
                            : () {
                                _scaffoldKey.currentState?.closeDrawer();
                                lock();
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
