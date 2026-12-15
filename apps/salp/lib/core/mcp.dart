import 'mcp_identity.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../l10n/localization.dart';
import 'connection.dart';
import 'host.dart';
import 'repository.dart';
import 'vault_cipher.dart';
import 'mcp_mode.dart';
import 'mcp_operations.dart';
import 'mcp_error.dart';
import 'session_log.dart';

export 'mcp_mode.dart' show McpMode;

part 'mcp_remote.dart';

/// Validated, non-secret MCP listen settings that may be persisted locally.
///
/// The allowed Host headers and Origins are derived from the bind address and
/// the actual listener port. Only non-loopback access host names are supplied
/// by the user; there is no independent Origin allowlist.
class McpListenConfig {
  McpListenConfig._({
    required this.bind,
    required this.port,
    required this.allowedHosts,
    required this.effectiveHosts,
  });

  final InternetAddress bind;
  final int port;

  /// User-supplied access hosts; only meaningful for non-loopback binds.
  final List<String> allowedHosts;

  /// Host names (without port) accepted in the Host header.
  final List<String> effectiveHosts;

  bool get isLoopback => bind.isLoopback;

  Map<String, dynamic> toJson() => {
    'address': bind.address,
    'port': port,
    'allowedHosts': [...allowedHosts],
  };
}

class McpAgent {
  McpAgent(this.id, this.name, this.token, this.hostIds);

  /// Marker stored in the host scope that authorizes every current and future
  /// host. It must be the only entry when present.
  static const allHosts = 'ALL';

  factory McpAgent.create(String name, List<String> hosts) {
    validateHosts(hosts);
    return McpAgent(
      Host.newId(),
      name,
      base64Url.encode(VaultCipher.randomBytes(32)),
      [...hosts],
    );
  }

  final String id, name, token;
  final List<String> hostIds;

  /// Authorization compares strings only. [allHosts] is special here and is
  /// never looked up in the host table.
  bool allowsHost(String hostId) =>
      hostIds.contains(allHosts) || hostIds.contains(hostId);

  static void validateHosts(List<String> hosts) {
    if (hosts.contains(allHosts) && hosts.length != 1) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorHostScopeMixed);
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'token': token,
    'hosts': hostIds,
  };

  /// Migrates old records by keeping id/name/token/hosts and ignoring the
  /// removed per-agent `mode` field. A missing or empty hosts list means no
  /// host access, never all hosts.
  factory McpAgent.fromJson(Map<String, dynamic> j) {
    final hosts = List<String>.from(j['hosts'] as List? ?? const []);
    validateHosts(hosts);
    return McpAgent(
      j['id'] as String,
      j['name'] as String,
      j['token'] as String,
      hosts,
    );
  }
}

class McpApproval {
  const McpApproval(
    this.agent,
    this.host,
    this.operation,
    this.sessionId,
    this.bytes,
  );
  final McpAgent agent;
  final Host host;
  final String operation;
  final String? sessionId;
  final Uint8List? bytes;
  String get exactDisplay => bytes == null
      ? operation
      : bytes!
            .map(
              (b) => b >= 32 && b <= 126 && b != 92
                  ? String.fromCharCode(b)
                  : '\\x${b.toRadixString(16).padLeft(2, '0')}',
            )
            .join();
}

class _OwnedSession {
  _OwnedSession(
    this.owner,
    this.hostId,
    this.session,
    this.authority,
    Repository repo,
    Host host,
  ) : generation = session.input.sessionGeneration,
      transport = session.ssh,
      signature = _signature(repo, host);
  final String owner, hostId;
  final int authority, generation;
  final String signature;
  final Object? transport;
  final createdAt = DateTime.now().toUtc();
  DateTime lastUsedAt = DateTime.now().toUtc();
  static String _signature(Repository repo, Host host) => jsonEncode([
    for (final h in [...host.jumpIds.map(repo.host), host])
      [h.id, h.protocol.name, h.endpoint, h.username, h.jumpIds],
  ]);
  bool contextMatches(Repository repository, Host host) =>
      authority == repository.mcpEpoch &&
      generation == session.input.sessionGeneration &&
      identical(transport, session.ssh) &&
      host.jumpIds.every((id) => repository.hosts.any((h) => h.id == id)) &&
      signature == _signature(repository, host);
  final TerminalSession session;
  final operations = McpOperations();
  bool busy = false;
  Future<void> close() async {
    operations.close();
    await session.close();
  }
}

class _AuditContext {
  String approver = 'none';
}

class _AuditRun {
  _AuditRun(this.log);
  final SessionLog log;
  bool failed = false;

  bool append(Map<String, dynamic> row) {
    if (failed) return false;
    try {
      if (!log.file.existsSync() || !log.append(jsonEncode(row), flush: true)) {
        failed = true;
      }
    } catch (_) {
      failed = true;
    }
    return !failed;
  }

  Future<void> close() async {
    failed = true;
    await log.close();
  }
}

class McpServer extends ChangeNotifier {
  McpServer(
    this.repository, {
    required this.approve,
    required this.openSession,
  });
  final Repository repository;
  final Future<bool> Function(McpApproval) approve;
  final Future<TerminalSession> Function(Host, String, void Function())
  openSession;
  HttpServer? _server;
  _AuditRun? _audit;
  bool _starting = false;
  Completer<void>? _retryWait;
  Future<void>? _closing;
  Future<void>? _closed;
  final _sessions = <String, _OwnedSession>{};
  final _requests = <String, _RemoteRequest>{};
  final _connectionFailures =
      <
        String,
        ({int authority, String state, Map<String, dynamic> error, DateTime at})
      >{};
  final _clients =
      <String, ({McpClientIdentity identity, String token, int authority})>{};
  final _revoked = <String>{};
  int _inflight = 0, _opening = 0;
  int _epoch = 0;
  String _url = '';
  Set<String> _allowedAuthorities = {}, _allowedOrigins = {};
  static const defaultPort = 7789;
  String get url => running ? _url : '';
  bool get running => _server != null;

  /// Completes when the current [close] call finishes, or with the result of
  /// the most recent completed [close] call when none is in flight.
  ///
  /// Releasing the listener, audit log or owned sessions can fail. This future
  /// then completes with that error instead of reporting a successful release,
  /// and a later read observes the same failed attempt. A failed attempt is
  /// terminal: the handles are detached before the asynchronous release, so a
  /// later [close] cannot retry them and returns the same failure. Callers that
  /// must know whether cleanup succeeded have to await it and handle the error.
  /// `running == false` only means new requests are refused.
  Future<void> get closed => _closing ?? _closed ?? Future<void>.value();

  Future<void> start({
    int port = defaultPort,
    String address = '127.0.0.1',
    List<String> allowedHosts = const [],
    bool confirmedNonLoopback = false,
  }) async {
    if (Platform.isAndroid) {
      throw UnsupportedError(appStrings.mcpErrorAndroidUnsupported);
    }
    if (_server != null || _starting || _closing != null) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorAlreadyRunning);
    }
    final bind = InternetAddress.tryParse(address);
    if (bind == null || port < 0 || port > 65535) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorInvalidListen);
    }
    if (!bind.isLoopback && !confirmedNonLoopback) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorNonLoopbackConfirmation);
    }
    final config = validateListen(
      address: address,
      port: port,
      allowedHosts: allowedHosts,
    );
    final hosts = config.effectiveHosts;
    final epoch = ++_epoch, authority = repository.mcpEpoch;
    repository.checkMcpAuthority(authority);
    _closed = null;
    _starting = true;
    void check() {
      repository.checkMcpAuthority(authority);
      if (_epoch != epoch) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorStartCancelled);
      }
    }

    try {
      for (var attempt = 0; ; attempt++) {
        _AuditRun? audit;
        HttpServer? listener;
        try {
          final directory = Directory('${repository.directory.path}/mcp-audit');
          await directory.create(recursive: true);
          check();
          await SessionLog.prune(directory);
          final files = await directory
              .list(followLinks: false)
              .where((e) => e is File && e.path.endsWith('.salp-log'))
              .cast<File>()
              .toList();
          files.sort((a, b) => a.path.compareTo(b.path));
          var total = 0;
          for (final file in files) {
            total += await file.length();
          }
          while (total > 19 * 1024 * 1024 && files.isNotEmpty) {
            check();
            final file = files.removeAt(0);
            final size = await file.length();
            await file.delete();
            total -= size;
          }
          check();
          audit = _AuditRun(
            await SessionLog.start(
              directory,
              repository.key,
              maxBytes: 1024 * 1024,
            ),
          );
          check();
          listener = await HttpServer.bind(bind, port);
          check();
          _allowedAuthorities = {
            for (final h in hosts) _authority(h, listener.port),
          };
          _allowedOrigins = {
            for (final authority in _allowedAuthorities) 'http://$authority',
          };
          _url = 'http://${_authority(hosts.first, listener.port)}/mcp';
          _audit = audit;
          _server = listener;
          listener.listen((request) => _handle(request, epoch));
          break;
        } catch (error) {
          await listener?.close(force: true);
          await audit?.close();
          check();
          if (attempt >= 3 ||
              (error is! SocketException && error is! FileSystemException)) {
            rethrow;
          }
          // Retry startup I/O only, never authenticated MCP operations.
          await _waitToRetry(Duration(seconds: 1 << attempt));
          check();
        }
      }
    } finally {
      _starting = false;
    }
    notifyListeners();
  }

  Future<void> _waitToRetry(Duration delay) async {
    final wait = _retryWait = Completer<void>();
    final timer = Timer(delay, wait.complete);
    try {
      await wait.future;
    } finally {
      timer.cancel();
      _retryWait = null;
    }
  }

  static McpListenConfig validateListen({
    required String address,
    required int port,
    List<String> allowedHosts = const [],
  }) {
    final bind = InternetAddress.tryParse(address);
    if (bind == null || port < 0 || port > 65535) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorInvalidListen);
    }
    final wildcard = bind.rawAddress.every((byte) => byte == 0);
    late final List<String> hosts;
    if (bind.isLoopback) {
      // Loopback equivalents are derived, not configured. The actual port is
      // appended when the listener has bound.
      hosts = [
        bind.address,
        if (bind.address != 'localhost') 'localhost',
        if (!bind.address.contains(':') && bind.address != '127.0.0.1')
          '127.0.0.1',
        if (bind.address.contains(':') && bind.address != '::1') '::1',
      ];
    } else if (wildcard) {
      // A wildcard bind has no usable host name of its own. The request Host
      // header must match the actual access address entered by the user.
      if (allowedHosts.isEmpty) {
        throw LocalizedFormatException((l10n) => l10n.mcpErrorAllowedHosts);
      }
      hosts = [...allowedHosts];
    } else {
      hosts = {bind.address, ...allowedHosts}.toList();
    }
    if (hosts.length > 16 || hosts.any((h) => !_validHost(h))) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorAllowedHosts);
    }
    return McpListenConfig._(
      bind: bind,
      port: port,
      allowedHosts: [...allowedHosts],
      effectiveHosts: hosts,
    );
  }

  static String _authority(String host, int port) =>
      '${host.contains(':') ? '[$host]' : host}:$port';

  static bool _validHost(String host) {
    final ip = InternetAddress.tryParse(host);
    if (ip != null) {
      return ip.rawAddress.any((b) => b != 0) &&
          !ip.isMulticast &&
          host == ip.address;
    }
    if (host.length > 253 || host != host.toLowerCase()) return false;
    return host
        .split('.')
        .every(
          (label) =>
              label.isNotEmpty &&
              label.length <= 63 &&
              RegExp(r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$').hasMatch(label),
        );
  }

  bool _equal(String a, String b) {
    final x = utf8.encode(a), y = utf8.encode(b);
    var difference = x.length ^ y.length;
    for (var i = 0; i < x.length && i < y.length; i++) {
      difference |= x[i] ^ y[i];
    }
    return difference == 0;
  }

  McpAgent? _authenticate(String authorization) {
    for (final json in repository.mcpAgents) {
      late final McpAgent agent;
      try {
        agent = McpAgent.fromJson(json);
      } on FormatException {
        // A corrupt or mixed-ALL record must not authorize anything.
        continue;
      } on TypeError {
        // A record with missing or wrongly typed fields must not authorize
        // anything either; skip it instead of failing the request.
        continue;
      }
      if (!_revoked.contains(agent.id) &&
          agent.token.length >= 16 &&
          _equal(authorization, 'Bearer ${agent.token}')) {
        return agent;
      }
    }
    return null;
  }

  void _check(
    McpAgent agent,
    int authority,
    int serverEpoch, {
    bool allowLocked = false,
  }) {
    if (repository.mcpLocked && !allowLocked) {
      throw McpRemoteError(
        'SALP_LOCKED',
        appStrings.mcpErrorLocked,
        requiresUserAction: true,
      );
    }
    if (repository.mcpEpoch != authority) {
      throw McpRemoteError(
        'SESSION_CONTEXT_CHANGED',
        appStrings.mcpErrorLocked,
      );
    }
    if (!running || serverEpoch != _epoch) {
      throw McpRemoteError('MCP_UNAVAILABLE', appStrings.mcpErrorStopped);
    }
    if (_authenticate('Bearer ${agent.token}')?.id != agent.id) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorAgentRevoked);
    }
  }

  void _reply(HttpRequest request, int status, Map<String, dynamic> value) {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.headers.set('cache-control', 'no-store');
    request.response.write(jsonEncode(value));
    unawaited(request.response.close().catchError((Object _) {}));
  }

  Future<void> _handle(HttpRequest request, int serverEpoch) async {
    if (!running || serverEpoch != _epoch) {
      _reply(request, 503, {'error': appStrings.mcpErrorStopped});
      return;
    }
    final agent = _authenticate(request.headers.value('authorization') ?? '');
    if (agent == null) {
      _reply(request, 401, {'error': appStrings.mcpErrorUnauthorized});
      return;
    }
    final authority = repository.mcpEpoch;

    final requestHost = request.headers.value('host');
    final origin = request.headers.value('origin');
    if (!_allowedAuthorities.contains(requestHost) ||
        (origin != null && !_allowedOrigins.contains(origin))) {
      _reply(request, 403, {'error': appStrings.mcpErrorHostOrigin});
      return;
    }
    if (request.method != 'POST' ||
        request.uri.path != '/mcp' ||
        request.uri.hasQuery) {
      _reply(request, 404, {'error': appStrings.mcpErrorNoEndpoint});
      return;
    }
    if (_inflight >= 16) {
      _reply(request, 429, {'error': appStrings.mcpErrorTooManyRequests});
      return;
    }
    _inflight++;
    Object? id;
    try {
      _check(agent, authority, serverEpoch, allowLocked: true);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in request.timeout(const Duration(seconds: 10))) {
        if (bytes.length + chunk.length > 128 * 1024) {
          throw LocalizedFormatException(
            (l10n) => l10n.mcpErrorRequestTooLarge,
          );
        }
        bytes.add(chunk);
      }
      final body =
          jsonDecode(utf8.decode(bytes.takeBytes())) as Map<String, dynamic>;
      id = body['id'];
      if (body['jsonrpc'] != '2.0' ||
          (id != null && id is! String && id is! num)) {
        throw LocalizedFormatException((l10n) => l10n.mcpErrorInvalidJsonRpc);
      }
      _check(agent, authority, serverEpoch, allowLocked: true);
      final method = body['method'];
      final contextId = request.headers.value('Mcp-Session-Id');
      var identity = McpClientIdentity(
        agent.id,
        McpClientIdentity.clean(agent.name),
        agentName: McpClientIdentity.clean(agent.name),
      );
      if (contextId != null && method != 'initialize') {
        final client = _clients[contextId];
        if (client == null ||
            client.identity.agentId != agent.id ||
            client.token != agent.token ||
            client.authority != authority) {
          throw McpRemoteError(
            'SESSION_CONTEXT_CHANGED',
            appStrings.mcpErrorClientContextExpired,
          );
        }
        identity = client.identity;
      }
      if (method == 'notifications/initialized') {
        request.response.statusCode = 202;
        await request.response.close();
        return;
      }
      Object result;
      if (method == 'initialize') {
        _clients.removeWhere((_, c) => c.authority != authority);
        if (_clients.length >= 256) {
          throw LocalizedStateError((l10n) => l10n.mcpErrorClientContextLimit);
        }
        final params = body['params'];
        final info = params is Map ? params['clientInfo'] : null;
        final name = McpClientIdentity.clean(info is Map ? info['name'] : null);
        final version = McpClientIdentity.clean(
          info is Map ? info['version'] : null,
          limit: 32,
        );
        final id = base64Url.encode(VaultCipher.randomBytes(32));
        identity = McpClientIdentity(
          agent.id,
          name.isEmpty ? McpClientIdentity.clean(agent.name) : name,
          version: version,
          contextId: id,
          agentName: McpClientIdentity.clean(agent.name),
        );
        _clients[id] = (
          identity: identity,
          token: agent.token,
          authority: authority,
        );
        request.response.headers.set('Mcp-Session-Id', id);
        result = {
          'protocolVersion':
              params is Map && params['protocolVersion'] == '2025-06-18'
              ? '2025-06-18'
              : '2025-03-26',
          'capabilities': {'tools': {}},
          'serverInfo': {'name': 'salp', 'version': '0.1.0'},
        };
      } else if (method == 'ping') {
        result = <String, dynamic>{};
      } else if (method == 'tools/list') {
        result = {'tools': _tools};
      } else if (method == 'tools/call') {
        final params = Map<String, dynamic>.from(body['params'] as Map);
        final value = await _auditedCall(
          agent,
          params['name'] as String,
          Map<String, dynamic>.from(params['arguments'] as Map? ?? {}),
          authority,
          serverEpoch,
          identity,
        );
        _check(agent, authority, serverEpoch, allowLocked: true);
        result = {
          if (value is Map<String, dynamic>) 'structuredContent': value,
          'content': [
            {'type': 'text', 'text': jsonEncode(value)},
          ],
        };
      } else {
        throw LocalizedStateError((l10n) => l10n.mcpErrorUnsupportedMethod);
      }
      _check(agent, authority, serverEpoch, allowLocked: true);
      _reply(request, 200, {'jsonrpc': '2.0', 'id': id, 'result': result});
    } catch (e) {
      final message = repository.mcpLocked || repository.mcpEpoch != authority
          ? appStrings.mcpErrorLocked
          : e is StateError
          ? e.message.toString()
          : e is FormatException
          ? e.message
          : appStrings.mcpErrorOperationFailed;
      _reply(request, 200, {
        'jsonrpc': '2.0',
        'id': id,
        'error': {
          'code': -32000,
          'message': message,
          'data': e is McpRemoteError
              ? e.toJson()
              : {
                  'code': e is FormatException || e is TypeError
                      ? 'INVALID_ARGUMENT'
                      : 'OPERATION_FAILED',
                  'message': message,
                  'retryable': false,
                  'requiresUserAction': false,
                },
        },
      });
    } finally {
      _inflight--;
    }
  }

  Future<Object> _auditedCall(
    McpAgent agent,
    String tool,
    Map<String, dynamic> args,
    int authority,
    int serverEpoch,
    McpClientIdentity identity,
  ) async {
    _check(
      agent,
      authority,
      serverEpoch,
      allowLocked: _remoteTools.contains(tool),
    );
    // High-level requests own their audit lifecycle, including deferred results.
    if (_remoteTools.contains(tool)) {
      return _remoteCall(agent, tool, args, authority, serverEpoch, identity);
    }
    final allowedTool = {
      'hosts_list',
      'terminal_open',
      'terminal_read',
      'terminal_write',
      'terminal_close',
      ..._structuredTools,
      ..._remoteTools,
    }.contains(tool);
    final owned = _sessions[args['sessionId']];
    final target = tool == 'terminal_open' || _remoteTools.contains(tool)
        ? args['hostId']
        : owned?.hostId;
    // Only record a host that really exists in the vault (or is the host of
    // the caller's own session), so caller-supplied names never reach audit.
    final knownTarget =
        target is String &&
        agent.allowsHost(target) &&
        (target == owned?.hostId ||
            repository.hosts.any((host) => host.id == target));
    final context = _AuditContext();
    final timer = Stopwatch()..start();
    final id = Host.newId();
    Map<String, dynamic> row(String result) => {
      'requestId': id,
      'agentId': agent.id,
      'hostId': knownTarget ? target : null,
      'operation': allowedTool ? tool : 'unknown',
      'result': result,
      'approver': context.approver,
      'elapsedMs': timer.elapsedMilliseconds,
    };
    // No input, output, remote paths, credentials or caller-supplied names.
    final audit = _audit;
    if (audit?.append(row('started')) != true) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorAuditUnavailable);
    }
    var outcome = 'failed_or_unknown';
    try {
      final result = await _call(
        agent,
        tool,
        args,
        authority,
        serverEpoch,
        context,
        identity,
      );
      outcome = 'completed';
      return result;
    } finally {
      // Keep the original run even if the service stopped/restarted while
      // awaiting approval. Missing completion leaves the started row unknown.
      audit!.append(row(outcome));
    }
  }

  Future<Object> _call(
    McpAgent agent,
    String tool,
    Map<String, dynamic> args,
    int authority,
    int serverEpoch,
    _AuditContext audit,
    McpClientIdentity identity,
  ) async {
    final localEpoch = repository.epoch;
    final localOnly = tool.startsWith('terminal_') || tool.startsWith('sftp_');
    void check() {
      _check(agent, authority, serverEpoch);
      if (localOnly && (repository.locked || repository.epoch != localEpoch)) {
        throw McpRemoteError(
          repository.locked ? 'SALP_LOCKED' : 'SESSION_CONTEXT_CHANGED',
          appStrings.mcpErrorLocked,
          requiresUserAction: true,
        );
      }
    }

    check();
    if (tool == 'hosts_list') {
      return repository.hosts
          .where((h) => agent.allowsHost(h.id))
          .map(
            (h) => {'id': h.id, 'name': h.label, 'protocol': h.protocol.name},
          )
          .take(200)
          .toList();
    }
    final id = args['sessionId'] as String?;
    final owned = id == null ? null : _sessions[id];
    final hostId = tool == 'terminal_open'
        ? args['hostId'] as String?
        : owned?.hostId;
    if (hostId == null ||
        !agent.allowsHost(hostId) ||
        (id != null && owned?.owner != agent.id)) {
      if (id != null) {
        final isHostId =
            agent.allowsHost(id) &&
            repository.hosts.any((host) => host.id == id);
        throw McpRemoteError(
          'SESSION_NOT_FOUND',
          isHostId
              ? '此 ID 是 hostId，不是 sessionId；请先用 session_ensure 获取 sessionId'
              : 'sessionId 不存在或不可访问；请用 session_ensure 获取当前 agent 的会话',
        );
      }
      throw McpRemoteError('HOST_NOT_FOUND', appStrings.mcpErrorScope);
    }
    if (!repository.hosts.any((host) => host.id == hostId)) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorScope);
    }
    final host = repository.host(hostId);
    if (tool != 'terminal_close' &&
        owned != null &&
        !owned.contextMatches(repository, host)) {
      throw McpRemoteError(
        'SESSION_CONTEXT_CHANGED',
        appStrings.mcpErrorSessionChanged,
      );
    }
    if (owned != null) owned.lastUsedAt = DateTime.now().toUtc();
    if (host.protocol != Protocol.ssh && host.protocol != Protocol.mosh) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorProtocol);
    }
    final session = owned?.session;
    final generation = session?.input.generation;
    final interaction = session?.interactionEpoch;
    void checkSession() {
      check();
      if (_authenticate('Bearer ${agent.token}')?.allowsHost(hostId) != true) {
        throw McpRemoteError('HOST_NOT_FOUND', appStrings.mcpErrorScope);
      }
      if (session != null &&
          (session.closed ||
              session.input.generation != generation ||
              session.interactionEpoch != interaction)) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorSessionChanged);
      }
    }

    final structured = _structuredTools.contains(tool);
    Uint8List? payload;
    if (structured) {
      if (host.protocol != Protocol.ssh || owned == null) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorStructuredNeedsSsh);
      }
      final allowed = <String>{
        'sessionId',
        ...switch (tool) {
          'exec_start' => ['command'],
          'exec_read' => [
            'commandId',
            'offset',
            'stdoutOffset',
            'stderrOffset',
            'version',
          ],
          'exec_close' => ['commandId'],
          'sftp_batch' => ['operations'],
          'sftp_upload_begin' => [
            'path',
            'pathBase64',
            'size',
            'sha256',
            'overwrite',
          ],
          'sftp_upload_chunk' => ['uploadId', 'offset', 'base64'],
          'sftp_upload_finish' || 'sftp_upload_abort' => ['uploadId'],
          _ => [
            'path',
            'pathBase64',
            if (tool == 'sftp_rename') ...['destination', 'destinationBase64'],
            if (tool == 'sftp_write') 'base64',
            if (tool == 'sftp_write' || tool == 'sftp_rename') 'overwrite',
            if (tool == 'sftp_remove') 'directory',
            if (tool == 'sftp_read' || tool == 'sftp_list') 'offset',
            if (tool == 'sftp_read') 'length',
          ],
        },
      };
      if (args.keys.any((k) => !allowed.contains(k))) {
        throw LocalizedFormatException((l10n) => l10n.mcpErrorUnsupportedArgs);
      }
      if (tool == 'exec_read' &&
          args['version'] != null &&
          (args['version'] is! int || !{1, 2}.contains(args['version']))) {
        throw McpRemoteError('INVALID_ARGUMENT', 'version 必须为 1 或 2');
      }
      if (tool == 'sftp_batch') {
        McpOperations.batchOperations(args);
      } else if (tool.startsWith('sftp_') &&
          (!tool.startsWith('sftp_upload_') || tool == 'sftp_upload_begin')) {
        McpOperations.remotePath(args, 'path');
      }
      if (tool == 'sftp_rename') McpOperations.remotePath(args, 'destination');
      if ({'sftp_write', 'sftp_rename', 'sftp_upload_begin'}.contains(tool)) {
        McpOperations.overwriteChoice(args);
      }
      final approvalArgs = owned.operations.approvalArguments(tool, args);
      final keys = approvalArgs.keys.toList()..sort();
      payload = Uint8List.fromList(
        utf8.encode(jsonEncode({for (final k in keys) k: approvalArgs[k]})),
      );
    }
    if (tool == 'terminal_write') {
      payload = base64.decode(args['base64'] as String);
      if (payload.isEmpty || payload.length > 65536) {
        throw LocalizedFormatException((l10n) => l10n.mcpErrorInputSize);
      }
    }
    if (![
          'terminal_open',
          'terminal_read',
          'terminal_write',
          'terminal_close',
        ].contains(tool) &&
        !structured) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorToolMissing);
    }
    final mode = repository.mcpMode;
    final needsApproval =
        mode == McpMode.approve ||
        (mode == McpMode.smart &&
            !{
              'terminal_read',
              'exec_read',
              'sftp_stat',
              'sftp_list',
              'sftp_read',
            }.contains(tool));
    if (needsApproval && repository.locked) {
      throw McpRemoteError(
        'APPROVAL_REQUIRED',
        '请解锁后在 Salp 窗口审批请求',
        requiresUserAction: true,
      );
    }
    if (needsApproval &&
        !await approve(McpApproval(agent, host, tool, id, payload))
            .timeout(const Duration(minutes: 2), onTimeout: () => false)) {
      throw McpRemoteError(
        'APPROVAL_DENIED',
        appStrings.mcpErrorNotApproved,
        requiresUserAction: true,
      );
    }
    audit.approver = needsApproval
        ? 'human'
        : mode == McpMode.yolo
        ? 'yolo'
        : 'read_rule';
    checkSession();
    if (structured) {
      if (owned!.busy) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorSessionBusy);
      }
      owned.busy = true;
      try {
        final value = await owned.operations.call(
          tool,
          args,
          session!,
          authority,
          checkSession,
          identity: identity,
        );
        return tool == 'exec_read'
            ? {'sessionId': id, 'commandId': args['commandId'], ...value}
            : value;
      } finally {
        owned.busy = false;
      }
    }
    if (tool == 'terminal_open') {
      _sessions.removeWhere((_, value) {
        if (!value.session.closed) return false;
        value.operations.close();
        return true;
      });
      if (_sessions.length + _opening >= 16) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorSessionLimit);
      }
      _opening++;
      try {
        final opened = await openSession(
          host,
          '${identity.display} · ${host.label}',
          check,
        );
        try {
          check();
        } catch (_) {
          await opened.close();
          rethrow;
        }
        final sessionId = Host.newId();
        _sessions[sessionId] = _OwnedSession(
          agent.id,
          host.id,
          opened,
          authority,
          repository,
          host,
        );
        return {
          'sessionId': sessionId,
          'status': opened.status,
          if (opened.error != null) 'error': opened.error,
        };
      } finally {
        _opening--;
      }
    }
    if (tool == 'terminal_read') {
      final output = session!.terminal.buffer.getText();
      final offset = (args['offset'] as int? ?? 0).clamp(0, output.length);
      final end = (offset + 32768).clamp(0, output.length);
      return {
        'text': output.substring(offset, end),
        'nextOffset': end,
        'truncated': end < output.length,
        'status': session.status,
        'untrusted': true,
      };
    }
    if (tool == 'terminal_write') {
      if (!session!.connected) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorNotConnected);
      }
      final inputEpoch = ++session.interactionEpoch;
      final record = session.executions.beginInteractive(
        utf8.decode(payload!, allowMalformed: true),
        identity,
      );
      // Reserve the visible region before the write reaches the transport so
      // the remote echo and output extend it. Alt-buffer programs own the
      // screen, so no region is reserved there.
      if (!session.terminal.isUsingAltBuffer) {
        record.reserveRegion(
          session.terminal.mainBuffer,
          session.writeExecution,
        );
      }
      try {
        await session.input.send(
          payload,
          generation!,
          authorize: () {
            check();
            if (session.interactionEpoch != inputEpoch) {
              throw LocalizedStateError((l10n) => l10n.mcpErrorApprovalChanged);
            }
          },
        );
        check();
        record.markSent();
        return {
          'status':
              'Submitted to the transport; read the remote result separately',
        };
      } catch (_) {
        record.finish(interrupted: true);
        record.invalidateRegion();
        if (identical(session.executions.activeInteractive, record)) {
          session.executions.endInteractive(interrupted: true);
        }
        rethrow;
      }
    }
    await owned!.close();
    _sessions.remove(id);
    return {'closed': true};
  }

  Future<void> revoke(String id) async {
    // Deny immediately, even while encrypted persistence or socket close waits.
    _revoked.add(id);
    _clients.removeWhere((_, c) => c.identity.agentId == id);
    for (final request in _requests.values.where(
      (r) => r.owner == id && r.pending,
    )) {
      if (!request.cancelled.isCompleted) request.cancelled.complete();
      unawaited(request.opening?.close() ?? Future<void>.value());
    }
    _requests.removeWhere((_, r) => r.owner == id);
    _connectionFailures.removeWhere((key, _) => key.startsWith('$id/'));
    final sessions = _sessions.values.where((s) => s.owner == id).toList();
    _sessions.removeWhere((_, s) => s.owner == id);
    notifyListeners();
    await Future.wait<void>([
      repository.update(
        (draft) => draft.mcpAgents.removeWhere((a) => a['id'] == id),
      ),
      ...sessions.map((owned) => owned.close()),
    ]);
  }

  Future<void> close() {
    if (_closing != null) return _closing!;
    if (_closed != null) return _closed!;
    _epoch++;
    final retry = _retryWait;
    if (retry != null && !retry.isCompleted) retry.complete();
    final server = _server, audit = _audit;
    final sessions = _sessions.values.toList();
    final opening = <TerminalSession>[];
    for (final request in _requests.values) {
      if (request.pending && !request.cancelled.isCompleted) {
        request.cancelled.complete();
      }
      if (request.opening != null) opening.add(request.opening!);
    }
    _requests.clear();
    _connectionFailures.clear();
    _server = null;
    _audit = null;
    _sessions.clear();
    _clients.clear();
    final closing = Future.wait<void>([
      if (server != null) server.close(force: true).then<void>((_) {}),
      if (audit != null) audit.close(),
      ...sessions.map((owned) => owned.close()),
      ...opening.map((session) => session.close()),
    ]).then<void>((_) {});
    final tracked = closing.whenComplete(() {
      _closing = null;
      notifyListeners();
    });
    _closing = tracked;
    // Keep the completed future so a late caller awaiting `closed` (or a
    // repeat close) still observes completion instead of hanging on a torn
    // down server. `start` clears it when resources are opened again.
    _closed = tracked;
    return tracked;
  }
}

const _structuredTools = {
  'exec_start',
  'exec_read',
  'exec_close',
  'sftp_stat',
  'sftp_list',
  'sftp_read',
  'sftp_write',
  'sftp_mkdir',
  'sftp_rename',
  'sftp_remove',
  'sftp_batch',
  'sftp_upload_begin',
  'sftp_upload_chunk',
  'sftp_upload_finish',
  'sftp_upload_abort',
};

final _tools = [
  for (final name in _remoteTools)
    {
      'name': name,
      'description': switch (name) {
        'session_status' => 'Inspect an authorized host and optionally its dedicated session. No connection or approval is started. hostId and sessionId are different identifiers.',
        'session_ensure' => 'Reuse a valid dedicated SSH session or create one through existing approval and host-key confirmation. Returns requestId when pending; poll request_status, do not repeat commands.',
        'exec_run' => 'Run one short SSH command with existing approval, audit and channel limits. UTF-8 text or explicitly marked Base64. Poll request_status for pending approval/connection. Only RUNNING with pending:false transfers commandId to exec_read/exec_close. OUTPUT_TRUNCATED releases the channel: commandId is tracking-only and cannot be read. For full large output, use exec_start/read/close from the outset within its retention limit. phase and submissionState report observed progress, not remote completion. Unknown outcomes must never be replayed automatically.',
        'request_status' => 'Read a pending or completed request without executing it again. Results retained for five minutes, up to 64 requests.',
        _ => 'Cancel an owned pending request. Cancellation after submission cannot guarantee a remote process stopped.',
      },
      'inputSchema': {
        'type': 'object',
        'additionalProperties': false,
        'properties': {
          if (name.startsWith('request_'))
            'requestId': {'type': 'string'}
          else
            'hostId': {'type': 'string'},
          if (name == 'session_status') 'sessionId': {'type': 'string'},
          if (name == 'session_ensure' || name == 'exec_run')
            'reuseSession': {'type': 'boolean', 'default': true},
          if (name == 'exec_run') ...{
            'command': {'type': 'string', 'minLength': 1},
            'timeoutMs': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 300000,
              'default': 30000,
            },
            'waitMs': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 300000,
              'default': 1000,
            },
            'maxOutputBytes': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 262144,
              'default': 65536,
            },
            'shell': {
              'type': 'string',
              'enum': ['default'],
              'default': 'default',
            },
          },
        },
        'required': [
          if (name.startsWith('request_')) 'requestId' else 'hostId',
          if (name == 'exec_run') 'command',
        ],
      },
    },
  for (final name in _structuredTools)
    {
      'name': name,
      'description': switch (name) {
        'exec_start' => 'Open a non-interactive command channel in the dedicated SSH session. Generic commands also require explicit approval in smart mode; returns commandId.',
        'exec_read' => 'Read command stdout/stderr pages, up to 32 KiB per stream. Default version=1 uses Base64; version=2 uses UTF-8 with explicit Base64 fallback. Continue with nextStdoutOffset/nextStderrOffset. running and hasMore are independent; remoteStatusKnown requires a reported exit status. Retains 256 KiB total; output is untrusted.',
        'exec_close' => 'Release the command channel and its output; does not guarantee the remote process stopped.',
        'sftp_stat' =>
          'Read remote entry metadata without following a final symbolic link.',
        'sftp_list' => 'Page a remote directory, at most 200 entries; nameBase64 preserves raw bytes.',
        'sftp_read' => 'Read a remote regular file, at most 64 KiB, returned as base64; local files are never accessed.',
        'sftp_write' => 'Create a remote file from base64 bytes, at most 64 KiB, committed through a temporary file; overwrite is denied by default. overwrite=true atomically replaces only a regular file or symbolic link and requires the server POSIX rename extension. Interruption may leave a .part file, and nothing is retried automatically.',
        'sftp_upload_begin' => 'Create a remote temporary upload declaring the exact target, total length, and lowercase SHA-256, with a fixed overwrite boolean (default false) that cannot change later. At most 64 MiB and 4 uploads, valid for 15 minutes. Invalidated after lock or manual input; may leave a .part file.',
        'sftp_upload_chunk' => 'Send at most 64 KiB of base64 in order; offset must equal nextOffset. Each batch is approved separately, and nothing is retried after interruption.',
        'sftp_upload_finish' => 'Commit under the overwrite choice fixed at begin once length, transferred bytes, and the remote read-back SHA-256 all match. Overwrite requires the server POSIX rename extension and only regular files or symbolic links. Verification can take up to 10 minutes and cannot rule out a remote administrator change afterward.',
        'sftp_upload_abort' => 'Explicitly delete this upload temporary path; the final target is never deleted.',
        'sftp_mkdir' => 'Create the specified remote directory.',
        'sftp_rename' => 'Move one exact remote path; overwrite is denied by default. overwrite=true atomically replaces only a regular file or symbolic link, requires the server POSIX rename extension, and nothing is retried automatically.',
        'sftp_batch' => 'Move or remove 1-100 exact targets in order with one batch approval. Each move may set its own overwrite boolean (default false); atomic overwrite requires the server POSIX rename extension and only regular files or symbolic links. Stops on failure or an unknown outcome, returns the completed count, and nothing is retried automatically.',
        _ => 'Remove one exact remote entry; directory=true removes only an empty directory and never recurses.',
      },
      'inputSchema': {
        'type': 'object',
        'properties': {
          'sessionId': {'type': 'string'},
          if (name == 'exec_start') 'command': {'type': 'string'},
          if (name == 'exec_read' || name == 'exec_close')
            'commandId': {'type': 'string'},
          if (name.startsWith('sftp_') &&
              name != 'sftp_batch' &&
              (!name.startsWith('sftp_upload_') ||
                  name == 'sftp_upload_begin')) ...{
            'path': {'type': 'string'},
            'pathBase64': {'type': 'string'},
          },
          if (name == 'sftp_rename') ...{
            'destination': {'type': 'string'},
            'destinationBase64': {'type': 'string'},
          },
          if (name == 'sftp_write' || name == 'sftp_upload_chunk')
            'base64': {'type': 'string'},
          if ({'sftp_write', 'sftp_rename', 'sftp_upload_begin'}.contains(name))
            'overwrite': {'type': 'boolean', 'default': false},
          if (name == 'sftp_upload_begin') ...{
            'size': {'type': 'integer', 'minimum': 0, 'maximum': 67108864},
            'sha256': {'type': 'string', 'pattern': r'^[0-9a-f]{64}$'},
          },
          if (name.startsWith('sftp_upload_') && name != 'sftp_upload_begin')
            'uploadId': {'type': 'string'},
          if (name == 'sftp_batch')
            'operations': {
              'type': 'array',
              'minItems': 1,
              'maxItems': 100,
              'items': {
                'type': 'object',
                'additionalProperties': false,
                'properties': {
                  'operation': {
                    'type': 'string',
                    'enum': ['rename', 'remove'],
                  },
                  'path': {'type': 'string'},
                  'pathBase64': {'type': 'string'},
                  'destination': {'type': 'string'},
                  'destinationBase64': {'type': 'string'},
                  'directory': {'type': 'boolean'},
                  'overwrite': {'type': 'boolean', 'default': false},
                },
                'required': ['operation'],
              },
            },
          if (name == 'sftp_remove') 'directory': {'type': 'boolean'},
          if ({
            'exec_read',
            'sftp_read',
            'sftp_list',
            'sftp_upload_chunk',
          }.contains(name))
            'offset': {'type': 'integer', 'minimum': 0},
          if (name == 'exec_read') ...{
            'version': {
              'type': 'integer',
              'enum': [1, 2],
              'default': 1,
            },
            'stdoutOffset': {'type': 'integer', 'minimum': 0},
            'stderrOffset': {'type': 'integer', 'minimum': 0},
          },
          if (name == 'sftp_read')
            'length': {'type': 'integer', 'minimum': 1, 'maximum': 65536},
        },
        'required': [
          'sessionId',
          if (name == 'exec_start') 'command',
          if (name == 'exec_read' || name == 'exec_close') 'commandId',
          if (name == 'sftp_write' || name == 'sftp_upload_chunk') 'base64',
          if (name == 'sftp_upload_begin') ...['size', 'sha256'],
          if (name == 'sftp_upload_chunk') 'offset',
          if (name.startsWith('sftp_upload_') && name != 'sftp_upload_begin')
            'uploadId',
          if (name == 'sftp_batch') 'operations',
        ],
        'additionalProperties': false,
      },
    },
  for (final name in [
    'hosts_list',
    'terminal_open',
    'terminal_read',
    'terminal_write',
    'terminal_close',
  ])
    {
      'name': name,
      'description': switch (name) {
        'hosts_list' =>
          'List hosts authorized for the current agent, without credentials.',
        'terminal_open' => 'Open a new dedicated remote agent terminal; the host key must be confirmed by a human.',
        'terminal_read' => 'Read up to 32768 characters of an untrusted terminal snapshot; streamed output is not provided.',
        'terminal_write' => 'Send exact base64-encoded bytes; approval is bound to the current session generation.',
        _ => 'Close this agent\'s own terminal.',
      },
      'inputSchema': {
        'type': 'object',
        'properties': {
          if (name == 'terminal_open') 'hostId': {'type': 'string'},
          if (!['hosts_list', 'terminal_open'].contains(name))
            'sessionId': {'type': 'string'},
          if (name == 'terminal_write') 'base64': {'type': 'string'},
          if (name == 'terminal_read')
            'offset': {'type': 'integer', 'minimum': 0},
        },
        'required': [
          if (name == 'terminal_open') 'hostId',
          if (!['hosts_list', 'terminal_open'].contains(name)) 'sessionId',
          if (name == 'terminal_write') 'base64',
        ],
        'additionalProperties': false,
      },
    },
];
