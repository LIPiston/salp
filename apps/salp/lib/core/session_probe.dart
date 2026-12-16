import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../l10n/localization.dart';
import 'server_metrics.dart';

/// Result of one non-interactive command executed on the session transport.
class ProbeCommandResult {
  const ProbeCommandResult({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
  });

  final String stdout;
  final String stderr;
  final int? exitCode;

  bool get ok => exitCode == 0;
}

/// A command runner bound to the shared SSH transport. It must not own or close
/// the transport; [authorize] is called before the command reaches the wire.
typedef SessionProbeRunner = Future<ProbeCommandResult> Function(
  String command,
  void Function() authorize,
);

class ProcessInfo {
  const ProcessInfo({
    required this.pid,
    required this.cpu,
    required this.memory,
    required this.rssKb,
    required this.command,
    required this.args,
  });

  final int pid;
  final double cpu;
  final double memory;
  final int rssKb;
  final String command;
  final String args;

  String get label => args.isEmpty ? command : '$command $args';
}

class DockerContainer {
  const DockerContainer({
    required this.id,
    required this.name,
    required this.image,
    required this.state,
    required this.status,
  });

  final String id;
  final String name;
  final String image;
  final String state;
  final String status;

  String get label => name.isEmpty ? id : name;
}

const String kProbeMetricsCommand =
    "uname -s; cat /proc/stat /proc/meminfo /proc/net/dev /proc/uptime; "
    "df -Pk / 2>/dev/null | awk 'NR==2 {printf \"SALP_DISK %.0f %.0f\\n\", \$2*1024, \$4*1024}'; "
    "ls -1 /sys/block 2>/dev/null | awk 'FILENAME==ARGV[1] {d[\$1]=1;next} (\$3 in d) && \$3 !~ /^(dm-|md|loop|ram)/ {n++;r+=\$6*512; w+=\$10*512} END {if (n) printf \"SALP_IO %.0f %.0f\\n\",r,w}' /dev/stdin /proc/diskstats 2>/dev/null; "
    "nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -1 | awk '{print \"SALP_GPU\",\$1}'; "
    "for f in /sys/class/thermal/thermal_zone*/temp; do if [ -r \$f ]; then awk 'NR==1 {printf \"SALP_TEMP %.1f\\n\", \$1/1000}' \$f; break; fi; done";
const String kProbeProcessCommand = 'ps -eo pid,pcpu,pmem,rss,comm,args';
const String kProbeDockerCommand = "docker ps --no-trunc --format '{{json .}}'";

/// Caps remote output before parsing. A noisy `ps` or a broken Docker format
/// must not retain or decode unbounded data.
String boundedProbeOutput(String value, {int maxBytes = 128 * 1024}) {
  final bytes = utf8.encode(value);
  if (bytes.length <= maxBytes) return value;
  return utf8.decode(bytes.sublist(0, maxBytes), allowMalformed: true);
}

/// Parses `ps -eo pid,pcpu,pmem,rss,comm,args`. Lines that do not match the
/// requested columns are skipped, and at most [limit] entries are returned.
List<ProcessInfo> parseProcesses(String text, {int limit = 50}) {
  final result = <ProcessInfo>[];
  for (final line in const LineSplitter().convert(text)) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('PID')) continue;
    final match = RegExp(
      r'^(\d+)\s+([\d.]+)\s+([\d.]+)\s+(\d+)\s+(\S+)(?:\s+(.*))?$',
    ).firstMatch(trimmed);
    if (match == null) continue;
    final pid = int.tryParse(match.group(1)!);
    final cpu = double.tryParse(match.group(2)!);
    final memory = double.tryParse(match.group(3)!);
    final rss = int.tryParse(match.group(4)!);
    if (pid == null || cpu == null || memory == null || rss == null) continue;
    result.add(
      ProcessInfo(
        pid: pid,
        cpu: cpu,
        memory: memory,
        rssKb: rss,
        command: match.group(5)!,
        args: (match.group(6) ?? '').trim(),
      ),
    );
    if (result.length >= limit) break;
  }
  return result;
}

/// Parses `docker ps --format '{{json .}}'` one object per line. Malformed
/// lines are ignored so one container cannot hide the rest. At most [limit]
/// containers are returned.
List<DockerContainer> parseDockerContainers(String text, {int limit = 50}) {
  final result = <DockerContainer>[];
  for (final line in const LineSplitter().convert(text)) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      continue;
    }
    if (decoded is! Map) continue;
    final map = decoded;
    String field(String key) => (map[key] ?? '').toString().trim();
    final id = field('ID');
    final names = field('Names');
    final image = field('Image');
    if (id.isEmpty && names.isEmpty && image.isEmpty) continue;
    result.add(
      DockerContainer(
        id: id,
        name: names.replaceFirst(RegExp(r'^/+'), ''),
        image: image,
        state: field('State'),
        status: field('Status'),
      ),
    );
    if (result.length >= limit) break;
  }
  return result;
}

enum ProbeTarget { process, docker }

/// Turns a non-zero command result into a short, user-facing reason. Docker
/// absence or permission problems are common on remote servers, so they get
/// specific messages instead of a generic exit code.
LocalizedException describeProbeFailure(
  ProbeTarget target,
  ProbeCommandResult result,
) {
  final error = result.stderr.trim();
  final lower = error.toLowerCase();
  String label(AppLocalizations l10n) => switch (target) {
    ProbeTarget.process => l10n.transportProbeProcessLabel,
    ProbeTarget.docker => l10n.transportProbeDockerLabel,
  };
  if (lower.contains('permission denied')) {
    return LocalizedException(
      (l10n) => l10n.transportProbeUnavailablePermission(label(l10n)),
    );
  }
  if (lower.contains('cannot connect to the docker daemon') ||
      lower.contains('docker daemon')) {
    return LocalizedException(
      (l10n) => l10n.transportProbeUnavailableDocker(label(l10n)),
    );
  }
  if (lower.contains('command not found') || lower.contains('not found')) {
    return LocalizedException(
      (l10n) => l10n.transportProbeUnavailableMissing(label(l10n)),
    );
  }
  if (error.isNotEmpty) {
    final firstLine = error.split('\n').first.trim();
    return LocalizedException(
      (l10n) => l10n.transportProbeUnavailableDetail(label(l10n), firstLine),
    );
  }
  return LocalizedException(
    (l10n) => l10n.transportProbeUnavailableExit(
      label(l10n),
      '${result.exitCode ?? l10n.transportProbeExitUnknown}',
    ),
  );
}

enum SessionProbePhase { waiting, sampling, updated, waitingSample, paused }

/// Samples CPU/memory on demand and loads the process/Docker lists only when
/// asked. The controller never opens, closes or writes to the interactive
/// shell: every command runs through [run], which the workbench binds to the
/// shared SSH client's non-interactive `runWithResult`.
class SessionProbeController extends ChangeNotifier {
  SessionProbeController({
    required this.run,
    required this.authorize,
    this.canRun,
    Duration interval = const Duration(seconds: 5),
    this.commandTimeout = const Duration(seconds: 10),
    this.maxOutputBytes = 128 * 1024,
  }) : interval = interval < const Duration(seconds: 5)
           ? const Duration(seconds: 5)
           : interval;

  final SessionProbeRunner run;
  final void Function() authorize;
  final bool Function()? canRun;
  final Duration interval;
  final Duration commandTimeout;
  final int maxOutputBytes;

  ServerSample? _previous;
  ServerMetrics? metrics;
  final List<ServerMetrics> history = <ServerMetrics>[];
  SessionProbePhase _phase = SessionProbePhase.waiting;
  Object? _statusOverride;
  bool running = false;
  bool disposed = false;

  List<ProcessInfo>? processes;
  Object? _processError;
  String? get processError => _processError?.toString();
  set processError(String? value) => _processError = value;
  bool processesLoaded = false;
  bool loadingProcesses = false;

  List<DockerContainer>? docker;
  Object? _dockerError;
  String? get dockerError => _dockerError?.toString();
  set dockerError(String? value) => _dockerError = value;
  bool dockerLoaded = false;
  bool loadingDocker = false;

  SessionProbePhase get phase => _phase;
  String get status => _statusOverride?.toString() ?? statusLabel;
  String get statusLabel => switch (_phase) {
    SessionProbePhase.waiting => appStrings.transportProbeWaiting,
    SessionProbePhase.sampling => appStrings.transportProbeSampling,
    SessionProbePhase.updated => appStrings.transportProbeUpdated,
    SessionProbePhase.waitingSample => appStrings.transportProbeWaitingSample,
    SessionProbePhase.paused => appStrings.transportProbePaused,
  };
  set status(String value) => _statusOverride = value;
  void _setPhase(SessionProbePhase phase) {
    _phase = phase;
    _statusOverride = null;
  }

  Timer? _timer;
  int _generation = 0;
  bool _sampling = false, _restartPending = false;

  bool get loading => _sampling;

  bool _isCurrent(int generation) =>
      !disposed && running && generation == _generation;

  void _notify() {
    if (!disposed) notifyListeners();
  }

  void _ensureUsable() {
    if (disposed) {
      throw LocalizedStateError((l10n) => l10n.transportProbeSessionClosed);
    }
    if (canRun != null && !canRun!()) {
      throw LocalizedStateError(
        (l10n) => l10n.transportProbeSessionUnavailable,
      );
    }
    authorize();
  }

  void _begin(int generation) {
    if (!_isCurrent(generation)) return;
    if (_sampling) {
      _restartPending = true;
      return;
    }
    unawaited(_tick(generation));
  }

  /// Starts, or restarts, the five-second CPU/memory loop. The first sample
  /// only establishes the baseline; a metric appears after the next sample.
  void start() {
    if (disposed) return;
    _generation++;
    final generation = _generation;
    _timer?.cancel();
    _timer = null;
    _previous = null;
    metrics = null;
    history.clear();
    running = true;
    _setPhase(SessionProbePhase.sampling);
    _notify();
    _begin(generation);
  }

  Future<void> _tick(int generation) async {
    _sampling = true;
    var sampleDone = false;
    try {
      _ensureUsable();
      final result = await run(
        kProbeMetricsCommand,
        authorize,
      ).timeout(commandTimeout);
      if (!_isCurrent(generation)) return;
      if (!result.ok) {
        throw LocalizedFormatException(
          (l10n) => result.stderr.trim().isEmpty
              ? l10n.transportProbeCommandFailed(
                  '${result.exitCode ?? l10n.transportProbeExitUnknown}',
                )
              : result.stderr.trim(),
        );
      }
      final text = boundedProbeOutput(result.stdout, maxBytes: maxOutputBytes);
      final sample = ServerSample.parse(text, DateTime.now());
      if (!_isCurrent(generation)) return;
      final previous = _previous;
      if (previous != null) {
        metrics = ServerMetrics.between(previous, sample);
        if (metrics != null) {
          history.add(metrics!);
          if (history.length > 60) history.removeAt(0);
        }
      }
      _previous = sample;
      _setPhase(
        metrics == null
            ? SessionProbePhase.waitingSample
            : SessionProbePhase.updated,
      );
      sampleDone = true;
    } catch (error) {
      if (_isCurrent(generation)) {
        pause(_failureMessage(error));
      }
      return;
    } finally {
      _sampling = false;
      // A start() during an in-flight sample can only be served once that
      // request completes. Running the restart in `finally` keeps the
      // single-flight guarantee while still honouring the newer generation.
      if (_restartPending) {
        _restartPending = false;
        if (_isCurrent(_generation)) _begin(_generation);
      }
    }
    if (sampleDone && _isCurrent(generation)) {
      _notify();
      _timer = Timer(interval, () {
        unawaited(_tick(generation));
      });
    }
  }

  /// Stops the timer and invalidates any in-flight sample. The transport is
  /// owned by the session and is deliberately left open.
  void pause([Object? message]) {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _previous = null;
    final next =
        message ?? LocalizedException((l10n) => l10n.transportProbePaused);
    if (running ||
        _phase != SessionProbePhase.paused ||
        _statusOverride != next) {
      running = false;
      _phase = SessionProbePhase.paused;
      _statusOverride = next;
      _notify();
    } else {
      running = false;
    }
  }

  Future<void> loadProcesses({bool retry = false}) async {
    if (disposed || loadingProcesses) return;
    if (processesLoaded && !retry) return;
    loadingProcesses = true;
    processesLoaded = false;
    processError = null;
    _notify();
    try {
      _ensureUsable();
      final result = await run(
        kProbeProcessCommand,
        authorize,
      ).timeout(commandTimeout);
      if (disposed) return;
      if (!result.ok) {
        _processError = describeProbeFailure(ProbeTarget.process, result);
      } else {
        processes = parseProcesses(
          boundedProbeOutput(result.stdout, maxBytes: maxOutputBytes),
        );
        if (processes!.isEmpty) {
          _processError = LocalizedException(
            (l10n) => l10n.transportProbeProcessEmpty,
          );
        }
      }
      processesLoaded = true;
    } catch (error) {
      if (!disposed) {
        _processError = _failureMessage(error);
        processesLoaded = true;
      }
    } finally {
      loadingProcesses = false;
      if (!disposed) _notify();
    }
  }

  Future<void> loadDocker({bool retry = false}) async {
    if (disposed || loadingDocker) return;
    if (dockerLoaded && !retry) return;
    loadingDocker = true;
    dockerLoaded = false;
    dockerError = null;
    _notify();
    try {
      _ensureUsable();
      final result = await run(
        kProbeDockerCommand,
        authorize,
      ).timeout(commandTimeout);
      if (disposed) return;
      if (!result.ok) {
        _dockerError = describeProbeFailure(ProbeTarget.docker, result);
      } else {
        docker = parseDockerContainers(
          boundedProbeOutput(result.stdout, maxBytes: maxOutputBytes),
        );
        if (docker!.isEmpty) {
          _dockerError = LocalizedException(
            (l10n) => l10n.transportProbeDockerEmpty,
          );
        }
      }
      dockerLoaded = true;
    } catch (error) {
      if (!disposed) {
        _dockerError = _failureMessage(error);
        dockerLoaded = true;
      }
    } finally {
      loadingDocker = false;
      if (!disposed) _notify();
    }
  }

  LocalizedException _failureMessage(Object error) {
    if (error is TimeoutException) {
      return LocalizedException((l10n) => l10n.transportProbeTimeout);
    }
    if (error is UnsupportedError) {
      return LocalizedException((l10n) => l10n.transportProbeUnsupported);
    }
    if (error is FormatException) {
      return LocalizedException((l10n) {
        final message = error is LocalizedException
            ? error.toString()
            : error.message;
        return message.isEmpty
            ? l10n.transportProbeDataUnavailable
            : l10n.transportProbePausedWith(message);
      });
    }
    if (error is StateError) {
      return LocalizedException((l10n) {
        final message = error is LocalizedException
            ? error.toString()
            : error.message;
        return message.isEmpty
            ? l10n.transportProbePaused
            : l10n.transportProbePausedWith(message);
      });
    }
    return LocalizedException((l10n) => l10n.transportProbeFailed);
  }

  @override
  void dispose() {
    disposed = true;
    _generation++;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
