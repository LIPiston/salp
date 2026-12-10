import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

class _TcpGate {
  late ServerSocket listener;
  late StreamSubscription<Socket> subscription;
  final sockets = <Socket>[];
  int accepted = 0;

  Future<void> start(int targetPort) async {
    listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    subscription = listener.listen((local) async {
      sockets.add(local);
      try {
        final remote = await Socket.connect('127.0.0.1', targetPort);
        sockets.add(remote);
        accepted++;
        local.listen(
          remote.add,
          onDone: remote.destroy,
          onError: (Object _) => remote.destroy(),
        );
        remote.listen(
          local.add,
          onDone: local.destroy,
          onError: (Object _) => local.destroy(),
        );
      } catch (_) {
        local.destroy();
      }
    });
  }

  void disconnect() {
    for (final socket in sockets) {
      socket.destroy();
    }
    sockets.clear();
  }

  Future<void> close() async {
    disconnect();
    await subscription.cancel();
    await listener.close();
  }
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!ready() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(ready(), isTrue);
}

String _quote(String value) => "'${value.replaceAll("'", "'\"'\"'")}'";

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];

  testWidgets(
    'established SSH session automatically reconnects after transport loss',
    (tester) async {
      final config = jsonDecode(
        await File('$fixture/public.json').readAsString(),
      ) as Map<String, dynamic>;
      final gate = _TcpGate();
      await gate.start(config['port'] as int);
      final directory = await Directory.systemTemp.createTemp(
        'salp-auto-reconnect-ui-',
      );
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = repo.appearance.value.copyWith(
        autoReconnect: true,
      );
      final host = Host(
        id: 'auto-reconnect-fixture',
        name: 'auto reconnect fixture',
        address: '127.0.0.1',
        port: gate.listener.port,
        username: config['username'] as String,
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';

      try {
        await tester.pumpWidget(SalpRepositoryApp(repository: repo));
        await tester.pumpAndSettle();
        final dynamic workbench = tester.state(find.byType(Workbench));
        workbench.openSessionForTesting(terminal: host);
        await tester.pump();
        final dynamic initial = workbench.tabs.first.terminal;
        workbench.startTerminal(initial);
        await _until(tester, () => initial.connected == true);
        expect(gate.accepted, 1);

        gate.disconnect();
        await _until(
          tester,
          () =>
              initial.connected == false &&
              initial.phase == TerminalConnectionPhase.disconnected,
        );
        expect(workbench.autoReconnectTimerCountForTesting, 1);

        await tester.pump(const Duration(seconds: 2));
        await _until(tester, () {
          final dynamic current = workbench.tabs.first.terminal;
          return !identical(current, initial) && current.connected == true;
        });
        expect(gate.accepted, 2);

        final dynamic current = workbench.tabs.first.terminal;
        final marker = File('$fixture/auto-reconnect-ui-marker');
        await current.send(
          "printf '%s' 'SALP_AUTO_RECONNECT_UI_OK' > ${_quote(marker.path)}\n",
        );
        await _until(
          tester,
          () => current.terminal.buffer.getText().contains(
            'SALP_AUTO_RECONNECT_UI_OK',
          ),
        );
        await _until(
          tester,
          () =>
              marker.existsSync() &&
              marker.readAsStringSync() == 'SALP_AUTO_RECONNECT_UI_OK',
        );
        expect(await marker.readAsString(), 'SALP_AUTO_RECONNECT_UI_OK');
        expect(workbench.autoReconnectTimerCountForTesting, 0);
        await workbench.close(0);
      } finally {
        await gate.close();
        await directory.delete(recursive: true);
        await tester.pumpWidget(const SizedBox());
      }
    },
    skip: fixture == null || Platform.isWindows || Platform.isAndroid,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'established Mosh session automatically reconnects after server shutdown',
    (tester) async {
      final config = jsonDecode(
        await File('$fixture/public.json').readAsString(),
      ) as Map<String, dynamic>;
      final directory = await Directory.systemTemp.createTemp(
        'salp-auto-reconnect-mosh-',
      );
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = repo.appearance.value.copyWith(
        autoReconnect: true,
      );
      final host = Host(
        id: 'auto-reconnect-mosh-fixture',
        name: 'auto reconnect mosh fixture',
        address: '127.0.0.1',
        port: config['port'] as int,
        username: config['username'] as String,
        protocol: Protocol.mosh,
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      try {
        await tester.pumpWidget(SalpRepositoryApp(repository: repo));
        await tester.pumpAndSettle();
        final dynamic workbench = tester.state(find.byType(Workbench));
        workbench.openSessionForTesting(terminal: host);
        await tester.pump();
        final dynamic initial = workbench.tabs.first.terminal;
        workbench.startTerminal(initial);
        await _until(tester, () => initial.connected == true);

        await initial.send('exit\n');
        await _until(
          tester,
          () =>
              initial.connected == false &&
              initial.phase == TerminalConnectionPhase.disconnected,
        );
        expect(workbench.autoReconnectTimerCountForTesting, 1);

        await tester.pump(const Duration(seconds: 2));
        await _until(tester, () {
          final dynamic current = workbench.tabs.first.terminal;
          return !identical(current, initial) && current.connected == true;
        });
        final dynamic current = workbench.tabs.first.terminal;
        final marker = File('$fixture/auto-reconnect-mosh-marker');
        await current.send(
          "printf '%s' 'SALP_AUTO_RECONNECT_MOSH_OK' > ${_quote(marker.path)}\n",
        );
        await _until(
          tester,
          () => current.terminal.buffer.getText().contains(
            'SALP_AUTO_RECONNECT_MOSH_OK',
          ),
        );
        await _until(
          tester,
          () =>
              marker.existsSync() &&
              marker.readAsStringSync() == 'SALP_AUTO_RECONNECT_MOSH_OK',
        );
        expect(await marker.readAsString(), 'SALP_AUTO_RECONNECT_MOSH_OK');
        expect(workbench.autoReconnectTimerCountForTesting, 0);
        await current.send('exit\n');
        await _until(
          tester,
          () =>
              current.connected == false &&
              current.phase == TerminalConnectionPhase.disconnected,
        );
        await workbench.close(0);
      } finally {
        await directory.delete(recursive: true);
        await tester.pumpWidget(const SizedBox());
      }
    },
    skip: fixture == null || Platform.isWindows || Platform.isAndroid,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
