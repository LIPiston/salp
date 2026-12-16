import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'appearance.dart';
import 'alert_settings.dart';
import 'duplicate_launch.dart';
import 'forwarding_rule.dart';
import 'file_association.dart';
import 'known_hosts_import.dart';
import 'host_keys.dart';
import 'ssh_key.dart';
import 'system_fonts.dart';
import 'recent_connections.dart';
import 'host.dart';
import 'host_groups.dart';
import 'log_policy.dart';
import 'master_password.dart';
import 'mcp_mode.dart';
import 'session_log.dart';
import 'serial_profile.dart';
import 'script_library.dart';
import 'sensitive_authentication.dart';
import 'vault_cipher.dart';
import '../l10n/localization.dart';
import 'vault_sealer.dart';

class Repository {
  Repository(this.directory, this.key);
  final Directory directory;
  final Uint8List key;
  final hosts = <Host>[];
  String workspaceLayout = 'classic';
  final hostGroups = <String>{};

  /// Connection defaults keyed by full group path; '' is the global scope.
  /// Host inheritedFields distinguish resolved values from explicit overrides.
  final hostGroupDefaults = <String, Map<String, dynamic>>{};
  final recentConnections = <RecentConnection>[];
  final revision = ValueNotifier(0);
  final credentials = <String, Credential>{};
  final knownHosts = <String, String>{};
  final knownHostKeys = <String, String>{};
  final snippets = <String, String>{};
  // Library annotations stay local; legacy snippet sync remains text-compatible.
  final scriptDetails = <String, ScriptDetails>{};
  final serialProfiles = <String, Map<String, dynamic>>{};
  // Listener ports are device-local. Save configuration, never running state;
  // like serial profiles these records are not uploaded by syncEntries().
  final forwardingRules = <ForwardingRule>[];
  final sshKeys = <SavedSshKey>[];
  final savedLogs = <String>{};
  final logComments = <String, String>{};
  final fileAssociations = <FileAssociation>[];
  Map<String, String>? masterPassword;
  // Bootstrap credentials and merge history stay in the OS-key encrypted local vault.
  // Only syncEntries() is eligible for upload.
  Map<String, String> webDav = {};
  Map<String, dynamic> syncBase = {};
  Map<String, dynamic> syncBackup = {};
  String syncEndpoint = '';
  // Binds local sync history to the remote vault's data key. Never uploaded.
  String syncKeyPin = '';
  final mcpAgents = <Map<String, dynamic>>[];
  final hostHighlight = <String, Map<String, dynamic>>{};
  // Built-in NyaTerm category toggles keyed by stable `builtin-*` id.
  // Missing ids mean enabled. Local only; never part of syncEntries().
  final builtinHighlight = <String, bool>{};
  bool highlightEnabled = true;
  List<Map<String, dynamic>> highlightRules = [
    {'pattern': 'ERROR', 'color': 0xffe98686},
    {'pattern': 'WARN', 'color': 0xffe1c480},
  ];
  // Encrypted, device-local notification preferences and history; never synced.
  AlertSettings alertSettings = const AlertSettings();
  final alertHistory = <AlertRecord>[];
  LogPolicy logPolicy = LogPolicy();
  bool startupAuthentication = false;
  // Close-to-tray is a desktop window preference. It stays local and is not
  // part of syncEntries().
  bool closeToTray = false;
  // Login autostart is a local desktop preference. Silent startup is only
  // meaningful while launchOnStartup is true.
  bool launchOnStartup = false;
  bool silentStartup = false;
  // Explicitly saved layouts stay in the local vault, outside syncEntries().
  List<Map<String, dynamic>> workspaceLayouts = [];
  // Repeated-launch handling is also a local desktop window preference.
  bool duplicateLaunchRemember = false;
  DuplicateLaunchChoice? duplicateLaunchChoice;
  // MCP preferences stay local and are never part of syncEntries().
  bool mcpAutoStart = false;
  bool _mcpKeepOnSystemLock = false;
  bool get mcpKeepOnSystemLock => _mcpKeepOnSystemLock;
  Map<String, dynamic> mcpListen = {};
  // One global approval level for every agent. Local only, like the listener.
  McpMode mcpMode = McpMode.approve;
  SensitiveAuthentication sensitiveAuthentication = SensitiveAuthentication();
  int autoLockMinutes = 15;
  bool _locked = false;
  bool get locked => _locked;
  set locked(bool value) {
    if (_locked != value || _systemUnlock != null) setLockState(value);
  }

  int _epoch = 0, _mcpEpoch = 0;
  int get epoch => _epoch;
  set epoch(int value) {
    if (_epoch != value) _mcpEpoch++;
    _epoch = value;
  }

  bool get mcpLocked => locked && _systemUnlock == null;
  int get mcpEpoch => _mcpEpoch;
  Completer<void>? _systemUnlock;

  /// Local authority always expires. Only an uninterrupted, opted-in OS
  /// lock cycle can preserve MCP requests, client IDs and SSH transports.
  void setLockState(bool value, {bool system = false}) {
    final enteringSystemLock =
        value && system && !locked && mcpKeepOnSystemLock;
    final leavingSystemLock = !value && _systemUnlock != null;
    _locked = value;
    _epoch++;
    if (!enteringSystemLock && !leavingSystemLock) _mcpEpoch++;
    _systemUnlock?.complete();
    _systemUnlock = enteringSystemLock ? Completer<void>() : null;
  }

  void checkMcpAuthority(int captured) {
    if (mcpLocked || captured != mcpEpoch) {
      throw LocalizedStateError((l10n) => l10n.repoAuthorityExpired);
    }
  }

  /// Locking dismisses local dialogs. Only a fresh prompt may supply a
  /// decision after unlock. Never retry the operation that requested it.
  Future<T> mcpPrompt<T>(
    Future<T> Function() prompt,
    void Function() authorize,
  ) async {
    while (true) {
      authorize();
      final unlock = _systemUnlock;
      if (unlock != null) {
        await unlock.future;
        continue;
      }
      final local = epoch;
      final decision = await prompt();
      authorize();
      if (local == epoch) return decision;
    }
  }

  /// Published only by the committed real repository, never by an update draft.
  final appearance = ValueNotifier(const AppearanceSettings());
  void checkAuthority(int captured) {
    if (locked || captured != epoch) {
      throw LocalizedStateError((l10n) => l10n.repoAuthorityExpired);
    }
  }

  bool _syncBusy = false;

  /// Shared across service instances: syncing, restoring and rewrapping a
  /// password may never race each other's network or local commits.
  Future<T> withSyncOperation<T>(Future<T> Function() action) async {
    if (_syncBusy) throw LocalizedStateError((l10n) => l10n.repoSyncBusy);
    _syncBusy = true;
    try {
      return await action();
    } finally {
      _syncBusy = false;
    }
  }

  Future<void> _writes = Future.value();
  static Future<Repository> open() async {
    final override = Platform.environment['SALP_DATA_DIR'];
    final directory = override == null
        ? await getApplicationSupportDirectory()
        : Directory(override);
    await directory.create(recursive: true);
    const storage = FlutterSecureStorage();
    const keyName = 'salp.v1.vault-key';
    var encoded = await storage.read(key: keyName);
    if (encoded == null) {
      if (await File('${directory.path}/vault.salp').exists()) {
        throw LocalizedStateError((l10n) => l10n.repoVaultKeyMissing);
      }
      encoded = base64.encode(VaultCipher.randomBytes(32));
      await storage.write(key: keyName, value: encoded);
    }
    final repo = Repository(directory, base64.decode(encoded));
    if (await File('${directory.path}/vault.salp').exists()) {
      await repo.load();
    }
    await SystemFontService.instance.restore([
      repo.appearance.value.uiFontFamily,
      repo.appearance.value.terminalFontFamily,
    ]);
    await SessionLog.pruneTree(
      Directory('${directory.path}/logs'),
      policy: repo.logPolicy,
    );
    return repo;
  }

  Future<void> load() async {
    final file = File('${directory.path}/vault.salp');
    if (!await file.exists()) return;
    final bytes = await file.readAsBytes();
    final data = jsonDecode(
      utf8.decode(VaultCipher().open(bytes, key)),
    ) as Map<String, dynamic>;
    _restore(data);
    // Interrupted deliveries are not retried after restarting the application.
    for (var i = 0; i < alertHistory.length; i++) {
      final record = alertHistory[i];
      alertHistory[i] = record.completed(
        record.desktop == AlertDelivery.pending
            ? AlertDelivery.failed
            : record.desktop,
        record.webhook == AlertDelivery.pending
            ? AlertDelivery.failed
            : record.webhook,
      );
    }
  }

  Map<String, dynamic> _snapshot() => {
    'version': 1,
    'logPolicy': logPolicy.toJson(),
    'alertSettings': alertSettings.toJson(),
    'alertHistory': alertHistory.map((entry) => entry.toJson()).toList(),
    'hosts': hosts.map((h) => h.toJson()).toList(),
    'workspaceLayout': workspaceLayout,
    'hostGroups': hostGroups.toList()..sort(),
    'hostGroupDefaults': hostGroupDefaults,
    'recentConnections': recentConnections.map((r) => r.toJson()).toList(),
    'credentials': credentials.map((k, v) => MapEntry(k, v.toJson())),
    'knownHosts': knownHosts,
    'knownHostKeys': knownHostKeys,
    'snippets': snippets,
    'scriptDetails': scriptDetails.map(
      (key, value) => MapEntry(key, value.toJson()),
    ),
    'serialProfiles': serialProfiles,
    'forwardingRules': forwardingRules.map((rule) => rule.toJson()).toList(),
    'sshKeys': sshKeys.map((key) => key.toJson()).toList(),
    'savedLogs': savedLogs.toList()..sort(),
    'logComments': logComments,
    'fileAssociations': fileAssociations.map((rule) => rule.toJson()).toList(),
    'masterPassword': masterPassword,
    'startupAuthentication': startupAuthentication,
    'closeToTray': closeToTray,
    'launchOnStartup': launchOnStartup,
    'silentStartup': silentStartup,
    'workspaceLayouts': workspaceLayouts,
    'duplicateLaunchRemember': duplicateLaunchRemember,
    'duplicateLaunchChoice': duplicateLaunchChoice?.name,
    'mcpAutoStart': mcpAutoStart,
    'mcpKeepOnSystemLock': mcpKeepOnSystemLock,
    'mcpListen': mcpListen,
    'mcpMode': mcpMode.name,
    'sensitiveAuthentication': sensitiveAuthentication.toJson(),
    'autoLockMinutes': autoLockMinutes,
    'appearance': appearance.value.toJson(),
    'webDav': webDav,
    'syncBase': syncBase,
    'syncBackup': syncBackup,
    'syncEndpoint': syncEndpoint,
    'syncKeyPin': syncKeyPin,
    'mcpAgents': mcpAgents,
    'highlightEnabled': highlightEnabled,
    'hostHighlight': hostHighlight,
    'highlightRules': highlightRules,
    'builtinHighlight': builtinHighlight,
  };

  void _restore(Map<String, dynamic> data) {
    workspaceLayout = data['workspaceLayout'] as String? ?? 'classic';
    final groups = List<String>.from(data['hostGroups'] as List? ?? []);
    for (final path in groups) {
      HostGroups.validatePath(path);
    }
    hostGroups
      ..clear()
      ..addAll(groups);
    hostGroupDefaults
      ..clear()
      ..addAll(
        (data['hostGroupDefaults'] as Map? ?? {}).map((key, value) {
          final path = key as String;
          if (path.isNotEmpty) HostGroups.validatePath(path);
          if (value is! Map) {
            throw const FormatException('Invalid group defaults');
          }
          return MapEntry(path, Map<String, dynamic>.from(value));
        }),
      );
    hosts
      ..clear()
      ..addAll(
        (data['hosts'] as List).map(
          (x) => Host.fromJson(Map<String, dynamic>.from(x as Map)),
        ),
      );
    recentConnections
      ..clear()
      ..addAll(
        (data['recentConnections'] as List? ?? [])
            .map(
              (j) => RecentConnection.fromJson(
                Map<String, dynamic>.from(j as Map),
              ),
            )
            .where((r) => hosts.any((h) => h.id == r.hostId))
            .take(50),
      );
    credentials.clear();
    for (final entry in (data['credentials'] as Map).entries) {
      credentials[entry.key as String] = Credential.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
    }
    knownHosts
      ..clear()
      ..addAll(Map<String, String>.from(data['knownHosts'] as Map));
    knownHostKeys
      ..clear()
      ..addAll(Map<String, String>.from(data['knownHostKeys'] as Map? ?? {}));
    snippets
      ..clear()
      ..addAll(Map<String, String>.from(data['snippets'] as Map? ?? {}));
    scriptDetails
      ..clear()
      ..addAll(
        (data['scriptDetails'] as Map? ?? {}).map(
          (key, value) =>
              MapEntry(key as String, ScriptDetails.fromJson(value as Map)),
        ),
      );
    serialProfiles
      ..clear()
      ..addAll(
        (data['serialProfiles'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, Map<String, dynamic>.from(v as Map)),
        ),
      );
    masterPassword = data['masterPassword'] == null
        ? null
        : Map<String, String>.from(data['masterPassword'] as Map);
    forwardingRules
      ..clear()
      ..addAll(
        (data['forwardingRules'] as List? ?? []).map(
          (value) =>
              ForwardingRule.fromJson(Map<String, dynamic>.from(value as Map)),
        ),
      );
    sshKeys
      ..clear()
      ..addAll(
        (data['sshKeys'] as List? ?? []).map(
          (value) =>
              SavedSshKey.fromJson(Map<String, dynamic>.from(value as Map)),
        ),
      );
    savedLogs
      ..clear()
      ..addAll(
        (data['savedLogs'] as List? ?? []).whereType<String>().take(10000),
      );
    logComments.clear();
    final comments = data['logComments'];
    if (comments is Map) {
      for (final entry in comments.entries.take(10000)) {
        if (entry.key is! String || entry.value is! String) continue;
        final text = (entry.value as String).trim();
        if (text.isNotEmpty && text.length <= 2000) {
          logComments[entry.key as String] = text;
        }
      }
    }
    fileAssociations.clear();
    final associations = data['fileAssociations'];
    if (associations is List) {
      for (final value in associations.take(256)) {
        final rule = FileAssociation.restore(value);
        if (rule == null) continue;
        fileAssociations.removeWhere(
          (existing) => existing.extension == rule.extension,
        );
        fileAssociations.add(rule);
      }
    }
    logPolicy = LogPolicy.fromJson(
      Map<String, dynamic>.from(data['logPolicy'] as Map? ?? {}),
    );
    alertSettings = AlertSettings.restore(data['alertSettings']);
    alertHistory
      ..clear()
      ..addAll(
        (data['alertHistory'] is List ? data['alertHistory'] as List : const [])
            .map(AlertRecord.restore)
            .whereType<AlertRecord>()
            .take(100),
      );
    startupAuthentication = data['startupAuthentication'] == true;
    closeToTray = data['closeToTray'] == true;
    launchOnStartup = data['launchOnStartup'] == true;
    silentStartup = launchOnStartup && data['silentStartup'] == true;
    workspaceLayouts = (data['workspaceLayouts'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    duplicateLaunchRemember = data['duplicateLaunchRemember'] == true;
    duplicateLaunchChoice = duplicateLaunchRemember
        ? duplicateLaunchChoiceFromStorage(data['duplicateLaunchChoice'])
        : null;
    mcpAutoStart = data['mcpAutoStart'] == true;
    final keepOnLock = data['mcpKeepOnSystemLock'] == true;
    if (_mcpKeepOnSystemLock != keepOnLock) {
      _mcpKeepOnSystemLock = keepOnLock;
      _mcpEpoch++;
    }
    mcpListen = Map<String, dynamic>.from(data['mcpListen'] as Map? ?? {})
      // The old independent Origin allowlist is retired; ignore it on read.
      ..remove('allowedOrigins');
    mcpMode = switch (data['mcpMode']) {
      'smart' => McpMode.smart,
      'yolo' => McpMode.yolo,
      _ => McpMode.approve,
    };
    sensitiveAuthentication = SensitiveAuthentication(
      Map<String, dynamic>.from(data['sensitiveAuthentication'] as Map? ?? {}),
    );
    autoLockMinutes = data['autoLockMinutes'] as int? ?? 15;
    appearance.value = AppearanceSettings.fromJson(data['appearance']);
    webDav = Map<String, String>.from(data['webDav'] as Map? ?? {});
    syncBase = Map<String, dynamic>.from(data['syncBase'] as Map? ?? {});
    syncBackup = Map<String, dynamic>.from(data['syncBackup'] as Map? ?? {});
    syncEndpoint = data['syncEndpoint'] as String? ?? '';
    syncKeyPin = data['syncKeyPin'] as String? ?? '';
    hostHighlight
      ..clear()
      ..addAll(
        (data['hostHighlight'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, Map<String, dynamic>.from(v as Map)),
        ),
      );
    highlightEnabled = data['highlightEnabled'] != false;
    if (data['highlightRules'] is List) {
      highlightRules = (data['highlightRules'] as List)
          .map((j) => Map<String, dynamic>.from(j as Map))
          .toList();
    }
    builtinHighlight
      ..clear()
      ..addAll(
        (data['builtinHighlight'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, v == true),
        ),
      );
    mcpAgents
      ..clear()
      ..addAll(
        (data['mcpAgents'] as List? ?? []).map(
          (j) => Map<String, dynamic>.from(j as Map),
        ),
      );
  }

  /// Serialize the entire change, not just writes. Readers retain the last
  /// committed state while a detached draft is being encrypted and flushed.
  /// The callback must be synchronous and must only change its draft.
  Future<void> update(
    void Function(Repository draft) change, {
    int? authority,
    void Function()? authorize,
  }) => _update(change, authority: authority, authorize: authorize);

  /// Shared write pipeline. [allowWhenLocked] is reserved for the local
  /// duplicate-launch window preference (see
  /// [setDuplicateLaunchPreference]); every other caller leaves it false.
  Future<void> _update(
    void Function(Repository draft) change, {
    int? authority,
    void Function()? authorize,
    bool allowWhenLocked = false,
  }) {
    final captured = authority ?? epoch;
    // Keep calling checkAuthority so subclasses that simulate a cancellation
    // still observe each check. Only the locked gate is skipped for the
    // dedicated preference write; a changed epoch is always rejected.
    void check() {
      try {
        checkAuthority(captured);
      } on StateError {
        if (!(allowWhenLocked && locked && captured == epoch)) rethrow;
      }
    }

    final write = _writes.then((_) async {
      check();
      authorize?.call();
      final draft = Repository(directory, key);
      draft._restore(
        jsonDecode(jsonEncode(_snapshot())) as Map<String, dynamic>,
      );
      change(draft);
      draft._resolveHostDefaults();
      _validateKeyReferences(
        draft.hosts,
        draft.credentials,
        draft.sshKeys.map((key) => key.id).toSet(),
      );
      // Silent startup depends on login autostart; a draft can never persist
      // the dependent switch while its parent is off.
      if (!draft.launchOnStartup) draft.silentStartup = false;
      draft.recentConnections.removeWhere(
        (r) => !draft.hosts.any((h) => h.id == r.hostId),
      );
      final data = draft._snapshot();
      final clear = Uint8List.fromList(utf8.encode(jsonEncode(data)));
      // Sealing is CPU-heavy for a real vault; keep it off the UI isolate.
      // Authority is checked again after the await and before rename.
      final bytes = await sealVaultInBackground(clear, key);
      final temporary = File('${directory.path}/vault.pending');
      await temporary.writeAsBytes(bytes, flush: true);
      // No await between authority check, rename and publishing memory: a lock
      // cannot run in the middle of this commit on the Dart event loop.
      try {
        check();
        authorize?.call();
        temporary.renameSync('${directory.path}/vault.salp');
      } catch (_) {
        if (temporary.existsSync()) temporary.deleteSync();
        rethrow;
      }
      _restore(data);
      revision.value++;
    });
    // A failed transaction must not poison the queue or become unhandled here.
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }

  /// Persists the repeated-launch window preference even while the vault is
  /// locked. These two fields only drive local window behavior; they are not
  /// vault secrets and never enter [syncEntries]. The vault key comes from the
  /// OS keystore rather than the master password, so writing them needs no
  /// password. Only the `locked` gate is skipped here: the epoch guard still
  /// rejects a stale update queued across a lock or session change.
  Future<void> setDuplicateLaunchPreference(
    bool remember,
    DuplicateLaunchChoice? choice,
  ) => _update((draft) {
    draft.duplicateLaunchRemember = remember;
    draft.duplicateLaunchChoice = remember ? choice : null;
  }, allowWhenLocked: true);

  /// Persist the dependent login/silent startup pair. The silent value is
  /// forced off whenever the parent switch is off.
  Future<void> setStartupPreference({
    required bool launchOnStartup,
    required bool silentStartup,
    int? authority,
  }) => update((draft) {
    draft.launchOnStartup = launchOnStartup;
    draft.silentStartup = launchOnStartup && silentStartup;
  }, authority: authority);

  /// Persist initial in-memory data. Runtime edits use update() so uncommitted
  /// data is never shared with connections or another pending transaction.
  Future<void> save() {
    final data = jsonDecode(jsonEncode(_snapshot())) as Map<String, dynamic>;
    return update((draft) => draft._restore(data));
  }

  Future<void> setStartupAuthentication(
    bool enabled,
    String password,
    int authority,
  ) async {
    checkAuthority(authority);
    final verifier = masterPassword;
    if (verifier == null || !await MasterPassword.verify(password, verifier)) {
      throw LocalizedStateError((l10n) => l10n.repoWrongMasterPassword);
    }
    checkAuthority(authority);
    await update((draft) {
      if (jsonEncode(draft.masterPassword) != jsonEncode(verifier)) {
        throw LocalizedStateError((l10n) => l10n.repoMasterPasswordChanged);
      }
      draft.startupAuthentication = enabled;
    }, authority: authority);
  }

  bool requiresSensitiveAuthentication(SensitiveAction action) =>
      masterPassword != null && sensitiveAuthentication.requires(action);

  /// The returned guard remains tied to the password, policy and lock epoch
  /// checked here. Asynchronous callers must check it before exposing data.
  Future<void Function()> authorizeSensitive(
    SensitiveAction action, {
    required int authority,
    String? password,
  }) async {
    checkAuthority(authority);
    final verifier = masterPassword == null
        ? null
        : Map<String, String>.from(masterPassword!);
    final policy = jsonEncode(sensitiveAuthentication.toJson());
    final verification = jsonEncode(verifier);
    void check() {
      checkAuthority(authority);
      if (jsonEncode(masterPassword) != verification ||
          jsonEncode(sensitiveAuthentication.toJson()) != policy) {
        throw LocalizedStateError((l10n) => l10n.repoProtectionChanged);
      }
    }

    if (verifier != null && sensitiveAuthentication.requires(action)) {
      if (password == null ||
          !await MasterPassword.verify(password, verifier)) {
        throw LocalizedStateError((l10n) => l10n.repoWrongMasterPassword);
      }
    }
    check();
    return check;
  }

  /// Removes only future-connection trust; active transports keep their own
  /// authenticated connection. Publish the removal only after durable commit.
  Future<void> removeKnownHost(
    String endpoint, {
    required int expectedEpoch,
    required void Function() authorize,
  }) => update(
    (draft) {
      draft.knownHosts.remove(endpoint);
      draft.knownHostKeys.remove(endpoint);
    },
    authority: expectedEpoch,
    authorize: authorize,
  );

  Future<void> importKnownHosts(
    List<KnownHostPin> entries, {
    required Map<String, String?> expected,
    required Set<String> replace,
    required int expectedEpoch,
    required void Function() authorize,
  }) {
    final selected = List<KnownHostPin>.of(entries);
    final baseline = Map<String, String?>.of(expected);
    final replacements = Set<String>.of(replace);
    return update(
      (draft) {
        final endpoints = <String>{};
        for (final entry in selected) {
          final current = draft.knownHosts[entry.endpoint];
          if (!endpoints.add(entry.endpoint) ||
              !baseline.containsKey(entry.endpoint) ||
              current != baseline[entry.endpoint] ||
              (current != null &&
                  current != entry.pin &&
                  !replacements.contains(entry.endpoint))) {
            throw LocalizedStateError((l10n) => l10n.knownImportChanged);
          }
          draft.knownHosts[entry.endpoint] = entry.pin;
          draft.knownHostKeys[entry.endpoint] = entry.publicKey;
        }
      },
      authority: expectedEpoch,
      authorize: authorize,
    );
  }

  KnownHostsExport exportKnownHosts(
    Iterable<String> endpoints, {
    required void Function() authorize,
  }) {
    checkAuthority(epoch);
    authorize();
    return KnownHostsExport.create(endpoints, knownHosts, knownHostKeys);
  }

  /// Cache a verified public key only while it still matches device-local trust.
  /// This never grants trust or changes the pinned fingerprint.
  Future<bool> rememberKnownHostKey(
    KnownHostPin entry, {
    required int expectedEpoch,
    required void Function() authorize,
  }) async {
    checkAuthority(expectedEpoch);
    authorize();
    bool matches(Repository repo) =>
        HostKeyPolicy(repo.knownHosts)
            .matches(entry.endpoint, entry.algorithm, entry.fingerprint);
    if (!matches(this)) return false;
    if (knownHostKeys[entry.endpoint] == entry.publicKey) return true;
    var remembered = false;
    await update(
      (draft) {
        if (matches(draft)) {
          draft.knownHostKeys[entry.endpoint] = entry.publicKey;
          remembered = true;
        }
      },
      authority: expectedEpoch,
      authorize: authorize,
    );
    return remembered;
  }

  Future<void> setSensitiveAuthentication(
    SensitiveAction action,
    bool enabled,
    String password,
    int authority,
  ) async {
    checkAuthority(authority);
    final verifier = masterPassword == null
        ? null
        : Map<String, String>.from(masterPassword!);
    if (verifier == null || !await MasterPassword.verify(password, verifier)) {
      throw LocalizedStateError((l10n) => l10n.repoWrongMasterPassword);
    }
    checkAuthority(authority);
    await update((draft) {
      if (!const DeepCollectionEquality().equals(
        draft.masterPassword,
        verifier,
      )) {
        throw LocalizedStateError((l10n) => l10n.repoMasterPasswordChanged);
      }
      draft.sensitiveAuthentication = draft.sensitiveAuthentication.withAction(
        action,
        enabled,
      );
    }, authority: authority);
  }

  Future<void> setMcpMode(McpMode mode, int authority) async {
    checkAuthority(authority);
    await update((draft) => draft.mcpMode = mode, authority: authority);
  }

  Future<void> setMcpKeepOnSystemLock(
    bool enabled,
    int authority, {
    required void Function() authorize,
  }) => update(
    (draft) => draft._mcpKeepOnSystemLock = enabled,
    authority: authority,
    authorize: authorize,
  );

  /// Persists the MCP auto-start intent together with the non-secret listen
  /// configuration. Non-loopback approval is intentionally not accepted here:
  /// it is only valid for the current start and must be confirmed again.
  Future<void> setMcpStartup(
    bool enabled,
    Map<String, dynamic> listen,
    int authority,
  ) async {
    checkAuthority(authority);
    Map<String, dynamic> normalized;
    try {
      normalized = _validateMcpListen(listen, requireConfig: enabled);
    } on FormatException {
      // Turning auto-start off must never be blocked by a corrupt saved
      // configuration; drop it instead of keeping an unreadable preference.
      if (enabled) rethrow;
      normalized = {};
    }
    await update((draft) {
      draft.mcpAutoStart = enabled;
      draft.mcpListen = normalized;
    }, authority: authority);
  }

  static Map<String, dynamic> _validateMcpListen(
    Map<String, dynamic> listen, {
    required bool requireConfig,
  }) {
    // `allowedOrigins` is accepted only so an old persisted configuration can
    // be rewritten without the retired field. It is never stored again.
    const allowed = {'address', 'port', 'allowedHosts', 'allowedOrigins'};
    if (listen.keys.any((key) => !allowed.contains(key))) {
      throw const FormatException('MCP 监听配置包含不支持字段');
    }
    if (!requireConfig && listen.isEmpty) return {};
    final address = listen['address'];
    final port = listen['port'];
    final hosts = listen['allowedHosts'];
    if (address is! String ||
        address.trim().isEmpty ||
        address != address.trim()) {
      throw const FormatException('MCP 监听地址无效');
    }
    if (port is! int || port < 0 || port > 65535) {
      throw const FormatException('MCP 端口无效');
    }
    if (hosts != null &&
        (hosts is! List || hosts.any((value) => value is! String))) {
      throw const FormatException('MCP 允许主机配置无效');
    }
    return {
      'address': address,
      'port': port,
      'allowedHosts': hosts == null
          ? <String>[]
          : List<String>.from(hosts as List),
    };
  }

  Future<void> upsert(Host host, Credential credential) {
    host.validate();
    return update((draft) {
      final index = draft.hosts.indexWhere((h) => h.id == host.id);
      if (index < 0) {
        draft.hosts.add(host);
      } else {
        draft.hosts[index] = host;
      }
      draft.credentials[host.id] = credential;
    });
  }

  Future<void> recordConnection(String hostId, String kind, {int? authority}) =>
      update((draft) {
        if (!draft.hosts.any((h) => h.id == hostId)) return;
        final previous = draft.recentConnections.firstWhereOrNull(
          (r) => r.hostId == hostId && r.kind == kind,
        );
        draft.recentConnections.removeWhere(
          (r) => r.hostId == hostId && r.kind == kind,
        );
        draft.recentConnections.insert(
          0,
          RecentConnection(
            hostId,
            kind,
            DateTime.now().toUtc(),
            (previous?.count ?? 0) + 1,
          ),
        );
        if (draft.recentConnections.length > 50) {
          draft.recentConnections.removeLast();
        }
      }, authority: authority);

  Future<void> removeRecent(String? id) => update((draft) {
    draft.recentConnections.removeWhere((r) => id == null || r.id == id);
  });

  Future<void> saveSerialProfile(
    String name,
    SerialSettings settings,
    int authority,
  ) async {
    checkAuthority(authority);
    settings.validate();
    final label = name.trim();
    if (label.isEmpty ||
        label.length > 100 ||
        label.contains(RegExp(r'[\x00-\x1f]'))) {
      throw LocalizedFormatException((l10n) => l10n.repoInvalidProfileName);
    }
    await update((draft) {
      if (!draft.serialProfiles.containsKey(label) &&
          draft.serialProfiles.length >= 100) {
        throw LocalizedStateError((l10n) => l10n.repoSerialProfileLimit);
      }
      draft.serialProfiles[label] = settings.toJson();
    }, authority: authority);
  }

  Future<void> removeSerialProfile(String name, int authority) => update(
    (draft) => draft.serialProfiles.remove(name),
    authority: authority,
  );

  Future<void> saveForwardingRule(ForwardingRule rule, int authority) =>
      update((draft) {
        rule.validate();
        if (!draft.hosts.any(
          (host) => host.id == rule.hostId && host.protocol == Protocol.ssh,
        )) {
          throw LocalizedFormatException(
            (l10n) => l10n.forwardingRuleHostMissing,
          );
        }
        final index = draft.forwardingRules.indexWhere(
          (value) => value.id == rule.id,
        );
        if (index < 0) {
          draft.forwardingRules.add(rule);
        } else {
          draft.forwardingRules[index] = rule;
        }
      }, authority: authority);

  Future<void> removeForwardingRule(String id, int authority) => update(
    (draft) => draft.forwardingRules.removeWhere((rule) => rule.id == id),
    authority: authority,
  );

  Future<void> setLogSaved(String path, bool saved, int authority) =>
      update((draft) {
        if (saved) {
          draft.savedLogs.add(path);
        } else {
          draft.savedLogs.remove(path);
        }
      }, authority: authority);

  Future<void> setLogComment(
    String path,
    String comment,
    int authority,
  ) => update((draft) {
    final text = comment.trim();
    if (text.length > 2000) {
      throw LocalizedFormatException((l10n) => l10n.toolsLogsCommentTooLong);
    }
    if (text.isEmpty) {
      draft.logComments.remove(path);
    } else {
      if (!draft.logComments.containsKey(path) &&
          draft.logComments.length >= 10000) {
        throw LocalizedFormatException((l10n) => l10n.toolsLogsCommentLimit);
      }
      draft.logComments[path] = text;
    }
  }, authority: authority);

  Future<void> saveFileAssociation(
    FileAssociation rule,
    int authority, {
    String? replacing,
  }) => update((draft) {
    draft.fileAssociations.removeWhere(
      (value) =>
          value.extension == rule.extension || value.extension == replacing,
    );
    if (draft.fileAssociations.length >= 256) {
      throw const FormatException('Too many file associations');
    }
    draft.fileAssociations.add(rule);
  }, authority: authority);

  Future<void> removeFileAssociation(String extension, int authority) => update(
    (draft) => draft.fileAssociations.removeWhere(
      (rule) => rule.extension == extension,
    ),
    authority: authority,
  );

  Future<void> createHostGroup(String path, int authority) => update((draft) {
    HostGroups.validatePath(path);
    final groups = HostGroups(draft.hosts, paths: draft.hostGroups);
    if (groups.paths.contains(path)) {
      throw LocalizedStateError((l10n) => l10n.hostGroupsExists);
    }
    draft.hostGroups.addAll(HostGroups.ancestors(path));
  }, authority: authority);

  /// Apply a reviewed field patch to a stable set of host ids in one vault
  /// transaction. Null values mean "leave unchanged".
  Future<void> bulkEditHosts(
    Iterable<String> ids, {
    String? name,
    String? username,
    int? port,
    Protocol? protocol,
    String? group,
    List<String>? tags,
    List<String> addTags = const [],
    List<String> removeTags = const [],
    Map<String, Map<String, dynamic>>? expected,
    Map<String, Map<String, dynamic>>? expectedDefaults,
    required int authority,
  }) => update((draft) {
    if (expectedDefaults != null &&
        jsonEncode(expectedDefaults) != jsonEncode(draft.hostGroupDefaults)) {
      throw LocalizedStateError((l10n) => l10n.hostBulkChanged);
    }
    final selected = ids.toSet();
    if (selected.isEmpty ||
        selected.length != ids.length ||
        selected.any((id) => !draft.hosts.any((host) => host.id == id))) {
      throw LocalizedStateError((l10n) => l10n.hostBulkChanged);
    }
    if (group != null && group.isNotEmpty) HostGroups.validatePath(group);
    final removed = Host.normalizeTags(removeTags)
        .map((tag) => tag.toLowerCase())
        .toSet();
    for (var i = 0; i < draft.hosts.length; i++) {
      final host = draft.hosts[i];
      if (!selected.contains(host.id)) continue;
      if (expected != null &&
          jsonEncode(expected[host.id]) != jsonEncode(host.toJson())) {
        throw LocalizedStateError((l10n) => l10n.hostBulkChanged);
      }
      final updated = Host.fromJson({
        ...host.toJson(),
        'name': ?name,
        'username': ?username,
        'port': ?port,
        if (protocol != null) 'protocol': protocol.name,
        'group': ?group,
        'tags': [
          ...(tags ?? host.tags).where(
            (tag) => !removed.contains(tag.toLowerCase()),
          ),
          ...addTags,
        ],
        'inheritedFields': host.inheritedFields
            .where(
              (field) =>
                  !(field == 'username' && username != null) &&
                  !(field == 'port' && port != null) &&
                  !(field == 'protocol' && protocol != null),
            )
            .toList(),
      });
      updated.validate();
      draft.hosts[i] = updated;
    }
  }, authority: authority);

  Map<String, dynamic> inheritedHostDefaults(String group) {
    final result = <String, dynamic>{
      'username': 'root',
      'port': 22,
      'protocol': 'ssh',
    };
    result.addAll(hostGroupDefaults[''] ?? const {});
    if (group.isNotEmpty) {
      for (final path in HostGroups.ancestors(group)) {
        result.addAll(hostGroupDefaults[path] ?? const {});
      }
    }
    return result;
  }

  void _resolveHostDefaults() {
    for (var i = 0; i < hosts.length; i++) {
      final host = hosts[i];
      if (host.inheritedFields.isEmpty) continue;
      final defaults = inheritedHostDefaults(host.group);
      final resolved = Host.fromJson({
        ...host.toJson(),
        for (final field in host.inheritedFields) field: defaults[field],
      });
      resolved.validate();
      hosts[i] = resolved;
    }
  }

  Future<void> setHostGroupDefaults(
    String group,
    Map<String, dynamic> defaults,
    int authority, {
    Map<String, Map<String, dynamic>>? expectedDefaults,
  }) => update((draft) {
    if (expectedDefaults != null &&
        jsonEncode(expectedDefaults) != jsonEncode(draft.hostGroupDefaults)) {
      throw LocalizedStateError((l10n) => l10n.hostBulkChanged);
    }
    if (group.isNotEmpty) {
      HostGroups.validatePath(group);
      if (!HostGroups(
        draft.hosts,
        paths: draft.hostGroups,
      ).paths.contains(group)) {
        throw LocalizedStateError((l10n) => l10n.hostBulkChanged);
      }
    }
    const allowed = {'username', 'port', 'protocol'};
    if (defaults.keys.any((key) => !allowed.contains(key)) ||
        (defaults.containsKey('port') &&
            (defaults['port'] is! int ||
                defaults['port'] < 1 ||
                defaults['port'] > 65535)) ||
        (defaults.containsKey('username') &&
            (defaults['username'] is! String ||
                (defaults['username'] as String).trim().isEmpty)) ||
        (defaults.containsKey('protocol') &&
            !Protocol.values.any((p) => p.name == defaults['protocol']))) {
      throw LocalizedFormatException((l10n) => l10n.hostDefaultsInvalid);
    }
    if (defaults.isEmpty) {
      draft.hostGroupDefaults.remove(group);
    } else {
      draft.hostGroupDefaults[group] = Map<String, dynamic>.from(defaults);
    }
  }, authority: authority);

  /// Publishes the renamed/moved subtree and its hosts in one vault transaction.
  Future<void> relocateHostGroup(
    String source,
    String destination,
    int authority,
  ) => update((draft) {
    HostGroups.validatePath(destination);
    final paths = HostGroups(draft.hosts, paths: draft.hostGroups).paths;
    if (source.isEmpty || !paths.contains(source)) {
      throw LocalizedStateError((l10n) => l10n.hostGroupsChanged);
    }
    if (source == destination) return;
    if (HostGroups.includes(source, destination)) {
      throw LocalizedStateError((l10n) => l10n.hostGroupsCycle);
    }
    if (paths.contains(destination)) {
      throw LocalizedStateError((l10n) => l10n.hostGroupsExists);
    }
    String moved(String path) => '$destination${path.substring(source.length)}';
    final descendants = paths
        .where((path) => HostGroups.includes(source, path))
        .toList();
    draft.hostGroups.addAll(
      HostGroups.ancestors(source).where(HostGroups.isValidPath),
    );
    draft.hostGroups.removeWhere((path) => HostGroups.includes(source, path));
    for (final path in descendants) {
      draft.hostGroups.addAll(HostGroups.ancestors(moved(path)));
    }
    final movedDefaults = <String, Map<String, dynamic>>{};
    for (final path in draft.hostGroupDefaults.keys.toList()) {
      if (HostGroups.includes(source, path)) {
        movedDefaults[moved(path)] = draft.hostGroupDefaults.remove(path)!;
      }
    }
    draft.hostGroupDefaults.addAll(movedDefaults);
    for (var i = 0; i < draft.hosts.length; i++) {
      final host = draft.hosts[i];
      if (HostGroups.includes(source, host.group)) {
        draft.hosts[i] = Host.fromJson({
          ...host.toJson(),
          'group': moved(host.group),
        });
      }
    }
  }, authority: authority);

  Map<String, dynamic> syncEntries() => {
    for (final path in hostGroups) 'group:$path': {'path': path},
    for (final key in sshKeys) 'key:${key.id}': {'sshKey': key.toJson()},
    for (final host in hosts)
      'host:${host.id}': {
        'host': host.toJson(),
        'credential': (credentials[host.id] ?? const Credential()).toJson(),
      },
    for (final entry in snippets.entries) 'snippet:${entry.key}': entry.value,
  };

  static void validateSyncEntries(Map<String, dynamic> entries) {
    final hosts = <String, Host>{};
    final credentials = <String, Credential>{};
    final keys = <String>{};
    if (entries.length > 20000) {
      throw LocalizedFormatException((l10n) => l10n.repoTooManySyncEntries);
    }
    for (final entry in entries.entries) {
      if (entry.key.startsWith('host:')) {
        final value = Map<String, dynamic>.from(entry.value as Map);
        final host = Host.fromJson(
          Map<String, dynamic>.from(value['host'] as Map),
        );
        host.validate();
        if (entry.key != 'host:${host.id}') {
          throw LocalizedFormatException(
            (l10n) => l10n.repoHostIdentityMismatch,
          );
        }
        credentials[host.id] = Credential.fromJson(
          Map<String, dynamic>.from(value['credential'] as Map),
        );
        hosts[host.id] = host;
      } else if (entry.key.startsWith('key:')) {
        final value = Map<String, dynamic>.from(entry.value as Map);
        final key = SavedSshKey.fromJson(
          Map<String, dynamic>.from(value['sshKey'] as Map),
        );
        if (entry.key != 'key:${key.id}' || !keys.add(key.id)) {
          throw LocalizedFormatException((l10n) => l10n.keyLibraryInvalid);
        }
      } else if (entry.key.startsWith('group:')) {
        final value = entry.value;
        if (value is! Map ||
            value['path'] is! String ||
            entry.key != 'group:${value['path']}') {
          throw LocalizedFormatException((l10n) => l10n.hostGroupsInvalid);
        }
        HostGroups.validatePath(value['path'] as String);
      } else if (!entry.key.startsWith('snippet:') || entry.value is! String) {
        throw LocalizedFormatException((l10n) => l10n.repoUnknownSyncEntry);
      }
    }
    _validateKeyReferences(hosts.values, credentials, keys);
    for (final host in hosts.values) {
      if (host.jumpIds.any((id) => !hosts.containsKey(id))) {
        throw LocalizedFormatException((l10n) => l10n.repoMissingJumpHost);
      }
    }
  }

  void _replaceSyncEntries(Map<String, dynamic> entries) {
    hostGroups.clear();
    hosts.clear();
    credentials.clear();
    snippets.clear();
    sshKeys.clear();
    for (final entry in entries.entries) {
      if (entry.key.startsWith('host:')) {
        final value = Map<String, dynamic>.from(entry.value as Map);
        final host = Host.fromJson(
          Map<String, dynamic>.from(value['host'] as Map),
        );
        hosts.add(host);
        credentials[host.id] = Credential.fromJson(
          Map<String, dynamic>.from(value['credential'] as Map),
        );
      } else if (entry.key.startsWith('key:')) {
        final value = Map<String, dynamic>.from(entry.value as Map);
        sshKeys.add(
          SavedSshKey.fromJson(
            Map<String, dynamic>.from(value['sshKey'] as Map),
          ),
        );
      } else if (entry.key.startsWith('group:')) {
        hostGroups.add((entry.value as Map)['path'] as String);
      } else {
        snippets[entry.key.substring('snippet:'.length)] =
            entry.value as String;
      }
    }
  }

  SavedSshKey? sshKey(String id) =>
      sshKeys.where((key) => key.id == id).firstOrNull;

  Credential sshCredential(String hostId) {
    final credential = credentials[hostId] ?? const Credential();
    if (credential.keyId.isEmpty) return credential;
    final key = sshKey(credential.keyId);
    if (key == null ||
        credential.useAgent ||
        credential.privateKey.isNotEmpty ||
        credential.passphrase.isNotEmpty) {
      throw LocalizedStateError((l10n) => l10n.keyLibraryMissing);
    }
    return Credential(
      password: credential.password,
      privateKey: key.privateKey,
      passphrase: key.passphrase,
    );
  }

  static void _validateKeyReferences(
    Iterable<Host> hosts,
    Map<String, Credential> credentials,
    Set<String> keys,
  ) {
    for (final host in hosts) {
      final c = credentials[host.id];
      if (c == null || c.keyId.isEmpty) continue;
      if (!keys.contains(c.keyId) ||
          c.useAgent ||
          c.privateKey.isNotEmpty ||
          c.passphrase.isNotEmpty ||
          (host.protocol != Protocol.ssh && host.protocol != Protocol.mosh)) {
        throw LocalizedFormatException((l10n) => l10n.keyLibraryMissing);
      }
    }
  }

  Future<void> saveSshKey(
    SavedSshKey key,
    int authority, {
    SavedSshKey? expected,
    void Function()? authorize,
  }) => update(
    (draft) {
      final current = draft.sshKey(key.id);
      if ((expected == null && current != null) ||
          (expected != null &&
              (current == null ||
                  !const DeepCollectionEquality().equals(
                    current.toJson(),
                    expected.toJson(),
                  )))) {
        throw LocalizedStateError((l10n) => l10n.keyLibraryChanged);
      }
      draft.sshKeys.removeWhere((value) => value.id == key.id);
      draft.sshKeys.add(key);
    },
    authority: authority,
    authorize: authorize,
  );

  Future<void> removeSshKey(
    String id,
    int authority, {
    void Function()? authorize,
  }) => update(
    (draft) {
      if (draft.hosts.any((host) => draft.credentials[host.id]?.keyId == id)) {
        throw LocalizedStateError((l10n) => l10n.keyLibraryInUse);
      }
      draft.sshKeys.removeWhere((key) => key.id == id);
    },
    authority: authority,
    authorize: authorize,
  );

  Future<void> applySync(
    Map<String, dynamic> entries, {
    required Map<String, dynamic> base,
    required String endpoint,
    required String keyPin,
    required Map<String, dynamic> backup,
    required int authority,
    Map<String, String>? verifier,
    Map<String, dynamic>? expected,
  }) async {
    checkAuthority(authority);
    validateSyncEntries(entries);
    if (keyPin.isNotEmpty && !RegExp(r'^[0-9a-f]{64}$').hasMatch(keyPin)) {
      throw LocalizedFormatException((l10n) => l10n.repoInvalidSyncFingerprint);
    }
    if (endpoint.isEmpty != keyPin.isEmpty) {
      throw LocalizedFormatException((l10n) => l10n.repoSyncIdentityMismatch);
    }
    await update((draft) {
      if (expected != null &&
          !const DeepCollectionEquality().equals(
            expected,
            draft.syncEntries(),
          )) {
        throw LocalizedStateError((l10n) => l10n.repoSyncPreviewOutdated);
      }
      draft._replaceSyncEntries(entries);
      if (verifier != null) draft.masterPassword = verifier;
      draft.syncBase = base;
      draft.syncBackup = backup;
      draft.syncEndpoint = endpoint;
      draft.syncKeyPin = keyPin;
    }, authority: authority);
  }

  /// Restore only the synchronized records. Trust, agents and sync ancestry
  /// remain local; the next remote update still needs a fresh merge preview.
  Future<void> restoreSyncBackup({
    required String version,
    required String password,
    required int authority,
    required Map<String, dynamic> expectedEntries,
    required Map<String, dynamic> expectedBackup,
  }) => withSyncOperation(() async {
    checkAuthority(authority);
    final expected =
        jsonDecode(jsonEncode(expectedEntries)) as Map<String, dynamic>;
    final backup =
        jsonDecode(jsonEncode(expectedBackup)) as Map<String, dynamic>;
    if (!({'local', 'remote', 'undo'}.contains(version) ||
            RegExp(r'^remote:[0-9]+$').hasMatch(version)) ||
        backup[version] is! Map) {
      throw LocalizedFormatException((l10n) => l10n.repoMissingBackup);
    }
    final verifier = masterPassword;
    if (verifier == null || !await MasterPassword.verify(password, verifier)) {
      throw LocalizedStateError((l10n) => l10n.repoWrongMasterPassword);
    }
    checkAuthority(authority);
    final entries = Map<String, dynamic>.from(backup[version] as Map);
    validateSyncEntries(entries);
    await update((draft) {
      const equality = DeepCollectionEquality();
      if (!equality.equals(draft.masterPassword, verifier) ||
          !equality.equals(draft.syncEntries(), expected) ||
          !equality.equals(draft.syncBackup, backup)) {
        throw LocalizedStateError((l10n) => l10n.repoRestorePreviewOutdated);
      }
      draft.syncBackup = {
        ...backup,
        'undo': draft.syncEntries(),
        'restoredAt': DateTime.now().toUtc().toIso8601String(),
      };
      draft._replaceSyncEntries(entries);
    }, authority: authority);
  });

  Host host(String id) => hosts.firstWhere((h) => h.id == id);
}
