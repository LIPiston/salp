import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/server_metrics.dart';

String sample(int cpu, int idle, int rx, int tx) =>
    '''Linux
cpu  $cpu 0 0 $idle 0 0 0 0 1000 1000
MemTotal:  1000 kB
MemAvailable:  250 kB
 eth0: $rx 0 0 0 0 0 0 0 $tx 0 0 0 0 0 0 0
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
}
