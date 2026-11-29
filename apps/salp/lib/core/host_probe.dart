import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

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
      (_, _, _, _) async => throw StateError('请先手动连接并确认主机身份'),
      (_) async => throw StateError('需要手动连接完成交互认证'),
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
  String status = '等待启动探测';
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _check(int generation) {
    authorize();
    if (_disposed || generation != _generation || !running) {
      throw StateError('探测已取消');
    }
  }

  Future<void> retry() async {
    if (!settings.enabled || _disposed) return;
    pause();
    final generation = ++_generation;
    running = true;
    status = '正在采样…';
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
                pause('探测已暂停，请手动重试');
              }
            },
            onError: (Object _) {
              if (identical(_transport, transport) &&
                  generation == _generation) {
                pause('探测已暂停，请手动重试');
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
      status = metrics == null ? '等待下一样本' : '已更新';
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
        pause(e is UnsupportedError ? '资源采集不支持此系统' : '探测已暂停，请手动连接后重试');
      }
    }
  }

  void pause([String message = '探测已暂停，请手动重试']) {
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
    status = message;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}
