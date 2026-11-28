import 'dart:async';

import 'package:salp/core/host_probe.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/server_metrics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'host_editor_test.dart' show openEditor;

class Transport implements ProbeTransport {
  int reads = 0, closed = 0;
  bool fail = false;
  final disconnected = Completer<void>();
  @override
  Future<void> get done => disconnected.future;
  @override
  Future<void> close() async {
    closed++;
    if (!disconnected.isCompleted) disconnected.complete();
  }

  @override
  Future<ServerSample> sample() async {
    if (fail) throw StateError('disconnected');
    reads++;
    return ServerSample(
      total: reads * 100,
      idle: reads * 60,
      memoryTotal: 1000,
      memoryAvailable: 500,
      received: reads * 100,
      transmitted: reads * 200,
      at: DateTime.utc(2026).add(Duration(seconds: reads)),
    );
  }
}

void main() {
  testWidgets(
    'disabled probe never connects; temporary probes release normally',
    (tester) async {
      var connects = 0;
      final transports = <Transport>[];
      Future<ProbeTransport> connect(void Function() check) async {
        check();
        connects++;
        final t = Transport();
        transports.add(t);
        return t;
      }

      final disabled = HostProbeController(
        settings: const HostProbeSettings(),
        connect: connect,
        authorize: () {},
      );
      await disabled.retry();
      expect(connects, 0);
      disabled.dispose();
      final probe = HostProbeController(
        settings: const HostProbeSettings(enabled: true),
        connect: connect,
        authorize: () {},
        sampleGap: Duration.zero,
      );
      final first = probe.retry();
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
      await first;
      expect(transports.first.reads, 2);
      expect(transports.first.closed, 1);
      expect(probe.running, isTrue);
      await tester.pump(const Duration(seconds: 300));
      await tester.pump(const Duration(milliseconds: 1));
      expect(connects, 2);
      expect(transports.last.closed, 1);
      probe.dispose();
    },
  );
  testWidgets(
    'persistent probes retain SSH, pause on failure and require retry',
    (tester) async {
      final transports = <Transport>[];
      final probe = HostProbeController(
        settings: const HostProbeSettings(enabled: true, intervalSeconds: 15),
        connect: (check) async {
          check();
          final t = Transport();
          transports.add(t);
          return t;
        },
        authorize: () {},
      );
      await probe.retry();
      expect(probe.metrics, isNull);
      expect(transports.single.closed, 0);
      await tester.pump(const Duration(seconds: 15));
      expect(probe.metrics!.cpu, 40);
      expect(transports.length, 1);
      transports.single.fail = true;
      await tester.pump(const Duration(seconds: 15));
      expect(probe.running, isFalse);
      await tester.pump(const Duration(minutes: 5));
      expect(transports.length, 1);
      await probe.retry();
      expect(transports.length, 2);
      transports.last.disconnected.complete();
      await tester.pump(const Duration(milliseconds: 1));
      expect(probe.running, isFalse);
      probe.dispose();
    },
  );
  testWidgets('host probing is opt-in and defaults to five minutes', (
    tester,
  ) async {
    await openEditor(tester);
    expect(find.text('定时探测服务器状态'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('host-probe-enabled')));
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('host-probe-enabled')))
          .value,
      isFalse,
    );
    await tester.tap(find.byKey(const Key('host-probe-enabled')));
    await tester.pumpAndSettle();
    expect(find.text('5 分钟'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
