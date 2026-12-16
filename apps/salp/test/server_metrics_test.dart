import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/server_metrics.dart';
import 'package:salp/l10n/localization.dart';

String sample(int cpu, int idle, int rx, int tx, {String extra = ''}) =>
    '''Linux
cpu  $cpu 0 0 $idle 0 0 0 0 1000 1000
MemTotal:  1000 kB
MemAvailable:  250 kB
$extra eth0: $rx 0 0 0 0 0 0 0 $tx 0 0 0 0 0 0 0
 lo: 99999 0 0 0 0 0 0 0 99999 0 0 0 0 0 0 0
''';
void main() {
  test('metrics use deltas and exclude duplicate guest time and loopback', () {
    final first = ServerSample.parse(
      sample(100, 100, 100, 200),
      DateTime.utc(2026),
    );
    final second = ServerSample.parse(
      sample(130, 170, 300, 600),
      DateTime.utc(2026).add(const Duration(seconds: 2)),
    );
    expect(first.total, 200);
    final metrics = ServerMetrics.between(first, second)!;
    expect(metrics.cpu, 30);
    expect(metrics.memoryUsed, 750 * 1024);
    expect(metrics.receiveRate, 100);
    expect(metrics.transmitRate, 200);
    expect(ServerMetrics.between(second, first), isNull);
    expect(
      () => ServerSample.parse('Darwin\n', DateTime.now()),
      throwsUnsupportedError,
    );
  });

  test('uptime is optional and missing or malformed values degrade safely', () {
    final withUptime = ServerSample.parse(
      sample(100, 100, 100, 200, extra: '90061.25 12345.67\n'),
      DateTime.utc(2026),
    );
    expect(withUptime.uptimeSeconds, 90061);
    final second = ServerSample.parse(
      sample(130, 170, 300, 600, extra: '90065.99 12350.00\n'),
      DateTime.utc(2026).add(const Duration(seconds: 2)),
    );
    expect(ServerMetrics.between(withUptime, second)!.uptimeSeconds, 90065);
    expect(
      ServerMetrics.formatUptime(90065),
      appStrings.transportUptimeDays(1, 1),
    );

    final old = ServerSample.parse(
      sample(100, 100, 100, 200),
      DateTime.utc(2026),
    );
    final oldSecond = ServerSample.parse(
      sample(130, 170, 300, 600),
      DateTime.utc(2026).add(const Duration(seconds: 2)),
    );
    expect(old.uptimeSeconds, isNull);
    expect(ServerMetrics.between(old, oldSecond)!.uptimeSeconds, isNull);
    expect(ServerMetrics.formatUptime(null), appStrings.transportUptimeUnknown);

    final malformed = ServerSample.parse(
      sample(100, 100, 100, 200, extra: 'not-uptime 12.3\n'),
      DateTime.utc(2026),
    );
    expect(malformed.uptimeSeconds, isNull);
  });

  test(
    'optional disk, I/O, GPU and temperature fields degrade independently',
    () {
      final first = ServerSample.parse(
        sample(
          100,
          100,
          100,
          200,
          extra: 'SALP_DISK 1000 400\nSALP_IO 100 200\nSALP_GPU 40\nSALP_TEMP 50.5\n',
        ),
        DateTime.utc(2026),
      );
      final second = ServerSample.parse(
        sample(
          130,
          170,
          300,
          600,
          extra: 'SALP_DISK 1000 300\nSALP_IO 300 600\nSALP_GPU 65\nSALP_TEMP 72.0\n',
        ),
        DateTime.utc(2026).add(const Duration(seconds: 2)),
      );
      final metrics = ServerMetrics.between(first, second)!;
      expect(metrics.diskUsed, 700);
      expect(metrics.diskTotal, 1000);
      expect(metrics.readRate, 100);
      expect(metrics.writeRate, 200);
      expect(metrics.gpuPercent, 65);
      expect(metrics.temperatureC, 72);
      final unavailable = ServerSample.parse(
        sample(130, 170, 300, 600),
        DateTime.utc(2026).add(const Duration(seconds: 2)),
      );
      expect(ServerMetrics.between(first, unavailable)!.gpuPercent, isNull);
    },
  );
}
