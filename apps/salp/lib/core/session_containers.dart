import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../l10n/localization.dart';
import 'session_probe.dart';

enum ContainerEngine { docker, podman }

enum ContainerAction { start, stop, restart }

class ManagedContainer {
  const ManagedContainer(
    this.id,
    this.name,
    this.image,
    this.state,
    this.owned,
  );
  final String id, name, image, state;
  final bool owned;
  bool get running => state.toLowerCase() == 'running';
}

class ContainerSample {
  const ContainerSample(this.cpu, this.memory);
  final double cpu, memory;
}

/// Uses only the caller's existing session runner. No transport is created.
class SessionContainers extends ChangeNotifier {
  SessionContainers({
    required this.run,
    required this.authorize,
    required this.canRun,
  });
  final SessionProbeRunner run;
  final VoidCallback authorize;
  final bool Function() canRun;
  ContainerEngine engine = ContainerEngine.docker;
  List<ManagedContainer> containers = [];
  final Map<String, List<ContainerSample>> history = {};
  String logs = '';
  Object? error;
  bool busy = false, loaded = false;
  bool _disposed = false;
  int _generation = 0;

  String get listCommand =>
      "id -u && ${engine.name} ps -a --no-trunc --format '{{json .}}'";

  void invalidate() {
    _generation++;
    containers = [];
    history.clear();
    logs = '';
    loaded = false;
    error = null;
  }

  void selectEngine(ContainerEngine value) {
    if (busy || engine == value) return;
    invalidate();
    engine = value;
    notifyListeners();
  }

  void _guard() {
    if (_disposed || !canRun()) {
      throw LocalizedStateError((l) => l.transportProbeSessionUnavailable);
    }
    authorize();
  }

  Future<String> _command(String command) async {
    _guard();
    final generation = _generation;
    final result = await run(command, () {
      _guard();
      if (generation != _generation) {
        throw LocalizedStateError((l) => l.transportProbeSessionUnavailable);
      }
    });
    if (!result.ok) {
      throw LocalizedException(
        (l) => l.containerCommandFailed(
          boundedProbeOutput(result.stderr.trim(), maxBytes: 1024),
        ),
      );
    }
    return boundedProbeOutput(result.stdout, maxBytes: 64 * 1024);
  }

  Future<void> _operation(Future<void> Function(int) action) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    final generation = _generation;
    notifyListeners();
    try {
      _guard();
      await action(generation);
    } catch (e) {
      if (!_disposed && generation == _generation) error = e;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool _current(int generation) =>
      !_disposed && generation == _generation && canRun();

  Future<void> refresh() => _operation(_load);

  Future<void> _load(int generation) async {
    final output = await _command(listCommand);
    if (!_current(generation)) return;
    final lines = const LineSplitter().convert(output);
    if (lines.isEmpty || !RegExp(r'^\d+$').hasMatch(lines.first.trim())) {
      throw LocalizedFormatException((l) => l.transportProbeDataUnavailable);
    }
    final uid = lines.first.trim();
    final next = <ManagedContainer>[];
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      Object? data;
      try {
        data = jsonDecode(line);
      } on FormatException {
        continue;
      }
      if (data is! Map<String, dynamic>) continue;
      final id = (data['ID'] ?? data['Id'] ?? '').toString();
      if (!RegExp(r'^[a-fA-F0-9]{12,64}$').hasMatch(id)) continue;
      final labels = data['Labels'];
      final owner = labels is Map
          ? labels['io.salp.owner']?.toString()
          : RegExp(r'(?:^|,)io\.salp\.owner=([^,]+)(?:,|$)')
                .firstMatch('$labels')
                ?.group(1);
      final names = data['Names'];
      next.add(
        ManagedContainer(
          id,
          names is List ? names.join(', ') : '$names',
          '${data['Image'] ?? ''}',
          '${data['State'] ?? data['Status'] ?? ''}',
          owner == null || owner == uid,
        ),
      );
      if (next.length == 100) break;
    }
    containers = next;
    history.removeWhere((id, _) => !next.any((c) => c.id == id));
    loaded = true;
  }

  void _validate(ManagedContainer container) {
    _guard();
    if (!containers.contains(container) ||
        !RegExp(r'^[a-fA-F0-9]{12,64}$').hasMatch(container.id)) {
      throw LocalizedStateError((l) => l.transportProbeDataUnavailable);
    }
  }

  Future<void> details(ManagedContainer container) => _operation((
    generation,
  ) async {
    _validate(container);
    logs = '';
    final output = await _command(
      '${engine.name} logs --tail 100 --timestamps ${container.id} 2>&1',
    );
    if (!_current(generation)) return;
    logs = output.replaceAll(RegExp(r'\x1b\[[0-9;]*[A-Za-z]'), '');
    if (!container.running) return;
    final stats = await _command(
      "${engine.name} stats --no-stream --format '{{json .}}' ${container.id}",
    );
    if (!_current(generation)) return;
    final data = jsonDecode(stats.trim()) as Map<String, dynamic>;
    double percent(Object? value) {
      final result = double.tryParse('$value'.replaceAll('%', '').trim());
      if (result == null || !result.isFinite || result < 0) {
        throw LocalizedFormatException((l) => l.transportProbeDataUnavailable);
      }
      return result;
    }

    final samples = history.putIfAbsent(container.id, () => []);
    samples.add(
      ContainerSample(
        percent(data['CPUPerc'] ?? data['CPU']),
        percent(data['MemPerc']),
      ),
    );
    if (samples.length > 30) samples.removeAt(0);
  });

  /// The UI obtains confirmation first; ownership is rechecked on the server
  /// immediately before execution, without sudo or a different daemon context.
  Future<void> act(
    ManagedContainer container,
    ContainerAction action,
  ) => _operation((generation) async {
    _validate(container);
    if (!container.owned) {
      throw LocalizedStateError((l) => l.containerOwnership);
    }
    final runtime = engine.name;
    final id = container.id;
    await _command(
      'owner=\$($runtime inspect --format \'{{with .Config.Labels}}{{index . "io.salp.owner"}}{{end}}\' $id) && '
      '[ -z "\$owner" -o "\$owner" = "\$(id -u)" ] && $runtime ${action.name} $id',
    );
    if (_current(generation)) await _load(generation);
  });

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
