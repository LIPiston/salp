part of 'mcp.dart';

class _RemoteRequest {
  _RemoteRequest(
    this.owner,
    this.hostId,
    this.authority,
    this.serverEpoch,
    this.tool,
    this.args,
  );
  final String id = Host.newId();
  final String owner, hostId, tool;
  final int authority, serverEpoch;
  final Map<String, dynamic> args;
  final createdAt = DateTime.now().toUtc();
  DateTime? completedAt;
  final cancelled = Completer<void>();
  final ready = Completer<void>();
  Map<String, dynamic>? _result, approval;
  Map<String, dynamic>? get result => _result;
  set result(Map<String, dynamic>? value) {
    _result = value;
    if (value != null) completedAt ??= DateTime.now().toUtc();
    if (value != null && !ready.isCompleted) ready.complete();
  }

  TerminalSession? opening;
  String _state = 'CONNECTING';
  String get state => _state;
  set state(String value) {
    _state = value;
    if (value.startsWith('WAITING_') && !ready.isCompleted) ready.complete();
  }

  bool get pending => result == null;
  Map<String, dynamic> snapshot() => {
    'version': 2,
    'requestId': id,
    'pending': pending,
    'hostId': hostId,
    if (result != null)
      ...result!
    else ...{
      'ok': false,
      'state': state,
      'status': state == 'WAITING_APPROVAL'
          ? 'APPROVAL_REQUIRED'
          : state == 'CONNECTED'
          ? 'RUNNING'
          : 'SESSION_UNAVAILABLE',
      'requiresUserAction': state.startsWith('WAITING_'),
      if (state != 'CONNECTED')
        'error': McpRemoteError(
          state == 'WAITING_APPROVAL'
              ? 'APPROVAL_REQUIRED'
              : state == 'WAITING_HOST_KEY_CONFIRMATION'
              ? 'HOST_KEY_CONFIRMATION_REQUIRED'
              : state == 'WAITING_AUTHENTICATION'
              ? 'SSH_AUTH_REQUIRED'
              : 'SESSION_CONNECTING',
          '使用 request_status 查询此请求；不要重复提交命令',
          requiresUserAction: state.startsWith('WAITING_'),
        ).toJson(),
      if (approval != null) 'approval': approval,
      if (state.startsWith('WAITING_'))
        'userAction': {
          'type': state == 'WAITING_APPROVAL'
              ? 'APPROVE_REQUEST'
              : state == 'WAITING_HOST_KEY_CONFIRMATION'
              ? 'CONFIRM_HOST_KEY'
              : 'AUTHENTICATE',
          'message': state == 'WAITING_APPROVAL'
              ? '请在 Salp 窗口审批请求'
              : state == 'WAITING_HOST_KEY_CONFIRMATION'
              ? '请在 Salp 窗口确认主机密钥'
              : '请在 Salp 窗口完成 SSH 认证',
        },
    },
  };
}

const _remoteTools = {
  'session_status',
  'session_ensure',
  'exec_run',
  'request_status',
  'request_cancel',
};

extension _RemoteServer on McpServer {
  McpRemoteError _remoteError(Object error) => error is McpRemoteError
      ? error
      : McpRemoteError(
          error is FormatException || error is TypeError
              ? 'INVALID_ARGUMENT'
              : 'REMOTE_PROCESS_STATUS_UNKNOWN',
          error is FormatException || error is TypeError
              ? '参数不符合工具 schema'
              : '操作失败，远程执行状态可能未知；不要自动重放命令',
        );

  Host _remoteHost(McpAgent agent, Object? id) {
    final current = _authenticate('Bearer ${agent.token}');
    if (id is! String ||
        current?.allowsHost(id) != true ||
        !repository.hosts.any((h) => h.id == id)) {
      throw McpRemoteError('HOST_NOT_FOUND', '主机不存在或不在当前 agent 授权范围');
    }
    final host = repository.host(id);
    if (host.protocol != Protocol.ssh) {
      throw McpRemoteError('SSH_REQUIRED', '此接口需要专用 SSH 会话');
    }
    return host;
  }

  Map<String, dynamic> _sessionStatus(McpAgent agent, Host host, String? id) {
    final entry = id == null
        ? _sessions.entries
              .where(
                (e) => e.value.owner == agent.id && e.value.hostId == host.id,
              )
              .lastOrNull
        : _sessions.entries
              .where(
                (e) =>
                    e.key == id &&
                    e.value.owner == agent.id &&
                    e.value.hostId == host.id,
              )
              .firstOrNull;
    final owned = entry?.value;
    final session = owned?.session;
    String state = 'DISCONNECTED';
    McpRemoteError? error;
    if (repository.mcpLocked) {
      state = 'LOCKED';
      error = McpRemoteError(
        'SALP_LOCKED',
        '请解锁 Salp',
        requiresUserAction: true,
      );
    } else if (id != null && owned == null) {
      state = 'STALE';
      error = McpRemoteError(
        'SESSION_NOT_FOUND',
        'sessionId 不存在或不属于此主机；hostId 不能作为 sessionId',
        retryable: true,
      );
    } else if (owned != null && !owned.contextMatches(repository, host)) {
      state = 'STALE';
      error = McpRemoteError(
        'SESSION_CONTEXT_CHANGED',
        '旧会话上下文已改变，请重新建立专用 SSH 会话',
        retryable: true,
      );
    } else if (session != null) {
      state = session.closed
          ? 'CLOSED'
          : session.connected
          ? 'CONNECTED'
          : session.phase == TerminalConnectionPhase.connecting
          ? 'CONNECTING'
          : session.phase == TerminalConnectionPhase.failed
          ? switch (session.connectionFailureCode) {
              'SSH_AUTH_FAILED' => 'AUTH_FAILED',
              'HOST_KEY_CONFIRMATION_REQUIRED' =>
                'WAITING_HOST_KEY_CONFIRMATION',
              _ => 'NETWORK_ERROR',
            }
          : 'STALE';
      if (state != 'CONNECTED' && state != 'CONNECTING') {
        error = McpRemoteError(
          session.connectionFailureCode ?? 'SESSION_STALE',
          state == 'WAITING_HOST_KEY_CONFIRMATION'
              ? '请在 Salp 窗口确认主机密钥；保存后显式重建会话'
              : '会话不可用，请检查 Salp 中的连接状态',
          retryable: state == 'STALE' || state == 'CLOSED',
          requiresUserAction:
              state == 'WAITING_HOST_KEY_CONFIRMATION' ||
              state == 'AUTH_FAILED',
        );
      }
    } else if (id == null) {
      final failure = _connectionFailures['${agent.id}/${host.id}'];
      if (failure != null && failure.authority == repository.mcpEpoch) {
        state = failure.state;
        error = McpRemoteError(
          failure.error['code'] as String,
          failure.error['message'] as String,
          requiresUserAction: failure.error['requiresUserAction'] == true,
        );
      }
    }
    return {
      'version': 2,
      'hostId': host.id,
      'sessionId': entry?.key ?? id,
      'state': state,
      'hostName': host.label,
      'username': host.username,
      'protocol': host.protocol.name,
      'createdAt': owned?.createdAt.toIso8601String(),
      'lastUsedAt': owned?.lastUsedAt.toIso8601String(),
      'lastError': error?.toJson(),
      'requiresUserAction': error?.requiresUserAction ?? false,
      'userAction': error?.requiresUserAction == true
          ? {
              'type': state == 'LOCKED'
                  ? 'UNLOCK_SALP'
                  : state == 'WAITING_HOST_KEY_CONFIRMATION'
                  ? 'CONFIRM_HOST_KEY'
                  : 'CHECK_SSH_AUTH',
              'message': error!.message,
            }
          : null,
      'reusable': state == 'CONNECTED',
      'commandLimit': 16,
      'commandCount': owned?.operations.commandCount ?? 0,
      'commandIds': owned?.operations.commandIds ?? <String>[],
    };
  }

  Future<Object> _remoteCall(
    McpAgent agent,
    String tool,
    Map<String, dynamic> args,
    int authority,
    int serverEpoch,
    McpClientIdentity identity,
  ) async {
    try {
      _check(agent, authority, serverEpoch, allowLocked: true);
      _requests.removeWhere(
        (_, r) =>
            r.completedAt != null &&
            DateTime.now().difference(r.completedAt!) >
                const Duration(minutes: 5),
      );
      final allowed = switch (tool) {
        'request_status' || 'request_cancel' => {'requestId'},
        'session_status' => {'hostId', 'sessionId'},
        'session_ensure' => {'hostId', 'reuseSession'},
        _ => {
          'hostId',
          'command',
          'timeoutMs',
          'maxOutputBytes',
          'waitMs',
          'shell',
          'reuseSession',
        },
      };
      if (args.keys.any((k) => !allowed.contains(k))) {
        throw McpRemoteError('INVALID_ARGUMENT', '存在不支持的参数');
      }
      if (tool == 'request_status' || tool == 'request_cancel') {
        final request = _requests[args['requestId']];
        if (request == null || request.owner != agent.id) {
          throw McpRemoteError('REQUEST_NOT_FOUND', '请求不存在或已过期');
        }
        _remoteHost(agent, request.hostId);
        if (request.authority != authority ||
            request.serverEpoch != serverEpoch) {
          throw McpRemoteError('SESSION_CONTEXT_CHANGED', '请求上下文已失效，禁止重放命令');
        }
        if (repository.mcpLocked) {
          throw McpRemoteError(
            'SALP_LOCKED',
            '请解锁 Salp',
            requiresUserAction: true,
          );
        }
        if (tool == 'request_cancel' && request.pending) {
          request.cancelled.complete();
          request.result = {
            'ok': false,
            'status': 'UNKNOWN',
            'error': McpRemoteError(
              'REQUEST_CANCELLED',
              '请求已取消；已提交命令的远程状态可能未知',
            ).toJson(),
          };
          await request.opening?.close();
        }
        return request.snapshot();
      }
      final host = _remoteHost(agent, args['hostId']);
      final status = _sessionStatus(agent, host, args['sessionId'] as String?);
      if (tool == 'session_status') {
        if (args['sessionId'] == null && !repository.mcpLocked) {
          final pending = _requests.values
              .where(
                (r) =>
                    r.owner == agent.id &&
                    r.hostId == host.id &&
                    r.pending &&
                    r.authority == authority,
              )
              .firstOrNull;
          if (pending != null) return {...status, ...pending.snapshot()};
        }
        return status;
      }
      if (repository.mcpLocked) {
        return {
          'ok': false,
          'status': 'SESSION_UNAVAILABLE',
          ...status,
          'error': status['lastError'],
        };
      }
      if (args['reuseSession'] != null && args['reuseSession'] is! bool ||
          args['shell'] != null && args['shell'] != 'default') {
        throw McpRemoteError(
          'INVALID_ARGUMENT',
          '仅支持 shell=default，reuseSession 必须为布尔值',
        );
      }
      if (tool == 'exec_run') McpOperations.validateRun(args);
      final pending = _requests.values
          .where(
            (r) =>
                r.owner == agent.id &&
                r.hostId == host.id &&
                r.pending &&
                r.authority == authority,
          )
          .firstOrNull;
      if (pending != null) {
        if (tool == 'session_ensure') return pending.snapshot();
        throw McpRemoteError(
          'SESSION_BUSY',
          '此主机有待处理请求，请使用 request_status 查询，勿重复提交',
        );
      }
      if (tool == 'session_ensure' &&
          status['reusable'] == true &&
          args['reuseSession'] != false) {
        return {'ok': true, 'created': false, 'reused': true, ...status};
      }
      if (_requests.length >= 64) {
        throw McpRemoteError('REQUEST_LIMIT', '待处理或保留的请求已达 64 个');
      }
      final request = _RemoteRequest(
        agent.id,
        host.id,
        authority,
        serverEpoch,
        tool,
        Map<String, dynamic>.from(args),
      );
      _requests[request.id] = request;
      unawaited(_performRemote(request, agent, host, identity));
      // Short commands complete in one call. User-action states wake this
      // immediately, while a slow connection never holds HTTP indefinitely.
      await request.ready.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
      return request.snapshot();
    } catch (e) {
      return {
        'version': 2,
        'ok': false,
        'status': 'SESSION_UNAVAILABLE',
        'error': _remoteError(e).toJson(),
      };
    }
  }

  Future<void> _performRemote(
    _RemoteRequest request,
    McpAgent agent,
    Host host,
    McpClientIdentity identity,
  ) async {
    final audit = _audit;
    final timer = Stopwatch()..start();
    var approver = 'none';
    var phase = 'preflight', submissionState = 'not_submitted';
    late final signature = _OwnedSession._signature(repository, host);
    final existing = request.args['reuseSession'] == false
        ? null
        : _sessions.values
              .where(
                (s) =>
                    s.owner == agent.id &&
                    s.hostId == host.id &&
                    s.contextMatches(repository, host) &&
                    s.session.connected &&
                    !s.session.closed,
              )
              .lastOrNull;
    final generation = existing?.session.input.sessionGeneration;
    final interaction = existing?.session.interactionEpoch;
    bool append(String result) =>
        audit?.append({
          'requestId': request.id,
          'agentId': agent.id,
          'hostId': host.id,
          'operation': request.tool,
          'result': result,
          'approver': approver,
          'elapsedMs': timer.elapsedMilliseconds,
        }) ==
        true;
    void check() {
      _check(agent, request.authority, request.serverEpoch);
      if (request.cancelled.isCompleted || !request.pending) {
        throw McpRemoteError('REQUEST_CANCELLED', '请求已取消');
      }
      final current = _remoteHost(agent, host.id);
      if (_OwnedSession._signature(repository, current) != signature ||
          existing != null &&
              (existing.session.closed ||
                  existing.session.input.sessionGeneration != generation ||
                  existing.session.interactionEpoch != interaction ||
                  !existing.contextMatches(repository, current))) {
        throw McpRemoteError('SESSION_CONTEXT_CHANGED', '审批绑定的主机或会话已改变，命令不会重放');
      }
    }

    try {
      if (!append('started')) {
        throw McpRemoteError('AUDIT_UNAVAILABLE', '审计不可用，未执行操作');
      }
      check();
      final mode = repository.mcpMode;
      if (mode != McpMode.yolo) {
        phase = 'approval';
        request.state = 'WAITING_APPROVAL';
        request.approval = {
          'agentId': agent.id,
          'agentName': identity.display,
          'hostId': host.id,
          'hostName': host.label,
          'command': request.args['command'],
          'type': request.tool,
          'cancellable': true,
        };
        final approved = await Future.any<bool>([
          repository.mcpPrompt(
            () => approve(
              McpApproval(
                agent,
                host,
                request.tool,
                null,
                Uint8List.fromList(utf8.encode(jsonEncode(request.args))),
              ),
            ),
            check,
          ),
          request.cancelled.future.then((_) => false),
        ]).timeout(const Duration(minutes: 2), onTimeout: () => false);
        check();
        if (!approved) {
          throw McpRemoteError(
            'APPROVAL_DENIED',
            '用户拒绝审批或审批已过期',
            requiresUserAction: true,
          );
        }
        approver = 'human';
      } else {
        approver = 'yolo';
      }
      phase = 'connection';
      request.state = 'CONNECTING';
      request.approval = null;
      final ensured = await _ensureRemoteSession(
        request,
        agent,
        host,
        identity,
        check,
      );
      check();
      if (request.tool == 'session_ensure') {
        request.result = {'ok': true, ...ensured};
      } else {
        phase = 'command_start';
        final id = ensured['sessionId'] as String;
        request.state = 'CONNECTED';
        final owned = _sessions[id]!;
        final generation = owned.session.input.sessionGeneration;
        final interaction = owned.session.interactionEpoch;
        void authorize() {
          check();
          if (!owned.contextMatches(repository, host) ||
              owned.session.closed ||
              generation != owned.session.input.sessionGeneration ||
              interaction != owned.session.interactionEpoch) {
            throw McpRemoteError('SESSION_CONTEXT_CHANGED', '会话上下文已变化，命令不会重放');
          }
        }

        if (owned.busy) throw McpRemoteError('SESSION_BUSY', '会话正忙');
        owned.busy = true;
        try {
          submissionState = 'unknown';
          final value = await owned.operations.run(
            request.args,
            owned.session,
            request.authority,
            authorize,
            identity: identity,
          );
          if (!request.cancelled.isCompleted) {
            request.result = {...value, 'hostId': host.id, 'sessionId': id};
          }
        } finally {
          owned.busy = false;
          if (request.args['reuseSession'] == false &&
              request.result?['status'] != 'RUNNING') {
            _sessions.remove(id);
            await owned.close();
          }
        }
      }
      append(request.result?['ok'] == true ? 'completed' : 'failed_or_unknown');
    } catch (e) {
      final error = _remoteError(e);
      final state = switch (error.code) {
        'SSH_AUTH_FAILED' => 'AUTH_FAILED',
        'HOST_KEY_CONFIRMATION_REQUIRED' => 'WAITING_HOST_KEY_CONFIRMATION',
        'SSH_NETWORK_ERROR' => 'NETWORK_ERROR',
        'SALP_LOCKED' => 'LOCKED',
        'SESSION_CONTEXT_CHANGED' => 'STALE',
        _ => request.state,
      };
      request.result ??= {
        'ok': false,
        'created': false,
        'reused': false,
        'status': 'SESSION_UNAVAILABLE',
        'state': state,
        if (request.tool == 'exec_run') ...{
          'phase': phase,
          'submissionState': submissionState,
        },
        'error': error.toJson(),
      };
      append('failed_or_unknown');
    } finally {
      if (!request.ready.isCompleted) request.ready.complete();
    }
  }

  Future<Map<String, dynamic>> _ensureRemoteSession(
    _RemoteRequest request,
    McpAgent agent,
    Host host,
    McpClientIdentity identity,
    void Function() check,
  ) async {
    final status = _sessionStatus(agent, host, null);
    if (status['reusable'] == true && request.args['reuseSession'] != false) {
      final owned = _sessions[status['sessionId']]!;
      owned.lastUsedAt = DateTime.now().toUtc();
      return {'created': false, 'reused': true, ...status};
    }
    final blocked = {
      'WAITING_HOST_KEY_CONFIRMATION',
      'AUTH_FAILED',
      'CONNECTING',
    };
    if (blocked.contains(status['state']) &&
        (request.args['reuseSession'] != false ||
            status['state'] == 'CONNECTING')) {
      throw McpRemoteError(
        status['lastError']?['code'] as String? ?? 'SESSION_CONNECTING',
        '请在 Salp 中处理现有连接；不会自动重复连接',
        requiresUserAction: true,
      );
    }
    final stale = _sessions.entries
        .where(
          (e) =>
              e.value.owner == agent.id &&
              e.value.hostId == host.id &&
              (!e.value.session.connected ||
                  request.args['reuseSession'] == false ||
                  !e.value.contextMatches(repository, host)),
        )
        .toList();
    for (final entry in stale) {
      _sessions.remove(entry.key);
      await entry.value.close();
      check();
    }
    if (_sessions.length + _opening >= 16) {
      throw McpRemoteError('SESSION_LIMIT', '专用会话已达 16 个');
    }
    _opening++;
    TerminalSession? opened, observed;
    void Function()? listener;
    try {
      // A zone-local observer preserves the legacy opener signature and exposes
      // host-key/auth progress before the connection future completes.
      final connected = await runZoned<Future<TerminalSession>>(
        () => openSession(host, '${identity.display} · ${host.label}', check),
        zoneValues: {
          mcpSessionObserver: (TerminalSession session) {
            observed = session;
            request.opening = session;
            listener = () {
              if (!request.pending ||
                  session.phase != TerminalConnectionPhase.connecting) {
                return;
              }
              request.state = session.waitingHostKey
                  ? 'WAITING_HOST_KEY_CONFIRMATION'
                  : session.waitingAuthentication
                  ? 'WAITING_AUTHENTICATION'
                  : 'CONNECTING';
            };
            session.addListener(listener!);
          },
        },
      );
      opened = connected;
      check();
      if (!connected.connected || connected.closed) {
        throw McpRemoteError(
          connected.connectionFailureCode ?? 'SSH_NETWORK_ERROR',
          'SSH 会话未建立，请查看 Salp 连接状态',
          requiresUserAction: {
            'HOST_KEY_CONFIRMATION_REQUIRED',
            'SSH_AUTH_FAILED',
          }.contains(connected.connectionFailureCode),
        );
      }
      final id = Host.newId();
      _sessions[id] = _OwnedSession(
        agent.id,
        host.id,
        connected,
        repository.mcpEpoch,
        repository,
        host,
      );
      _connectionFailures.remove('${agent.id}/${host.id}');
      return {
        'created': true,
        'reused': false,
        ..._sessionStatus(agent, host, id),
      };
    } catch (e) {
      if (request.authority == repository.mcpEpoch &&
          !request.cancelled.isCompleted) {
        final error = _remoteError(e);
        if ({
          'SSH_AUTH_FAILED',
          'HOST_KEY_CONFIRMATION_REQUIRED',
          'SSH_NETWORK_ERROR',
        }.contains(error.code)) {
          _connectionFailures['${agent.id}/${host.id}'] = (
            authority: request.authority,
            state: error.code == 'SSH_AUTH_FAILED'
                ? 'AUTH_FAILED'
                : error.code == 'HOST_KEY_CONFIRMATION_REQUIRED'
                ? 'WAITING_HOST_KEY_CONFIRMATION'
                : 'NETWORK_ERROR',
            error: error.toJson(),
            at: DateTime.now().toUtc(),
          );
        }
      }
      await (opened ?? request.opening)?.close();
      rethrow;
    } finally {
      request.opening = null;
      if (listener != null) observed?.removeListener(listener!);
      _opening--;
    }
  }
}
