import '../l10n/localization.dart';

class ServerSample {
  const ServerSample({
    required this.total,
    required this.idle,
    required this.memoryTotal,
    required this.memoryAvailable,
    required this.received,
    required this.transmitted,
    required this.at,
    this.uptimeSeconds,
    this.diskTotal,
    this.diskUsed,
    this.ioReadBytes,
    this.ioWriteBytes,
    this.gpuPercent,
    this.temperatureC,
  });
  final int total, idle, memoryTotal, memoryAvailable, received, transmitted;
  final int? uptimeSeconds;
  final int? diskTotal, diskUsed, ioReadBytes, ioWriteBytes;
  final double? gpuPercent, temperatureC;
  final DateTime at;
  factory ServerSample.parse(String text, DateTime at) {
    if (!text.startsWith('Linux\n')) {
      throw UnsupportedError(appStrings.transportSampleLinuxOnly);
    }
    final cpu = RegExp(r'^cpu\s+(.+)$', multiLine: true).firstMatch(text);
    int memory(String name) =>
        int.parse(
          RegExp(
            '^$name:\\s+(\\d+)',
            multiLine: true,
          ).firstMatch(text)!.group(1)!,
        ) *
        1024;
    if (cpu == null) {
      throw LocalizedFormatException((l10n) => l10n.transportSampleMissingCpu);
    }
    final values = cpu
        .group(1)!
        .trim()
        .split(RegExp(r'\s+'))
        .map(int.parse)
        .toList();
    if (values.length < 4) {
      throw LocalizedFormatException((l10n) => l10n.transportSampleInvalidCpu);
    }
    // guest and guest_nice are already included in user/nice.
    final total = values.take(8).fold(0, (a, b) => a + b);
    var received = 0, transmitted = 0;
    for (final match in RegExp(
      r'^\s*([^\s:]+):\s*(\d+(?:\s+\d+){15})\s*$',
      multiLine: true,
    ).allMatches(text)) {
      if (match.group(1) == 'lo') continue;
      final counters = match
          .group(2)!
          .split(RegExp(r'\s+'))
          .map(int.parse)
          .toList();
      received += counters[0];
      transmitted += counters[8];
    }
    return ServerSample(
      total: total,
      idle: values[3] + (values.length > 4 ? values[4] : 0),
      memoryTotal: memory('MemTotal'),
      memoryAvailable: memory('MemAvailable'),
      received: received,
      transmitted: transmitted,
      at: at,
      uptimeSeconds: _parseUptime(text),
      diskTotal: _parseInt(text, r'^SALP_DISK\s+(\d+)\s+(\d+)'),
      diskUsed: _parseDiskUsed(text),
      ioReadBytes: _parseInt(text, r'^SALP_IO\s+(\d+)\s+(\d+)'),
      ioWriteBytes: _parseInt(text, r'^SALP_IO\s+\d+\s+(\d+)'),
      gpuPercent: _parseDouble(text, r'^SALP_GPU\s+([\d.]+)'),
      temperatureC: _parseDouble(text, r'^SALP_TEMP\s+([\d.]+)'),
    );
  }

  static int? _parseInt(String text, String pattern) {
    final match = RegExp(pattern, multiLine: true).firstMatch(text);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static int? _parseDiskUsed(String text) {
    final match = RegExp(
      r'^SALP_DISK\s+(\d+)\s+(\d+)',
      multiLine: true,
    ).firstMatch(text);
    if (match == null) return null;
    final total = int.tryParse(match.group(1)!),
        available = int.tryParse(match.group(2)!);
    return total == null || available == null
        ? null
        : (total - available).clamp(0, total);
  }

  static double? _parseDouble(String text, String pattern) {
    final match = RegExp(pattern, multiLine: true).firstMatch(text);
    return match == null ? null : double.tryParse(match.group(1)!);
  }

  /// `/proc/uptime` is optional and may be absent in old samples. A malformed
  /// or unsupported line must not discard the CPU/memory/network sample.
  static int? _parseUptime(String text) {
    final match = RegExp(
      r'^(\d+(?:\.\d+)?)\s+\d+(?:\.\d+)?\s*$',
      multiLine: true,
    ).firstMatch(text);
    if (match == null) return null;
    final seconds = double.tryParse(match.group(1)!);
    if (seconds == null || !seconds.isFinite || seconds < 0) return null;
    return seconds.floor();
  }
}

class ServerMetrics {
  const ServerMetrics(
    this.cpu,
    this.memoryUsed,
    this.memoryTotal,
    this.receiveRate,
    this.transmitRate,
    this.at, {
    this.uptimeSeconds,
    this.diskUsed,
    this.diskTotal,
    this.readRate,
    this.writeRate,
    this.gpuPercent,
    this.temperatureC,
  });
  final double cpu, receiveRate, transmitRate;
  final int memoryUsed, memoryTotal;
  final int? uptimeSeconds;
  final int? diskUsed, diskTotal;
  final double? readRate, writeRate, gpuPercent, temperatureC;
  final DateTime at;
  static ServerMetrics? between(ServerSample first, ServerSample second) {
    final ticks = second.total - first.total, idle = second.idle - first.idle;
    final seconds = second.at.difference(first.at).inMicroseconds / 1000000;
    if (ticks <= 0 ||
        idle < 0 ||
        seconds <= 0 ||
        second.received < first.received ||
        second.transmitted < first.transmitted) {
      return null;
    }
    return ServerMetrics(
      ((ticks - idle) / ticks * 100).clamp(0, 100),
      (second.memoryTotal - second.memoryAvailable).clamp(
        0,
        second.memoryTotal,
      ),
      second.memoryTotal,
      (second.received - first.received) / seconds,
      (second.transmitted - first.transmitted) / seconds,
      second.at,
      uptimeSeconds: second.uptimeSeconds,
      diskUsed: second.diskUsed,
      diskTotal: second.diskTotal,
      readRate: _rate(first.ioReadBytes, second.ioReadBytes, seconds),
      writeRate: _rate(first.ioWriteBytes, second.ioWriteBytes, seconds),
      gpuPercent: second.gpuPercent,
      temperatureC: second.temperatureC,
    );
  }

  static double? _rate(int? first, int? second, double seconds) =>
      first == null || second == null || second < first
      ? null
      : (second - first) / seconds;

  String get summary => appStrings.transportMetricsSummary(
    cpu.toStringAsFixed(0),
    (memoryUsed / 1073741824).toStringAsFixed(1),
    (memoryTotal / 1073741824).toStringAsFixed(1),
  );
  String get network => appStrings.transportMetricsNetwork(
    (receiveRate / 1024).toStringAsFixed(1),
    (transmitRate / 1024).toStringAsFixed(1),
  );
  String get uptime => formatUptime(uptimeSeconds);

  static String formatUptime(int? seconds) {
    if (seconds == null) return appStrings.transportUptimeUnknown;
    final duration = Duration(seconds: seconds);
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;
    if (days > 0) {
      return appStrings.transportUptimeDays(days, hours);
    }
    if (hours > 0) {
      return appStrings.transportUptimeHours(hours, minutes);
    }
    if (minutes > 0) {
      return appStrings.transportUptimeMinutes(minutes);
    }
    return appStrings.transportUptimeSeconds(duration.inSeconds);
  }
}
