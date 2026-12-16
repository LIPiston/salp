import 'dart:async';

import 'package:salp/core/session_probe.dart';

String sampleText(int step) =>
    '''Linux
cpu  ${step * 100} 0 0 ${step * 100} 0 0 0 0 1000 1000
MemTotal:  8388608 kB
MemAvailable:  2097152 kB
 eth0: ${step * 100} 0 0 0 0 0 0 0 ${step * 200} 0 0 0 0 0 0 0
  lo: 99999 0 0 0 0 0 0 0 99999 0 0 0 0 0 0 0
SALP_DISK 1000000000 250000000
SALP_IO ${step * 1024} ${step * 2048}
SALP_GPU 42
SALP_TEMP 55.5
''';

const processOutput = '''PID %CPU %MEM   RSS COMMAND COMMAND
  1  0.0  0.1  1000 init /sbin/init
 42 12.5  3.2  2048 dart /usr/bin/dart run
bad line
 43  2.0  1.0  1024 grep grep --color=auto needle
''';

const dockerOutput =
    '{"ID":"abcdef012345","Names":"/web","Image":"nginx:latest","State":"running","Status":"Up 2 hours"}\n'
    'not json\n'
    '{"ID":"1234567890ab","Names":"/db","Image":"postgres:16","State":"exited","Status":"Exited"}\n';

class FakeRunner {
  final commands = <String>[];
  int active = 0;
  int maxActive = 0;
  int _steps = 0;
  bool failMetrics = false;
  String metricsError = 'disconnected';
  int metricsExit = 1;
  ProbeCommandResult? dockerResult;
  FutureOr<ProbeCommandResult> Function(String command)? handler;

  int count(String command) => commands.where((c) => c == command).length;

  Future<ProbeCommandResult> run(
    String command,
    void Function() authorize,
  ) async {
    authorize();
    commands.add(command);
    active++;
    if (active > maxActive) maxActive = active;
    try {
      final custom = handler;
      if (custom != null) return await custom(command);
      if (command == kProbeMetricsCommand) {
        if (failMetrics) {
          return ProbeCommandResult(
            stdout: '',
            stderr: metricsError,
            exitCode: metricsExit,
          );
        }
        _steps++;
        return ProbeCommandResult(
          stdout: sampleText(_steps),
          stderr: '',
          exitCode: 0,
        );
      }
      if (command == kProbeProcessCommand) {
        return const ProbeCommandResult(
          stdout: processOutput,
          stderr: '',
          exitCode: 0,
        );
      }
      if (command == "id -u && docker ps -a --no-trunc --format '{{json .}}'") {
        return dockerResult ??
            const ProbeCommandResult(
              stdout: '1000\n$dockerOutput',
              stderr: '',
              exitCode: 0,
            );
      }
      if (command == kProbeDockerCommand) {
        return dockerResult ??
            const ProbeCommandResult(
              stdout: dockerOutput,
              stderr: '',
              exitCode: 0,
            );
      }
      throw StateError('unexpected command: $command');
    } finally {
      active--;
    }
  }
}
