import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/tunnels.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

List<TerminalSession> sessions(dynamic state) => [
  for (final dynamic tab in state.tabs)
    if (tab.terminal != null) tab.terminal as TerminalSession,
];

Future<void> payload(Tunnel tunnel, int echoPort) async {
  final socket = await Socket.connect('127.0.0.1', tunnel.listenPort);
  final input = StreamIterator<int>(socket.expand((bytes) => bytes));
  Future<List<int>> read(int count) async {
    final result = <int>[];
    for (var i = 0; i < count; i++) {
      expect(await input.moveNext().timeout(const Duration(seconds: 5)), true);
      result.add(input.current);
    }
    return result;
  }

  try {
    if (tunnel.kind == TunnelKind.dynamic) {
      socket.add([5, 1, 0]);
      expect(await read(2), [5, 0]);
      socket.add([5, 1, 0, 1, 127, 0, 0, 1, echoPort >> 8, echoPort & 255]);
      expect((await read(10)).take(2), [5, 0]);
    }
    socket.add([0, 1, 128, 255]);
    expect(await read(4), [0, 1, 128, 255]);
  } finally {
    socket.destroy();
    await input.cancel();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'saved forwarding rules reload, edit, restart and carry real SSH traffic',
    (tester) async {
      final config =
          jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
      final dir = await Directory.systemTemp.createTemp(
        'salp-forwarding-native-',
      );
      final echo = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final peers = <Socket>[];
      final listener = echo.listen((socket) {
        peers.add(socket);
        socket.listen(socket.add);
      });
      addTearDown(() async {
        for (final socket in peers) {
          socket.destroy();
        }
        await listener.cancel();
        await echo.close();
        await dir.delete(recursive: true);
      });
      var repo = Repository(dir, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        preset: AppearancePreset.termiusBlueGray,
        language: 'zh',
        themeMode: bool.fromEnvironment('SALP_LIGHT_WORKFLOWS')
            ? AppearanceThemeMode.light
            : AppearanceThemeMode.dark,
      );
      final host = Host(
        id: 'fixture',
        name: '开发跳板',
        address: '127.0.0.1',
        port: config['port'] as int,
        username: config['username'] as String,
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      Future<void> show() async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: SalpRepositoryApp(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(Workbench))).brightness,
          const bool.fromEnvironment('SALP_LIGHT_WORKFLOWS')
              ? Brightness.light
              : Brightness.dark,
        );
        await tester.tap(find.byKey(const Key('library-nav-tunnels')));
        await tester.pumpAndSettle();
      }

      await show();
      await shot(tester, root, 'forwarding-empty');
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      UiRecording? wizardRecording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/forwarding-wizard.mp4');
      addTearDown(() async => wizardRecording?.stop());
      Future<void> captureStep(String name) async {
        await tester.pump(const Duration(seconds: 1));
        await wizardRecording?.capture();
        await shot(tester, root, name);
      }

      for (final entry in [('数据库访问', '本地'), ('远程回调', '远程'), ('开发代理', '动态')]) {
        await tester.tap(find.byKey(const Key('forwarding-new')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(entry.$2));
        await tester.pumpAndSettle();
        await captureStep('forwarding-wizard-${entry.$2}-type');
        expect(find.byKey(const Key('forwarding-save')), findsNothing);
        await tester.tap(find.byKey(const Key('forwarding-next')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('forwarding-name')),
          entry.$1,
        );
        if (entry.$2 == '本地') {
          await tester.tap(find.byKey(const Key('library-nav-keys')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('library-nav-tunnels')));
          await tester.pumpAndSettle();
          await shot(tester, root, 'forwarding-return-to-draft');
          expect(find.text('数据库访问'), findsOneWidget);
          await captureStep('forwarding-wizard-host');
        }
        await tester.tap(find.byKey(const Key('forwarding-next')));
        await tester.pumpAndSettle();
        if (entry.$2 == '本地') {
          await tester.enterText(
            find.byKey(const Key('forwarding-listen')),
            '65536',
          );
          await tester.tap(find.byKey(const Key('forwarding-next')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('forwarding-listen')), findsOneWidget);
          await shot(tester, root, 'forwarding-wizard-invalid-port');
        }
        // The live binding caches the last EditableText. Clicking Continue
        // takes focus away; tap the same field again before correcting it.
        await tester.tap(find.byKey(const Key('forwarding-listen')));
        await tester.pump();
        await tester.enterText(find.byKey(const Key('forwarding-listen')), '0');
        await tester.pump();
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('forwarding-listen')))
              .controller!
              .text,
          '0',
          reason: 'corrected listen port reaches the real field',
        );
        if (entry.$2 != '动态') {
          await tester.enterText(
            find.byKey(const Key('forwarding-port')),
            '${echo.port}',
          );
        } else {
          expect(find.byKey(const Key('forwarding-target')), findsNothing);
          expect(find.byKey(const Key('forwarding-port')), findsNothing);
        }
        await captureStep('forwarding-wizard-${entry.$2}-ports');
        await tester.tap(find.byKey(const Key('forwarding-next')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('forwarding-save')),
          findsOneWidget,
          reason: 'valid endpoint advances to review',
        );
        await captureStep('forwarding-wizard-${entry.$2}-review');
        if (entry.$2 == '本地') {
          await wizardRecording?.stop();
          wizardRecording = null;
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          await shot(tester, root, 'forwarding-wizard-review-390');
          await tester.tap(find.byKey(const Key('forwarding-back')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('forwarding-back')));
          await tester.pumpAndSettle();
          expect(find.text('数据库访问'), findsOneWidget);
          await shot(tester, root, 'forwarding-wizard-host-390');
          await tester.tap(find.byKey(const Key('forwarding-next')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('forwarding-next')));
          await tester.pumpAndSettle();
          tester.view.physicalSize = const Size(1280, 800);
          await tester.pumpAndSettle();
        }
        final before = repo.forwardingRules.length;
        await tester.tap(find.byKey(const Key('forwarding-save')));
        await until(tester, () => repo.forwardingRules.length == before + 1);
        await tester.pumpAndSettle();
        if (entry.$2 == '本地') {
          await shot(tester, root, 'forwarding-wizard-saved-form');
        }
        if (entry.$2 == '动态') {
          expect(repo.forwardingRules.last.target, isEmpty);
          expect(repo.forwardingRules.last.targetPort, 0);
        }
        await tester.tap(find.byKey(const Key('forwarding-editor-close')));
        await tester.pumpAndSettle();
      }
      final dynamic original = tester.state(find.byType(Workbench));
      expect(
        original.tabs,
        isEmpty,
        reason: 'saving rules never starts a connection',
      );
      await tester.pumpWidget(const SizedBox());
      repo = Repository(dir, Uint8List(32));
      await repo.load();
      expect(repo.forwardingRules.map((rule) => rule.name), [
        '数据库访问',
        '远程回调',
        '开发代理',
      ]);
      await show();
      final dynamic state = tester.state(find.byType(Workbench));
      expect(state.tabs, isEmpty, reason: 'vault reload does not auto-start');
      await shot(tester, root, 'forwarding-restored');
      UiRecording? recording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/forwarding-workflow.mp4');
      addTearDown(() async => recording?.stop());
      for (final rule in repo.forwardingRules.toList()) {
        Tunnel? running() =>
            sessions(state)
                .expand((session) => session.tunnels)
                .where((tunnel) => tunnel.ruleId == rule.id && tunnel.active)
                .firstOrNull;
        await tester.tap(find.byKey(ValueKey('forwarding-toggle-${rule.id}')));
        await until(tester, () => running() != null);
        final tunnel = running()!;
        await payload(tunnel, echo.port);
        expect(
          sessions(state),
          hasLength(1),
          reason: 'rules reuse the current SSH transport',
        );
        await tester.pumpAndSettle();
        await shot(tester, root, 'forwarding-${rule.kind.name}-running');
        await tester.tap(find.byKey(ValueKey('forwarding-toggle-${rule.id}')));
        await until(tester, () => !tunnel.active);
        await expectLater(
          Socket.connect(
            '127.0.0.1',
            tunnel.listenPort,
            timeout: const Duration(seconds: 2),
          ),
          throwsA(isA<SocketException>()),
        );
        debugPrint(
          'FORWARDING_${rule.kind.name.toUpperCase()}_OK binary-roundtrip stop-port-closed',
        );
        if (rule.kind == TunnelKind.local) {
          await tester.tap(find.byKey(ValueKey('forwarding-rule-${rule.id}')));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('forwarding-name')),
            '数据库访问 · 已修改',
          );
          await tester.tap(find.byKey(const Key('forwarding-save')));
          await until(
            tester,
            () => repo.forwardingRules.first.name.endsWith('已修改'),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('forwarding-editor-close')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(ValueKey('forwarding-toggle-${rule.id}')),
          );
          await until(tester, () => running() != null);
          await payload(running()!, echo.port);
          await tester.tap(
            find.byKey(ValueKey('forwarding-toggle-${rule.id}')),
          );
          await until(tester, () => running() == null);
          debugPrint('FORWARDING_RESTART_OK edited-rule same-SSH-session');
        }
      }
      final dynamicRule = repo.forwardingRules.last;
      await tester.tap(
        find.byKey(ValueKey('forwarding-toggle-${dynamicRule.id}')),
      );
      await until(
        tester,
        () => sessions(state).single.tunnels.any((tunnel) => tunnel.active),
      );
      final active = sessions(state).single.tunnels.last;
      await sessions(state).single.send('exit\n');
      await until(tester, () => !active.active);
      await expectLater(
        Socket.connect(
          '127.0.0.1',
          active.listenPort,
          timeout: const Duration(seconds: 2),
        ),
        throwsA(isA<SocketException>()),
      );
      final latest = Repository(dir, Uint8List(32));
      await latest.load();
      expect(latest.forwardingRules.first.name, '数据库访问 · 已修改');
      await shot(tester, root, 'forwarding-stopped');
      await recording?.stop();
      recording = null;
      await repo.update((draft) {
        draft.appearance.value = draft.appearance.value.copyWith(
          language: 'en',
        );
      });
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('forwarding-rule-${dynamicRule.id}')),
      );
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await shot(tester, root, 'forwarding-editor-en-390');
      await tester.ensureVisible(
        find.byKey(const Key('forwarding-open-wizard')),
      );
      await tester.tap(find.byKey(const Key('forwarding-open-wizard')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'forwarding-wizard-en-390');
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'forwarding-wizard-ports-en-390');
      expect(find.byKey(const Key('forwarding-target')), findsNothing);
      expect(tester.takeException(), isNull);
      for (final session in sessions(state)) {
        await session.close();
      }
      await tester.pumpWidget(const SizedBox());
      debugPrint(
        'FORWARDING_RULES_OK four-step-wizard per-step-validation shared-draft save reload-no-autostart edit restart local remote SOCKS5 unexpected-exit-cleanup zh-en-390-1280',
      );
    },
    skip: fixture == null,
  );
}
