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
  });
  final int total, idle, memoryTotal, memoryAvailable, received, transmitted;
  final int? uptimeSeconds;
  final DateTime at;
  factory ServerSample.parse(String text, DateTime at) {
    if (!text.startsWith('Linux\n')) throw UnsupportedError('资源采集仅支持 Linux 远端');
    final cpu = RegExp(r'^cpu\s+(.+)$', multiLine: true).firstMatch(text);
    int memory(String name) =>
        int.parse(
          RegExp(
            '^$name:\\s+(\\d+)',
            multiLine: true,
          ).firstMatch(text)!.group(1)!,
        ) *
        1024;
    if (cpu == null) throw const FormatException('缺少 CPU 样本');
    final values = cpu
        .group(1)!
        .trim()
        .split(RegExp(r'\s+'))
        .map(int.parse)
        .toList();
    if (values.length < 4) throw const FormatException('CPU 样本无效');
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
    );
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
  });
  final double cpu, receiveRate, transmitRate;
  final int memoryUsed, memoryTotal;
  final int? uptimeSeconds;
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
    );
  }

  String get summary =>
      'CPU ${cpu.toStringAsFixed(0)}% · 内存 ${(memoryUsed / 1073741824).toStringAsFixed(1)}/${(memoryTotal / 1073741824).toStringAsFixed(1)} GiB';
  String get network =>
      '↓ ${(receiveRate / 1024).toStringAsFixed(1)} ↑ ${(transmitRate / 1024).toStringAsFixed(1)} KiB/s';
  String get uptime => formatUptime(uptimeSeconds);

  static String formatUptime(int? seconds) {
    if (seconds == null) return '—';
    final duration = Duration(seconds: seconds);
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;
    if (days > 0) return '$days天 $hours小时';
    if (hours > 0) return '$hours小时 $minutes分';
    if (minutes > 0) return '$minutes分';
    return '${duration.inSeconds}秒';
  }
}
