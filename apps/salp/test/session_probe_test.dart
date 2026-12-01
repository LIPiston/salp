import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/session_probe.dart';
import 'package:salp/l10n/localization.dart';

import 'session_probe_fixture.dart';

void main() {
  test('process parsing skips headers/bad rows, keeps args and caps rows', () {
    final processes = parseProcesses(processOutput, limit: 2);
    expect(processes, hasLength(2));
    expect(processes.first.pid, 1);
    expect(processes.first.command, 'init');
    expect(processes.first.args, '/sbin/init');
    expect(processes.last.pid, 42);
    expect(processes.last.cpu, 12.5);
    expect(parseProcesses(processOutput).map((p) => p.pid), [1, 42, 43]);
  });

  test('docker parsing ignores malformed lines, trims names and caps rows', () {
    final containers = parseDockerContainers(dockerOutput, limit: 1);
    expect(containers, hasLength(1));
    expect(containers.single.id, 'abcdef012345');
    expect(containers.single.name, 'web');
    expect(containers.single.image, 'nginx:latest');
    expect(containers.single.state, 'running');

    final all = parseDockerContainers(dockerOutput);
    expect(all.map((c) => c.name), ['web', 'db']);
    expect(parseDockerContainers('not json\n[1,2]\n'), isEmpty);
  });

  test(
    'command failures become short reasons without leaking stderr blobs',
    () {
      expect(
        describeProbeFailure(
          ProbeTarget.docker,
          const ProbeCommandResult(
            stdout: '',
            stderr: 'permission denied while trying to connect to the Docker daemon socket',
            exitCode: 126,
          ),
        ).toString(),
        contains(appStrings.transportProbeUnavailablePermission('')),
      );
      expect(
        describeProbeFailure(
          ProbeTarget.docker,
          const ProbeCommandResult(
            stdout: '',
            stderr: 'bash: docker: command not found',
            exitCode: 127,
          ),
        ).toString(),
        contains(appStrings.transportProbeUnavailableMissing('')),
      );
      expect(
        describeProbeFailure(
          ProbeTarget.docker,
          const ProbeCommandResult(
            stdout: '',
            stderr: 'Cannot connect to the Docker daemon at unix:///var/run/docker.sock',
            exitCode: 1,
          ),
        ).toString(),
        contains(appStrings.transportProbeUnavailableDocker('')),
      );
      expect(
        describeProbeFailure(
          ProbeTarget.process,
          const ProbeCommandResult(stdout: '', stderr: '', exitCode: 9),
        ).toString(),
        contains('9'),
      );
    },
  );

  test('bounded output truncates oversized payloads', () {
    final value = 'a' * 32;
    expect(boundedProbeOutput(value, maxBytes: 64), value);
    expect(boundedProbeOutput(value, maxBytes: 8), 'aaaaaaaa');
  });

  testWidgets('CPU and memory appear only after a second five-second sample', (
    tester,
  ) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    addTearDown(controller.dispose);
    controller.start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(runner.count(kProbeMetricsCommand), 1);
    expect(controller.metrics, isNull);
    expect(controller.phase, SessionProbePhase.waitingSample);

    await tester.pump(const Duration(seconds: 4));
    expect(runner.count(kProbeMetricsCommand), 1);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(runner.count(kProbeMetricsCommand), 2);
    expect(controller.metrics, isNotNull);
    expect(controller.metrics!.cpu, 50);
    expect(controller.metrics!.memoryTotal, 8 * 1024 * 1024 * 1024);
    expect(controller.phase, SessionProbePhase.updated);
  });

  testWidgets('concurrent starts never overlap metrics commands', (
    tester,
  ) async {
    final gate = Completer<void>();
    final runner = FakeRunner();
    runner.handler = (command) {
      if (command == kProbeMetricsCommand) {
        return gate.future.then(
          (_) => const ProbeCommandResult(
            stdout: 'Linux\ncpu 1 0 0 1\nMemTotal: 1 kB\nMemAvailable: 1 kB\n',
            stderr: '',
            exitCode: 0,
          ),
        );
      }
      return const ProbeCommandResult(stdout: '', stderr: '', exitCode: 0);
    };
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    addTearDown(controller.dispose);
    controller.start();
    await tester.pump();
    controller.start();
    await tester.pump();
    expect(runner.maxActive, 1);
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(runner.maxActive, 1);
    expect(runner.count(kProbeMetricsCommand), 2);
  });

  testWidgets('process and Docker commands stay idle until explicitly loaded', (
    tester,
  ) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    addTearDown(controller.dispose);
    controller.start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(runner.count(kProbeProcessCommand), 0);
    expect(runner.count(kProbeDockerCommand), 0);

    await controller.loadProcesses();
    expect(runner.count(kProbeProcessCommand), 1);
    expect(controller.processes, hasLength(3));
    await controller.loadProcesses();
    expect(runner.count(kProbeProcessCommand), 1);

    await controller.loadDocker();
    expect(runner.count(kProbeDockerCommand), 1);
    expect(controller.docker, hasLength(2));
    await controller.loadDocker();
    expect(runner.count(kProbeDockerCommand), 1);
  });

  testWidgets('non-zero Docker exits degrade to an unavailable message', (
    tester,
  ) async {
    final runner = FakeRunner();
    runner.handler = (command) => const ProbeCommandResult(
      stdout: '',
      stderr: 'permission denied while trying to connect to the Docker daemon socket',
      exitCode: 126,
    );
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    addTearDown(controller.dispose);
    await controller.loadDocker();
    expect(controller.dockerError, contains(appStrings.transportProbeUnavailablePermission('')));
    expect(controller.docker, isNull);
    final retry = controller.loadDocker(retry: true);
    await retry;
    expect(runner.count(kProbeDockerCommand), 2);
  });

  testWidgets('a failed sample pauses the timer', (tester) async {
    final runner = FakeRunner()..failMetrics = true;
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    addTearDown(controller.dispose);
    controller.start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(controller.running, isFalse);
    expect(controller.phase, SessionProbePhase.paused);
    expect(runner.count(kProbeMetricsCommand), 1);

    await tester.pump(const Duration(seconds: 30));
    expect(runner.count(kProbeMetricsCommand), 1);
  });

  testWidgets('dispose cancels the refresh timer', (tester) async {
    final runner = FakeRunner();
    final controller = SessionProbeController(
      run: runner.run,
      authorize: () {},
    );
    controller.start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    final before = runner.count(kProbeMetricsCommand);
    controller.dispose();
    await tester.pump(const Duration(seconds: 30));
    expect(runner.count(kProbeMetricsCommand), before);
  });
}
