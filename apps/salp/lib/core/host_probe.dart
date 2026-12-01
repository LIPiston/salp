import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../l10n/localization.dart';
import 'connection.dart';
import 'host.dart';
import 'repository.dart';
import 'server_metrics.dart';

abstract interface class ProbeTransport {
  Future<ServerSample> sample();
  Future<void> get done;
  Future<void> close();
}

class SshProbeTransport implements ProbeTransport {
  SshProbeTransport(this.connection);
  final SshConnection connection;
  static Future<ProbeTransport> connect(
    Repository repository,
    Host host,
    void Function() check,
  ) async {
    final connection = await SshConnection.connect(
      repository,
      host,
      (_, _, _, _) async => throw LocalizedStateError(
        (l10n) => l10n.transportProbeManualHostKey,
      ),
      (_) async => throw LocalizedStateError(
        (l10n) => l10n.transportProbeManualAuth,
      ),
      authorize: check,
    );
    try {
      check();
      return SshProbeTransport(connection);
    } catch (_) {
      await connection.close();
      rethrow;
    }
  }

  @override
  Future<void> get done => connection.client.done;
  @override
  Future<ServerSample> sample() async {
    final bytes = await connection.client
        .run(
          'uname -s; cat /proc/stat /proc/meminfo /proc/net/dev /proc/uptime',
        )
        .timeout(const Duration(seconds: 10));
    return ServerSample.parse(utf8.decode(bytes), DateTime.now());
  }

  @override
  Future<void> close() => connection.close();
}

enum HostProbePhase { waiting, sampling, updated, waitingSample, paused }

enum HostProbePauseReason { retry, reconnect, unsupported }

class HostProbeController extends ChangeNotifier {
  HostProbeController({
    required this.settings,
    required this.connect,
    required this.authorize,
    this.sampleGap = const Duration(seconds: 1),
  });
  final HostProbeSettings settings;
  final Future<ProbeTransport> Function(void Function()) connect;
  final void Function() authorize;
  final Duration sampleGap;
  ProbeTransport? _transport;
  Timer? _timer;
  ServerSample? _previous;
  ServerMetrics? metrics;
  int _generation = 0;
  bool running = false, _disposed = false;
  HostProbePhase _phase = HostProbePhase.waiting;
  HostProbePauseReason? _pauseReason;
  String? _statusOverride;
  HostProbePhase get phase => _phase;
  String get status => _statusOverride ?? statusLabel;
  String get statusLabel => switch (_phase) {
    HostProbePhase.waiting => appStrings.transportProbeWaitingStart,
    HostProbePhase.sampling => appStrings.transportProbeSampling,
    HostProbePhase.updated => appStrings.transportProbeUpdated,
    HostProbePhase.waitingSample => appStrings.transportProbeWaitingSample,
    HostProbePhase.paused => switch (_pauseReason) {
      HostProbePauseReason.reconnect => appStrings.transportProbePausedReconnect,
      HostProbePauseReason.unsupported => appStrings.transportProbeUnsupported,
      _ => appStrings.transportProbePausedRetry,
    },
  };
  set status(String value) => _statusOverride = value;
  void _setPhase(HostProbePhase phase) {
    _phase = phase;
    _pauseReason = null;
    _statusOverride = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _check(int generation) {
    authorize();
    if (_disposed || generation != _generation || !running) {
      throw LocalizedStateError((l10n) => l10n.transportProbeCancelled);
    }
  }

  Future<void> retry() async {
    if (!settings.enabled || _disposed) return;
    pause();
    final generation = ++_generation;
    running = true;
    _setPhase(HostProbePhase.sampling);
    metrics = null;
    _previous = null;
    _notify();
    await _sample(generation);
  }

  Future<void> _sample(int generation) async {
    try {
      _check(generation);
      if (_transport == null) {
        final pending = connect(() => _check(generation))
            .then((transport) async {
              try {
                _check(generation);
                return transport;
              } catch (_) {
                await transport.close();
                rethrow;
              }
            });
        final transport = await pending.timeout(const Duration(seconds: 25));
        _check(generation);
        _transport = transport;
        unawaited(
          transport.done.then(
            (_) {
              if (identical(_transport, transport) &&
                  generation == _generation) {
                _pauseFor(HostProbePauseReason.reconnect);
              }
            },
            onError: (Object _) {
              if (identical(_transport, transport) &&
                  generation == _generation) {
                _pauseFor(HostProbePauseReason.reconnect);
              }
            },
          ),
        );
      }
      var sample = await _transport!.sample().timeout(
        const Duration(seconds: 12),
      );
      _check(generation);
      if (!settings.persistent) {
        _previous = sample;
        await Future<void>.delayed(sampleGap);
        _check(generation);
        sample = await _transport!.sample().timeout(
          const Duration(seconds: 12),
        );
        _check(generation);
      }
      metrics = _previous == null
          ? null
          : ServerMetrics.between(_previous!, sample);
      _previous = sample;
      _setPhase(
        metrics == null
            ? HostProbePhase.waitingSample
            : HostProbePhase.updated,
      );
      if (!settings.persistent) {
        final transport = _transport!;
        _transport = null;
        await transport.close();
        _check(generation);
      }
      _notify();
      _timer = Timer(
        Duration(seconds: settings.intervalSeconds),
        () => unawaited(_sample(generation)),
      );
    } catch (e) {
      if (generation == _generation && !_disposed) {
        _pauseFor(
          e is UnsupportedError
              ? HostProbePauseReason.unsupported
              : HostProbePauseReason.reconnect,
        );
      }
    }
  }

  void pause([String? message]) {
    _stop(message, message == null ? HostProbePauseReason.retry : null);
  }

  void _pauseFor(HostProbePauseReason reason) => _stop(null, reason);

  void _stop(String? message, HostProbePauseReason? reason) {
    _generation++;
    _timer?.cancel();
    _timer = null;
    running = false;
    _previous = null;
    final transport = _transport;
    _transport = null;
    if (transport != null) {
      unawaited(transport.close().catchError((Object _) {}));
    }
    _phase = HostProbePhase.paused;
    _pauseReason = reason;
    _statusOverride = message;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}
