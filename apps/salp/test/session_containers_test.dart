import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/session_containers.dart';
import 'package:salp/core/session_probe.dart';

const ownedList =
    '1000\n{"ID":"abcdef012345","Names":"web","Image":"nginx","State":"running","Labels":"io.salp.owner=1000"}\n'
    '{"ID":"123456789abc","Names":"other","State":"exited","Labels":"io.salp.owner=2000"}';
ProbeCommandResult ok(String stdout) =>
    ProbeCommandResult(stdout: stdout, stderr: '', exitCode: 0);

void main() {
  test('both runtimes list stopped containers and parse ownership and Podman arrays', () async {
    final commands = <String>[];
    final controller = SessionContainers(
      run: (command, authorize) async {
        authorize();
        commands.add(command);
        return ok(
          command.contains('podman')
              ? '1000\n{"Id":"abcdef012345","Names":["web"],"State":"exited","Labels":{"io.salp.owner":"1000"}}'
              : ownedList,
        );
      },
      authorize: () {},
      canRun: () => true,
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.containers.map((c) => c.owned), [true, false]);
    controller.selectEngine(ContainerEngine.podman);
    await controller.refresh();
    expect(controller.containers.single.name, 'web');
    expect(controller.containers.single.owned, isTrue);
    expect(commands.every((c) => c.contains('ps -a --no-trunc')), isTrue);
  });

  test(
    'actions reject other owners; own action checks live UID before mutation',
    () async {
      final commands = <String>[];
      final controller = SessionContainers(
        run: (command, authorize) async {
          authorize();
          commands.add(command);
          return ok(command.contains('ps -a') ? ownedList : '');
        },
        authorize: () {},
        canRun: () => true,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      await controller.act(controller.containers.last, ContainerAction.start);
      expect(commands.length, 1);
      expect(controller.error, isNotNull);
      await controller.act(
        controller.containers.first,
        ContainerAction.restart,
      );
      expect(commands[1], contains('inspect --format'));
      expect(
        commands[1],
        contains(
          r'[ -z "$owner" -o "$owner" = "$(id -u)" ] && docker restart abcdef012345',
        ),
      );
      expect(commands.length, 3);
    },
  );

  test('bounded logs, rolling statistics and invalid samples', () async {
    var invalid = false;
    final controller = SessionContainers(
      run: (command, authorize) async {
        authorize();
        if (command.contains('ps -a')) return ok(ownedList);
        if (command.contains('logs')) return ok('\x1b[31mhello\x1b[0m');
        return ok(
          invalid
              ? '{"CPUPerc":"NaN","MemPerc":"2%"}'
              : '{"CPUPerc":"150%","MemPerc":"12.5%"}',
        );
      },
      authorize: () {},
      canRun: () => true,
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    for (var i = 0; i < 32; i++) {
      await controller.details(controller.containers.first);
    }
    expect(controller.logs, 'hello');
    expect(controller.history.values.single.length, 30);
    expect(controller.history.values.single.last.cpu, 150);
    invalid = true;
    await controller.details(controller.containers.first);
    expect(controller.error, isNotNull);
    expect(controller.history.values.single.length, 30);
  });

  test(
    'disconnect invalidates in-flight results and denies new commands',
    () async {
      var connected = true;
      final pending = Completer<ProbeCommandResult>();
      var calls = 0;
      final controller = SessionContainers(
        run: (_, authorize) {
          authorize();
          calls++;
          return pending.future;
        },
        authorize: () {},
        canRun: () => connected,
      );
      addTearDown(controller.dispose);
      final refresh = controller.refresh();
      connected = false;
      controller.invalidate();
      pending.complete(ok(ownedList));
      await refresh;
      expect(controller.containers, isEmpty);
      await controller.refresh();
      expect(calls, 1);
      expect(controller.error, isNotNull);
    },
  );

  test('authorization failure sends no command', () async {
    var calls = 0;
    final controller = SessionContainers(
      run: (_, _) async {
        calls++;
        return ok('');
      },
      authorize: () => throw StateError('locked'),
      canRun: () => true,
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(calls, 0);
    expect(controller.error, isNotNull);
  });
  test(
    'command errors remain retryable and empty lists are successful',
    () async {
      var fail = true;
      final controller = SessionContainers(
        run: (_, authorize) async {
          authorize();
          return fail
              ? const ProbeCommandResult(
                  stdout: '',
                  stderr: 'permission denied',
                  exitCode: 1,
                )
              : ok('1000\n');
        },
        authorize: () {},
        canRun: () => true,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.loaded, isFalse);
      expect(controller.error, isNotNull);
      fail = false;
      await controller.refresh();
      expect(controller.error, isNull);
      expect(controller.loaded, isTrue);
      expect(controller.containers, isEmpty);
    },
  );

  test(
    'logs are bounded and stopped containers do not request statistics',
    () async {
      final commands = <String>[];
      final controller = SessionContainers(
        run: (command, authorize) async {
          authorize();
          commands.add(command);
          return ok(
            command.contains('ps -a')
                ? ownedList.replaceAll('running', 'exited')
                : 'x' * 100000,
          );
        },
        authorize: () {},
        canRun: () => true,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      await controller.details(controller.containers.first);
      expect(controller.logs.length, 64 * 1024);
      expect(commands.last, contains('logs --tail 100'));
      expect(commands.length, 2);
      expect(controller.history, isEmpty);
    },
  );
}
