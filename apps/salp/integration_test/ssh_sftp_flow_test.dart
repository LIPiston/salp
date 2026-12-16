import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/main.dart' as app;
import 'package:salp/ui/workbench.dart';

/// Run with tool/verify_ssh_ui.py; the fixture supplies an ephemeral loopback
/// sshd, an ssh-agent key and a private SFTP start directory.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    ..shouldPropagateDevicePointerEvents = true
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'native SSH trust pin requires a second click and survives an independent SFTP tab',
    (tester) async {
      expect(
        fixture,
        isNotNull,
        reason: 'run tool/verify_ssh_ui.py; never point this test at the real vault',
      );
      final fixtureRoot = Directory(fixture!);
      final config = jsonDecode(
        await File('${fixtureRoot.path}/public.json').readAsString(),
      ) as Map<String, dynamic>;
      final port = config['port'] as int;
      final username = config['username'] as String;
      final fingerprint = config['fingerprint'] as String;
      final remoteRoot = config['remote_root'] as String;
      final fixtureName = config['fixture_name'] as String;
      final fixtureContent = config['fixture_content'] as String;
      final firstMarkerName = config['ssh_marker'] as String;
      final firstMarkerContent = config['ssh_marker_content'] as String;
      final secondMarkerName = config['ssh_marker2'] as String;
      final secondMarkerContent = config['ssh_marker2_content'] as String;
      const address = '127.0.0.1';
      const name = 'SALP native SSH fixture';
      final endpoint = '[$address]:$port';

      final dataDir = Platform.environment['SALP_DATA_DIR'];
      final home = Platform.environment['HOME'];
      expect(dataDir, isNotNull, reason: 'the wrapper must isolate the vault');
      expect(dataDir, endsWith('/vault'));
      expect(remoteRoot, isNot(home));
      if (home != null) {
        expect(dataDir, isNot(startsWith('$home/')));
        expect(remoteRoot, isNot(startsWith('$home/')));
      }
      expect(File('${fixtureRoot.path}/client_key').existsSync(), true);

      Future<void> until(
        bool Function() condition, {
        Duration timeout = const Duration(seconds: 30),
        String reason = 'condition',
      }) async {
        final deadline = DateTime.now().add(timeout);
        while (!condition() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(condition(), true, reason: reason);
        // Async SSH state can arrive before the next layout frame.
        await tester.pump();
      }

      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );

      List<dynamic> tabs() =>
          (tester.state<State<StatefulWidget>>(
                find.byType(Workbench),
              ) as dynamic).tabs
              as List<dynamic>;

      dynamic tabWhere(bool Function(dynamic tab) test) {
        for (final tab in tabs()) {
          if (test(tab)) return tab;
        }
        return null;
      }

      Future<void> nativeCommand(String command) async {
        await tester.pumpAndSettle();
        final terminalView = find.byType(TerminalView);
        expect(terminalView, findsOneWidget);
        final point = tester.getCenter(terminalView);
        final window = await _salpWindow();
        for (final arguments in [
          ['windowfocus', window],
          [
            'mousemove',
            '--window',
            window,
            '${point.dx.round()}',
            '${point.dy.round()}',
            'click',
            '1',
          ],
          ['type', '--clearmodifiers', '--delay', '2', command],
          ['key', 'Return'],
        ]) {
          final result = await Process.run('xdotool', arguments);
          expect(result.exitCode, 0, reason: '${result.stderr}');
        }
        await tester.pump(const Duration(milliseconds: 250));
      }

      app.main();
      await until(
        () => find.byKey(const Key('host-overview')).evaluate().isNotEmpty,
        reason: 'home screen did not appear',
      );
      expect(tabs(), isEmpty);
      expect(find.byType(TerminalView), findsNothing);
      expect(find.text('$name · SFTP'), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, '新建主机'));
      await tester.pumpAndSettle();
      await tester.enterText(field('名称'), name);
      await tester.enterText(field('地址'), address);
      await tester.enterText(field('端口'), '$port');
      await tester.enterText(field('用户名'), username);
      await tester.ensureVisible(find.text('使用本机 ssh-agent'));
      await tester.tap(find.widgetWithText(SwitchListTile, '使用本机 ssh-agent'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('host-editor-save')));
      await tester.tap(find.byKey(const Key('host-editor-save')));
      await until(
        () => find.byKey(const Key('host-editor-save')).evaluate().isEmpty,
        reason: 'host editor did not close',
      );

      final repo = tester.widget<Workbench>(find.byType(Workbench)).repository;
      expect(repo.hosts, hasLength(1));
      final stored = repo.hosts.single;
      expect(stored.name, name);
      expect(stored.address, address);
      expect(stored.port, port);
      expect(stored.username, username);
      expect(stored.protocol, Protocol.ssh);
      expect(stored.endpoint, endpoint);
      expect(repo.credentials[stored.id]?.useAgent, true);
      expect(repo.knownHosts.containsKey(endpoint), false);
      expect(find.byKey(Key('host-card-${stored.id}')), findsOneWidget);
      expect(tabs(), isEmpty);

      // First click: the native host-key challenge must not create a live SSH
      // session.  A read-only terminal pane may already be mounted while the
      // handshake is stopped at verification.
      await tester.tap(find.byKey(Key('host-inspect-${stored.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-connect')));
      await tester.pump();
      await until(
        () => find.text('确认首次连接的主机密钥').evaluate().isNotEmpty,
        reason: 'real host-key challenge did not appear',
      );
      expect(repo.knownHosts.containsKey(endpoint), false);
      expect(find.textContaining('· 已连接'), findsNothing);
      expect(tabs(), hasLength(1));
      final pendingTab = tabWhere((tab) => tab.terminal != null);
      expect(pendingTab, isNotNull);
      expect(pendingTab.title, name);
      final pendingTerminal = pendingTab.terminal as TerminalSession;
      expect(pendingTerminal.connected, false);
      expect(pendingTerminal.ssh, isNull);
      expect(
        File('$remoteRoot/$firstMarkerName').existsSync(),
        false,
        reason: 'no command may run before trust',
      );

      // Trusting only pins the key.  It must not retry or connect silently.
      await tester.tap(find.text('信任并保存这把密钥'));
      await until(
        () => repo.knownHosts[endpoint] == 'ssh-ed25519 $fingerprint',
        reason: 'trusted host key was not pinned',
      );
      await until(
        () => find
            .text(appStrings.transportErrorHostKeySaved)
            .evaluate()
            .isNotEmpty,
        reason: 'manual retry notice did not appear',
      );
      expect(
        find.textContaining('· ${appStrings.transportStatusConnected}'),
        findsNothing,
      );
      final trustedTab = tabWhere((tab) => tab.terminal != null);
      expect(trustedTab, isNotNull);
      final trustedTerminal = trustedTab.terminal as TerminalSession;
      expect(trustedTerminal.connected, false);
      expect(trustedTerminal.ssh, isNull);
      expect(File('$remoteRoot/$firstMarkerName').existsSync(), false);

      // Close the failed attempt, then the user explicitly clicks the host.
      await tester.tap(find.byTooltip('关闭会话'));
      await tester.pumpAndSettle();
      await until(() => tabs().isEmpty, reason: 'failed tab did not close');
      expect(find.byType(TerminalView), findsNothing);

      await tester.tap(find.byKey(Key('host-inspect-${stored.id}')));

      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('host-detail-connect')));
      await tester.pump();
      await until(
        () => find
            .textContaining('$username@$endpoint · 已连接')
            .evaluate()
            .isNotEmpty,
        reason: 'second explicit click did not connect',
      );
      expect(find.text('确认首次连接的主机密钥'), findsNothing);
      final sshTab = tabWhere((tab) => tab.terminal != null);
      expect(sshTab, isNotNull);
      final sshTerminal = sshTab.terminal as TerminalSession;
      // The current Workbench labels SSH tabs with the bare host label and
      // only appends " · SFTP" for file tabs.  Assert the rendered product.
      expect(sshTab.title, name);
      expect(sshTerminal.connected, true, reason: sshTerminal.error);
      expect(sshTerminal.ssh, isNotNull);
      expect(sshTerminal.host?.endpoint, endpoint);

      // The marker is written only when the remote shell sees SSH_CONNECTION,
      // so a local terminal cannot satisfy this step.  It is an absolute path
      // inside the wrapper-owned fixture directory, never the account's home.
      final firstMarker = File('$remoteRoot/$firstMarkerName');
      await nativeCommand(
        'test -n "\$SSH_CONNECTION" && '
        'printf %s ${_shellQuote(firstMarkerContent)} > '
        '${_shellQuote(firstMarker.path)}',
      );
      await until(
        firstMarker.existsSync,
        reason: 'remote SSH command did not write its marker',
      );
      expect(await firstMarker.readAsString(), firstMarkerContent);

      // Independent SFTP tab: a separate SSH connection owned by SftpSession.
      await tester.tap(find.byTooltip('打开独立 SFTP 标签'));
      await tester.pump();
      await until(() {
        final tab = tabWhere((tab) => tab.files != null);
        return tab != null;
      }, reason: 'SFTP tab did not open');
      final sftpTab = tabWhere((tab) => tab.files != null);
      expect(sftpTab.title, '$name · SFTP');
      final files = sftpTab.files as SftpSession;
      await until(
        () => files.phase == SftpPhase.connected && !files.loading,
        reason: files.errorText ?? 'SFTP did not connect',
      );
      expect(files.error, isNull);
      expect(utf8.decode(files.path), remoteRoot);
      await until(
        () => files.entries.any((entry) => entry.filename == fixtureName),
        reason: 'fixture file was not listed by SFTP',
      );
      await until(
        () => find.text(remoteRoot).evaluate().isNotEmpty,
        reason: 'SFTP view did not render its remote start directory',
      );

      final listed = files.entries.map((entry) => entry.filename).toList()
        ..sort();
      final expected = [fixtureName, firstMarkerName]..sort();
      expect(
        listed,
        expected,
        reason:
            'SFTP must start in $remoteRoot and must not enumerate the user home',
      );
      expect(listed, isNot(contains('.ssh')));
      expect(listed, isNot(contains('.bashrc')));

      // Open the real remote file and assert exact bytes from SFTP, not echo.
      await until(
        () => find.text(fixtureName).evaluate().isNotEmpty,
        reason: 'fixture file was not rendered by the SFTP view',
      );
      await tester.tap(find.text(fixtureName));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) => w is SelectableText && w.data == fixtureContent,
        ),
        findsOneWidget,
        reason: 'SFTP preview did not contain the exact fixture bytes',
      );
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) => w is SelectableText && w.data == fixtureContent,
        ),
        findsNothing,
      );

      expect(tabWhere((tab) => tab.terminal != null)?.title, name);
      expect(tabWhere((tab) => tab.files != null)?.title, '$name · SFTP');
      expect(identical(sshTerminal.ssh, files.connection), false);
      expect(
        identical(sshTerminal.ssh!.client, files.connection!.client),
        false,
      );
      expect(sshTerminal.connected, true);
      expect(files.phase, SftpPhase.connected);

      // Close SFTP through its own tab close button, not by closing the app or
      // the SSH terminal.  The SSH session must remain usable for a new command.
      final sftpTitle = find.text('$name · SFTP');
      final tabRow = find
          .ancestor(of: sftpTitle, matching: find.byType(Row))
          .first;
      final sftpClose = find.descendant(
        of: tabRow,
        matching: find.byTooltip('关闭会话'),
      );
      expect(sftpClose, findsOneWidget);
      await tester.tap(sftpClose);
      await tester.pumpAndSettle();
      await until(
        () => tabWhere((tab) => tab.files != null) == null,
        reason: 'SFTP tab did not close',
      );
      expect(find.text('$name · SFTP'), findsNothing);
      expect(files.closed, true);
      expect(tabWhere((tab) => tab.terminal != null)?.title, name);
      expect(sshTerminal.connected, true);
      expect(sshTerminal.ssh, isNotNull);
      expect(find.textContaining('$username@$endpoint · 已连接'), findsOneWidget);

      final secondMarker = File('$remoteRoot/$secondMarkerName');
      await nativeCommand(
        'test -n "\$SSH_CONNECTION" && '
        'printf %s ${_shellQuote(secondMarkerContent)} > '
        '${_shellQuote(secondMarker.path)}',
      );
      await until(
        secondMarker.existsSync,
        reason: 'SSH did not survive closing the independent SFTP tab',
      );
      expect(await secondMarker.readAsString(), secondMarkerContent);
      expect(await firstMarker.readAsString(), firstMarkerContent);
      expect(sshTerminal.connected, true);
      expect(sshTerminal.ssh, isNotNull);

      debugPrint(
        'SALP_SSH_SFTP_UI_OK host-key-pin=manual-retry '
        'ssh-exec=SSH_CONNECTION sftp=independent sftp-close=ssh-survives',
      );
      await tester.pumpWidget(const SizedBox());
    },
    skip: fixture == null,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

String _shellQuote(String value) => "'${value.replaceAll("'", "'\\''")}'";

Future<String> _salpWindow() async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (DateTime.now().isBefore(deadline)) {
    final result = await Process.run('xdotool', [
      'search',
      '--name',
      r'^salp$',
    ]);
    if (result.exitCode == 0) {
      final ids = result.stdout
          .toString()
          .trim()
          .split('\n')
          .where((id) => id.isNotEmpty);
      if (ids.isNotEmpty) return ids.first;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  throw StateError('salp native window was not found by xdotool');
}
