import 'mcp_execution.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:dart_mosh/dart_mosh.dart';

import 'telnet_codec.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import '../l10n/localization.dart';
import 'host.dart';
import 'host_keys.dart';
import 'known_hosts_import.dart';
import 'input_gate.dart';
import 'repository.dart';
import 'tunnels.dart';
import 'session_log.dart';
import 'ssh_agent.dart';
import 'serial.dart';
import 'highlight.dart';
import 'highlight_presets.dart';

typedef VerifyHost = Future<bool> Function(
  Host host,
  String algorithm,
  String fingerprint,
  String? previous,
);
typedef PromptAuth = Future<List<String>?> Function(SSHUserInfoRequest request);

/// An opener may publish progress without changing the legacy MCP callback.
const mcpSessionObserver = #salpMcpSessionObserver;

class TrustSaved implements Exception {
  @override
  String toString() => appStrings.transportErrorHostKeySaved;
}

enum TerminalConnectionPhase {
  connecting,
  connected,
  disconnected,
  failed,
  closed,
}

/// Safe, localized-at-render connection milestones for the in-tab progress
/// card. Only lifecycle boundaries belong here: never endpoints, credentials,
/// fingerprints, exception text or terminal output.
enum TerminalConnectionStep {
  connecting,
  verifyingHost,
  authenticating,
  openingShell,
  connected,
  disconnected,
  failed,
  closed,
}

extension TerminalConnectionPhaseStep on TerminalConnectionPhase {
  TerminalConnectionStep get step => switch (this) {
    TerminalConnectionPhase.connecting => TerminalConnectionStep.connecting,
    TerminalConnectionPhase.connected => TerminalConnectionStep.connected,
    TerminalConnectionPhase.disconnected => TerminalConnectionStep.disconnected,
    TerminalConnectionPhase.failed => TerminalConnectionStep.failed,
    TerminalConnectionPhase.closed => TerminalConnectionStep.closed,
  };
}

enum TerminalTransportKind { ssh, telnet, mosh, serial, local }

class SshConnection {
  SshConnection(this.clients);
  final List<SSHClient> clients;
  SSHClient get client => clients.last;
  static Future<SshConnection> connect(
    Repository repo,
    Host target,
    VerifyHost verify,
    PromptAuth prompt, {
    void Function()? authorize,
    int? mcpAuthority,
  }) async {
    final authority = repo.epoch;
    void check() {
      if (mcpAuthority == null) {
        repo.checkAuthority(authority);
      } else {
        repo.checkMcpAuthority(mcpAuthority);
      }
      authorize?.call();
    }

    check();
    target.validate();
    final route = [...target.jumpIds.map(repo.host), target];
    final clients = <SSHClient>[];
    try {
      for (final host in route) {
        check();
        final credential = repo.sshCredential(host.id);
        final identities = credential.useAgent
            ? await DesktopSshAgent(
                Platform.environment['SSH_AUTH_SOCK'] ?? '',
                check,
              ).identities()
            : credential.privateKey.isEmpty
            ? null
            : SSHKeyPair.fromPem(
                credential.privateKey,
                credential.passphrase.isEmpty ? null : credential.passphrase,
              );
        check();
        final socket = clients.isEmpty
            ? await SSHSocket.connect(
                host.address,
                host.port,
                timeout: const Duration(seconds: 15),
              )
            : await clients.last.forwardLocal(host.address, host.port);
        try {
          check();
        } catch (_) {
          socket.destroy();
          rethrow;
        }
        var saved = false;
        final client = SSHClient(
          socket,
          username: host.username,
          identities: identities,
          handshakeTimeout: const Duration(seconds: 20),
          authTimeout: const Duration(minutes: 2),
          onPasswordRequest: () {
            check();
            return credential.password;
          },
          onUserInfoRequest: (request) async {
            check();
            final result = await prompt(request);
            check();
            return result;
          },
          onVerifyHostKey: (algorithm, bytes) async {
            check();
            final fingerprint = utf8.decode(bytes);
            final policy = HostKeyPolicy(repo.knownHosts);
            if (policy.matches(host.endpoint, algorithm, fingerprint)) {
              return true;
            }
            if (await verify(
              host,
              algorithm,
              fingerprint,
              repo.knownHosts[host.endpoint],
            )) {
              check();
              await repo.update(
                (draft) {
                  HostKeyPolicy(draft.knownHosts)
                      .pin(host.endpoint, algorithm, fingerprint);
                  draft.knownHostKeys.remove(host.endpoint);
                },
                authority: repo.epoch,
                authorize: check,
              );
              saved = true;
            }
            return false;
          },
        );
        clients.add(client);
        try {
          await client.authenticated;
          check();
          final publicKey = client.verifiedHostKey;
          if (publicKey != null && !repo.locked && repo.epoch == authority) {
            KnownHostPin? entry;
            try {
              entry = KnownHostPin.fromKey(host.endpoint, publicKey);
            } on FormatException {
              // Optional export caching must not reject an authenticated host
              // whose endpoint/key cannot be represented by our literal importer.
            }
            if (entry != null) {
              await repo.rememberKnownHostKey(
                entry,
                expectedEpoch: authority,
                authorize: check,
              );
            }
            check();
          }
        } catch (_) {
          if (saved) throw TrustSaved();
          rethrow;
        }
      }
      return SshConnection(clients);
    } catch (_) {
      for (final client in clients.reversed) {
        client.close();
      }
      rethrow;
    }
  }

  Future<void> close() async {
    for (final client in clients.reversed) {
      client.close();
    }
    await Future.wait(clients.map((c) => c.done))
        .timeout(const Duration(seconds: 5));
  }
}

class TerminalSession extends ChangeNotifier {
  TerminalSession(this.title, {this.host}) {
    input = InputGate.guarded((bytes, authorize) async {
      final writer = _write;
      if (writer == null) {
        throw LocalizedStateError(
          (l10n) => l10n.transportErrorSessionNotConnected,
        );
      }
      await writer(bytes, authorize);
    });
    terminal.onOutput = (text) {
      if (!input.locked && !closed) unawaited(send(text, human: false));
    };
    terminal.onResize = (columns, rows, pw, ph) {
      _recordLogSize(columns, rows);
      if (connected && !input.locked && !closed) {
        _resize?.call(columns, rows);
      }
    };
    (Zone.current[mcpSessionObserver] as void Function(TerminalSession)?)?.call(
      this,
    );
  }
  final String title;
  final Host? host;
  final terminal = Terminal(maxLines: 10000);
  final executions = McpExecutionLog();
  late final InputGate input;
  final tunnels = <Tunnel>[];
  int interactionEpoch = 0;
  TerminalConnectionPhase _phase = TerminalConnectionPhase.connecting;
  TerminalTransportKind? _transport;
  int _serialBaud = 0, _serialBits = 0, _serialStopBits = 0;
  String? _statusOverride;
  Object? _error;
  String? connectionFailureCode;
  bool waitingHostKey = false, waitingAuthentication = false;
  static const int maxConnectionSteps = 32;
  final _connectionSteps = <TerminalConnectionStep>[
    TerminalConnectionStep.connecting,
  ];
  List<TerminalConnectionStep> get connectionSteps =>
      List.unmodifiable(_connectionSteps);
  void _recordStep(TerminalConnectionStep step) {
    if (_connectionSteps.isNotEmpty && _connectionSteps.last == step) return;
    _connectionSteps.add(step);
    if (_connectionSteps.length > maxConnectionSteps) {
      _connectionSteps.removeRange(
        0,
        _connectionSteps.length - maxConnectionSteps,
      );
    }
    notifyListeners();
  }

  TerminalConnectionPhase get phase => _phase;
  String get status => _statusOverride ?? _statusLabel;
  String get _statusLabel => switch (_phase) {
    TerminalConnectionPhase.connecting => appStrings.transportStatusConnecting,
    TerminalConnectionPhase.connected => switch (_transport) {
      TerminalTransportKind.telnet => appStrings.transportStatusTelnetInsecure,
      TerminalTransportKind.mosh => appStrings.transportStatusMoshConnected,
      TerminalTransportKind.serial => appStrings.transportStatusSerial(
        _serialBaud,
        _serialBits,
        _serialStopBits,
      ),
      _ => appStrings.transportStatusConnected,
    },
    TerminalConnectionPhase.disconnected =>
      _transport == TerminalTransportKind.local
          ? appStrings.transportStatusExited
          : appStrings.transportStatusDisconnected,
    TerminalConnectionPhase.failed =>
      _transport == TerminalTransportKind.local
          ? appStrings.transportStatusStartFailed
          : appStrings.transportStatusConnectFailed,
    TerminalConnectionPhase.closed => appStrings.transportStatusClosed,
  };
  set status(String value) => _statusOverride = value;
  String? get error => _error?.toString();
  set error(String? value) => _error = value;
  void _setPhase(TerminalConnectionPhase phase) {
    _phase = phase;
    if (phase == TerminalConnectionPhase.connected) everConnected = true;
    _statusOverride = null;
    _recordStep(phase.step);
  }

  @visibleForTesting
  void setPhaseForTesting(TerminalConnectionPhase phase) => _setPhase(phase);

  @visibleForTesting
  void setWriterForTesting(
    Future<void> Function(Uint8List bytes, void Function() authorize) writer,
  ) {
    _write = writer;
    connected = true;
    _setPhase(TerminalConnectionPhase.connected);
  }

  void _setError(Object value) => _error = value;
  bool connected = false, closed = false, everConnected = false;
  SshConnection? ssh;
  SSHSession? shell;
  Future<void> Function(Uint8List, void Function())? _write;
  void Function(int, int)? _resize;
  void Function()? _discardUnsent;
  Future<void> Function()? _close;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _hidden = StringBuffer();
  int _hiddenLength = 0;
  bool _hiddenOverflow = false;
  SessionLog? log;
  TerminalHighlighter? highlighter;
  void configureHighlight(Repository repo) {
    final override = host == null ? null : repo.hostHighlight[host!.id];
    final enabled = override == null
        ? repo.highlightEnabled
        : override['enabled'] == true;
    final source = override == null
        ? repo.highlightRules
        : (override['rules'] as List).map(
            (r) => Map<String, dynamic>.from(r as Map),
          );
    final rules = enabled
        ? [
            ...source.map(HighlightRule.fromJson),
            ...builtinHighlightRules(repo.builtinHighlight),
          ]
        : <HighlightRule>[];
    if (highlighter == null) {
      highlighter = TerminalHighlighter(terminal, rules);
    } else {
      highlighter!.update(rules);
    }
  }

  Future<void> startLog(Repository repo) async {
    final authority = repo.epoch;
    repo.checkAuthority(authority);
    if (log != null || closed || input.locked) return;
    final opened = await SessionLog.start(
      SessionLog.directoryForHost(
        Directory('${repo.directory.path}/logs'),
        host?.id,
      ),
      repo.key,
      maxBytes: repo.logPolicy.maxTotalBytes,
      rolling: true,
      policy: repo.logPolicy,
      metadata: LogMetadata(
        title: title,
        host: host?.label ?? '',
        username: host?.username ?? '',
        address: host?.address ?? '',
        port: host?.port,
        startedAt: DateTime.now().toUtc(),
      ),
    );
    if (log != null ||
        closed ||
        input.locked ||
        repo.locked ||
        repo.epoch != authority) {
      await opened.close();
      return;
    }
    log = opened;
    _recordLogSize(terminal.viewWidth, terminal.viewHeight);
    notifyListeners();
  }

  /// Starts the host-scoped log after a successful SSH/Mosh connection unless
  /// the user turned automatic logging off in the log settings.
  Future<void> autoStartLog(Repository repo) async {
    if (!repo.logPolicy.enabled) return;
    try {
      await startLog(repo);
    } catch (_) {
      _setError(LocalizedException((l10n) => l10n.workspaceLogCreateFailed));
      notifyListeners();
    }
  }

  Future<void> stopLog() async {
    final previous = log;
    log = null;
    try {
      await previous?.close();
    } catch (_) {
      // Closing the same broken file re-runs its final write and flush, so a
      // write failure that already stopped logging is followed by a close
      // failure. Report the primary failure instead of replacing it.
      if (_error == null) {
        _setError(
          LocalizedException((l10n) => l10n.transportErrorLogCloseFailed),
        );
      }
    } finally {
      notifyListeners();
    }
  }

  void _appendToLog(String text) {
    try {
      if (log != null && !log!.append(text)) {
        _setError(
          LocalizedException((l10n) => l10n.transportErrorLogSizeLimit),
        );
        unawaited(stopLog());
      }
    } catch (_) {
      _setError(
        LocalizedException((l10n) => l10n.transportErrorLogWriteFailed),
      );
      unawaited(stopLog());
    }
  }

  void _recordLogSize(int columns, int rows) {
    try {
      if (log != null && !log!.resize(columns, rows)) {
        _setError(
          LocalizedException((l10n) => l10n.transportErrorLogSizeLimit),
        );
        unawaited(stopLog());
      }
    } catch (_) {
      _setError(
        LocalizedException((l10n) => l10n.transportErrorLogWriteFailed),
      );
      unawaited(stopLog());
    }
  }

  void _flushLog() {
    try {
      log?.flush();
    } catch (_) {
      _setError(
        LocalizedException((l10n) => l10n.transportErrorLogWriteFailed),
      );
      unawaited(stopLog());
    }
  }

  void _output(String text) {
    if (!input.locked) executions.appendInteractive(text);
    _appendToLog(text);
    if (input.locked) {
      if (_hiddenLength + text.length <= 1024 * 1024) {
        _hidden.write(text);
        _hiddenLength += text.length;
      } else {
        _hiddenOverflow = true;
      }
    } else {
      terminal.write(text);
      // Extend the agent's visible region to the echo/output just written.
      // Ordering matters: the region only grows after the text reaches the
      // terminal, and a human takeover has already cleared the active record,
      // so human output never grows an agent frame. An alt-screen program
      // (vim, less, ...) owns the display and the main region must not follow
      // its cursor; it stays valid and is restored when the screen returns.
      if (!terminal.isUsingAltBuffer) {
        executions.extendActiveInteractiveRegion();
      }
    }
  }

  /// Width used to lay out MCP-owned terminal text, falling back to 80 when
  /// the view has not been measured yet.
  int get executionColumns => terminal.viewWidth > 0 ? terminal.viewWidth : 80;

  /// Whether the cursor sits at the start of a line.
  bool get executionAtLineStart => terminal.buffer.cursorX == 0;

  /// Best-effort write for MCP execution mirrors. A closed or locked session
  /// silently drops the text instead of throwing or leaking into hidden input.
  bool writeExecution(String text) {
    if (closed || input.locked) return false;
    try {
      terminal.write(text);
    } catch (_) {
      return false;
    }
    // Keep the encrypted session log equal to what the terminal shows.
    _appendToLog(text);
    return true;
  }

  void _listen(Stream<List<int>> stream) {
    _subscriptions.add(
      stream
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(
            _output,
            onError: (Object _) {
              _setError(
                LocalizedException((l10n) => l10n.transportErrorReadFailed),
              );
              notifyListeners();
            },
          ),
    );
  }

  Future<void> send(String text, {bool human = true}) async {
    if (human) executions.endInteractive();
    interactionEpoch++;
    try {
      await input.send(Uint8List.fromList(utf8.encode(text)), input.generation);
    } catch (_) {
      _setError(LocalizedException((l10n) => l10n.transportErrorInputRejected));
      notifyListeners();
    }
  }

  void setLocked(bool value, {bool preserveSession = false}) {
    if (value) {
      executions.endInteractive(interrupted: true);
      input.lock(preserveSession: preserveSession);
      _discardUnsent?.call();
    } else {
      terminal.write(_hidden.toString());
      _hidden.clear();
      _hiddenLength = 0;
      if (_hiddenOverflow) {
        terminal.write('\r\n${appStrings.transportErrorHiddenOverflow}\r\n');
        _hiddenOverflow = false;
      }
      input.unlock();
    }
    notifyListeners();
  }

  void _checkOpening(int generation) {
    if (closed || input.locked || input.generation != generation) {
      throw LocalizedStateError((l10n) => l10n.transportErrorContextExpired);
    }
  }

  Future<void> openSsh(
    Repository repo,
    VerifyHost verify,
    PromptAuth prompt, {
    void Function()? authorize,
    bool mcp = false,
  }) async {
    final generation = input.generation;
    final sessionGeneration = input.sessionGeneration;
    final authority = repo.epoch;
    final mcpAuthority = mcp ? repo.mcpEpoch : null;
    var hostKeyPrompted = false;
    void check() {
      if (mcpAuthority != null) {
        repo.checkMcpAuthority(mcpAuthority);
        if (closed || input.sessionGeneration != sessionGeneration) {
          throw LocalizedStateError(
            (l10n) => l10n.transportErrorContextExpired,
          );
        }
      } else {
        repo.checkAuthority(authority);
        _checkOpening(generation);
      }
      authorize?.call();
    }

    try {
      _transport = TerminalTransportKind.ssh;
      _setPhase(TerminalConnectionPhase.connecting);
      check();
      ssh = await SshConnection.connect(
        repo,
        host!,
        (h, algorithm, fingerprint, previous) async {
          hostKeyPrompted = true;
          waitingHostKey = true;
          _recordStep(TerminalConnectionStep.verifyingHost);
          try {
            Future<bool> confirm() =>
                verify(h, algorithm, fingerprint, previous);
            return await (mcp ? repo.mcpPrompt(confirm, check) : confirm());
          } finally {
            waitingHostKey = false;
            notifyListeners();
          }
        },
        (request) async {
          waitingAuthentication = true;
          _recordStep(TerminalConnectionStep.authenticating);
          try {
            return await (mcp
                ? repo.mcpPrompt(() => prompt(request), check)
                : prompt(request));
          } finally {
            waitingAuthentication = false;
            notifyListeners();
          }
        },
        authorize: check,
        mcpAuthority: mcpAuthority,
      );
      check();
      if (closed) {
        await ssh!.close();
        return;
      }
      _recordStep(TerminalConnectionStep.openingShell);
      shell = await ssh!.client.shell(
        authorize: check,
        pty: SSHPtyConfig(
          type: repo.appearance.value.terminalEmulation,
          width: terminal.viewWidth,
          height: terminal.viewHeight,
        ),
      );
      check();
      _write = (bytes, authorize) =>
          shell!.channel.writeGuarded(bytes, authorize);
      _resize = (c, r) => shell!.resizeTerminal(c, r);
      _close = () async {
        shell!.close();
        await ssh!.close();
      };
      _listen(shell!.stdout);
      _listen(shell!.stderr);
      unawaited(
        shell!.done.then((_) {
          _flushLog();
          connected = false;
          if (!closed) _setPhase(TerminalConnectionPhase.disconnected);
          notifyListeners();
        }),
      );
      connected = true;
      _setPhase(TerminalConnectionPhase.connected);
      if (!repo.locked) await autoStartLog(repo);
    } catch (e) {
      await ssh?.close();
      connectionFailureCode =
          hostKeyPrompted || e is TrustSaved || e is SSHHostkeyError
          ? 'HOST_KEY_CONFIRMATION_REQUIRED'
          : e is SSHAuthFailError ||
                e is SSHKeyDecodeError ||
                e is SSHKeyDecryptError
          ? 'SSH_AUTH_FAILED'
          : 'SSH_NETWORK_ERROR';
      _setPhase(TerminalConnectionPhase.failed);
      _setError(
        e is TrustSaved || e is LocalizedException
            ? e
            : LocalizedException((l10n) => l10n.transportErrorSshConnect),
      );
    }
    notifyListeners();
  }

  Future<void> openTelnet() async {
    final generation = input.generation;
    Socket? openingSocket;
    try {
      _transport = TerminalTransportKind.telnet;
      _setPhase(TerminalConnectionPhase.connecting);
      _checkOpening(generation);
      final socket = openingSocket = await Socket.connect(
        host!.address,
        host!.port,
        timeout: const Duration(seconds: 15),
      );
      if (closed) {
        socket.destroy();
        return;
      }
      _checkOpening(generation);
      final codec = TelnetCodec((bytes) {
        if (!input.locked && !closed) socket.add(bytes);
      });
      _write = (bytes, authorize) async {
        authorize();
        socket.add(bytes.expand((b) => b == 255 ? [255, 255] : [b]).toList());
        await socket.flush();
      };
      _close = () async {
        socket.destroy();
      };
      _listen(socket.map(codec.decode));
      connected = true;
      _setPhase(TerminalConnectionPhase.connected);
    } catch (_) {
      openingSocket?.destroy();
      _setPhase(TerminalConnectionPhase.failed);
      _setError(LocalizedException((l10n) => l10n.transportErrorTelnetConnect));
    }
    notifyListeners();
  }

  Future<void> openMosh(
    Repository repo,
    VerifyHost verify,
    PromptAuth prompt, {
    void Function()? authorize,
  }) async {
    final generation = input.generation;
    final authority = repo.epoch;
    void check() {
      repo.checkAuthority(authority);
      _checkOpening(generation);
      authorize?.call();
    }

    try {
      _transport = TerminalTransportKind.mosh;
      _setPhase(TerminalConnectionPhase.connecting);
      check();
      ssh = await SshConnection.connect(
        repo,
        host!,
        (h, algorithm, fingerprint, previous) {
          _recordStep(TerminalConnectionStep.verifyingHost);
          return verify(h, algorithm, fingerprint, previous);
        },
        (request) {
          _recordStep(TerminalConnectionStep.authenticating);
          return prompt(request);
        },
        authorize: check,
      );
      check();
      final response = await ssh!.client.run(
        const MoshSshBootstrap(locale: 'C.UTF-8').command(),
        authorize: check,
      );
      check();
      _recordStep(TerminalConnectionStep.openingShell);
      final config = MoshServerConfig.parse(
        utf8.decode(response),
        host: host!.address,
      );
      final mosh = await MoshSession.connect(
        server: config,
        cipher: MoshPacketCipher.aesOcb(config.key),
        columns: terminal.viewWidth,
        rows: terminal.viewHeight,
      );
      try {
        check();
      } catch (_) {
        await mosh.close();
        rethrow;
      }
      _write = (bytes, authorize) async {
        authorize();
        mosh.send(bytes, authorize: authorize);
      };
      _discardUnsent = mosh.discardUnsent;
      _resize = (c, r) => mosh.resize(c, r);
      _close = () async {
        await mosh.close();
        await ssh!.close();
      };
      _listen(mosh.stdout);
      _subscriptions.add(
        mosh.errors.listen((_) {
          _setError(
            LocalizedException((l10n) => l10n.transportErrorMoshNetwork),
          );
          notifyListeners();
        }),
      );
      unawaited(
        mosh.done.then((_) {
          _flushLog();
          connected = false;
          if (!closed) _setPhase(TerminalConnectionPhase.disconnected);
          notifyListeners();
        }),
      );
      connected = true;
      _setPhase(TerminalConnectionPhase.connected);
      await autoStartLog(repo);
    } catch (e) {
      _setPhase(TerminalConnectionPhase.failed);
      _setError(
        e is TrustSaved || e is LocalizedException
            ? e
            : LocalizedException((l10n) => l10n.transportErrorMoshStart),
      );
      await ssh?.close();
    }
    notifyListeners();
  }

  Future<void> openSerial(
    String path, {
    int baud = 115200,
    int bits = 8,
    int stopBits = 1,
    int parity = 0,
    int flow = 0,
  }) async {
    try {
      _transport = TerminalTransportKind.serial;
      _serialBaud = baud;
      _serialBits = bits;
      _serialStopBits = stopBits;
      _setPhase(TerminalConnectionPhase.connecting);
      _checkOpening(input.generation);
      final serial = SerialConnection.open(
        path,
        baud: baud,
        bits: bits,
        stopBits: stopBits,
        parity: parity,
        flowControl: flow,
      );
      _write = (bytes, authorize) => serial.write(bytes, authorize: authorize);
      _close = serial.close;
      _listen(serial.output);
      connected = true;
      _setPhase(TerminalConnectionPhase.connected);
    } catch (e) {
      _setPhase(TerminalConnectionPhase.failed);
      _setError(
        e is SerialException || e is LocalizedException
            ? e
            : e is FormatException
            ? e.message
            : LocalizedException((l10n) => l10n.transportErrorSerialOpen),
      );
    }
    notifyListeners();
  }

  Future<void> openLocal() async {
    try {
      _transport = TerminalTransportKind.local;
      _setPhase(TerminalConnectionPhase.connecting);
      _checkOpening(input.generation);
      if (Platform.isAndroid) {
        throw UnsupportedError(appStrings.transportErrorLocalShellUnsupported);
      }
      final pty = Pty.start(
        Platform.isWindows
            ? 'powershell.exe'
            : (Platform.environment['SHELL'] ?? '/bin/sh'),
        // flutter_pty's default environment only includes Unix-oriented keys.
        // PowerShell needs Windows runtime/profile variables such as SystemRoot.
        environment: Platform.isWindows ? Platform.environment : null,
        columns: terminal.viewWidth,
        rows: terminal.viewHeight,
      );
      _write = (bytes, authorize) async {
        authorize();
        pty.write(bytes);
      };
      _resize = (c, r) => pty.resize(r, c);
      _close = () async {
        pty.kill();
        await pty.exitCode.timeout(const Duration(seconds: 5));
      };
      _listen(pty.output);
      unawaited(
        pty.exitCode.then((_) {
          connected = false;
          if (!closed) _setPhase(TerminalConnectionPhase.disconnected);
          notifyListeners();
        }),
      );
      connected = true;
      _setPhase(TerminalConnectionPhase.connected);
    } catch (_) {
      _setPhase(TerminalConnectionPhase.failed);
      _setError(
        LocalizedException((l10n) => l10n.transportErrorLocalShellOpen),
      );
    }
    notifyListeners();
  }

  Future<void> close() async {
    closed = true;
    executions.close();
    // Each resource owns an independent cleanup attempt. A disk, tunnel or
    // transport failure must not abandon the remaining live subscriptions.
    Future<void> attempt(FutureOr<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        final previous = _error;
        _error = LocalizedException(
          (l10n) => previous == null
              ? l10n.transportErrorClosePartial
              : '${previous.toString()}${l10n.transportErrorListSeparator}'
                    '${l10n.transportErrorClosePartial}',
        );
      }
    }

    await attempt(input.close);
    await attempt(() => highlighter?.dispose());
    await stopLog();
    for (final tunnel in tunnels.where((t) => t.active).toList()) {
      await attempt(tunnel.close);
    }
    await attempt(() => _close?.call());
    final subscriptions = _subscriptions.toList();
    _subscriptions.clear();
    for (final subscription in subscriptions) {
      await attempt(subscription.cancel);
    }
    connected = false;
    _setPhase(TerminalConnectionPhase.closed);
    notifyListeners();
  }
}
