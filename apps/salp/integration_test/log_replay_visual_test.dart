import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/log_replay.dart';
import 'package:salp/core/platform_files.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/session_log.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'real SSH output survives encrypted storage and timed local replay',
    (tester) async {
      final config =
          jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
      final directory = await Directory.systemTemp.createTemp(
        'salp-replay-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        preset: AppearancePreset.termiusBlueGray,
        language: 'zh',
        themeMode: AppearanceThemeMode.dark,
      );
      final host = Host(
        id: 'fixture',
        name: '开发环境',
        address: '127.0.0.1',
        port: config['port'] as int,
        username: config['username'] as String,
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      await repo.save();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      await tester.tap(find.byKey(const Key('host-inspect-fixture')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-connect')));
      await until(
        tester,
        () =>
            workbench.tabs.isNotEmpty &&
            workbench.tabs.last.terminal.connected as bool,
      );
      final session = workbench.tabs.last.terminal as TerminalSession;
      addTearDown(session.close);
      await until(tester, () => session.log != null);
      // Interactive shell editors can echo despite stty and put the whole
      // command in a title. Use a plain shell and markers absent from input.
      await session.send("exec /bin/sh\n");
      await session.send("stty -echo; PS1=''; printf 'REPLAY_%s\\n' READY\n");
      await until(
        tester,
        () => session.terminal.buffer.getText().contains('REPLAY_READY'),
      );
      await session.stopLog();
      await session.startLog(repo);
      final file = session.log!.file;
      final recordingClock = Stopwatch()..start();
      await session.send(
        "printf '\\033[32mREPLAY_%s\\033[0m\\n' FIRST; sleep 2; printf 'Progress 10%%\\r\\033[2KREPLAY_%s 完成🙂\\n' MIDDLE; sleep 2; printf '\\033]0;REPLAY_%s\\007REPLAY_%s\\n' HIDDEN LAST\n",
      );
      await until(
        tester,
        () => session.terminal.buffer.getText().contains('REPLAY_LAST'),
      );
      final originalColumns = session.terminal.viewWidth;
      final originalRows = session.terminal.viewHeight;
      session.terminal.resize(80, 24);
      await session.send("printf 'REPLAY_%s\\n' RESIZED\n");
      await until(
        tester,
        () => session.terminal.buffer.getText().contains('REPLAY_RESIZED'),
      );
      recordingClock.stop();
      await session.stopLog();
      final encrypted = await file.readAsBytes();
      expect(latin1.decode(encrypted), isNot(contains('REPLAY_FIRST')));
      final rows = await SessionLog.read(File(file.path), repo.key);
      final events = await SessionLog.read(
        File(file.path),
        repo.key,
        includeEvents: true,
      );
      expect(
        events.where((r) => r['event'] == 'resize').length,
        greaterThanOrEqualTo(2),
      );
      final raw = rows.map((row) => row['text'] as String).join();
      expect(raw, contains('\x1b[32mREPLAY_FIRST'));
      expect(raw, contains('REPLAY_MIDDLE 完成🙂'));
      expect(raw, contains('REPLAY_HIDDEN'));
      final timeline = LogReplay.parse(events)!;
      expect(timeline.duration.inMilliseconds, greaterThanOrEqualTo(3500));
      expect(
        timeline.textAt(const Duration(milliseconds: 100)),
        contains('REPLAY_FIRST'),
      );
      expect(timeline.textAt(Duration.zero), isNot(contains('REPLAY_MIDDLE')));
      expect(
        timeline.textAt(timeline.duration),
        contains('REPLAY_MIDDLE 完成🙂\nREPLAY_LAST'),
      );
      expect(
        timeline.textAt(timeline.duration),
        isNot(contains('REPLAY_HIDDEN')),
      );
      expect(timeline.terminal.viewWidth, 80);
      expect(timeline.terminal.viewHeight, 24);
      timeline.textAt(Duration.zero);
      expect(timeline.terminal.viewWidth, originalColumns);
      expect(timeline.terminal.viewHeight, originalRows);

      await tester.tap(find.byKey(const Key('library-tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-logs')));
      await until(
        tester,
        () =>
            find.byKey(ValueKey('log-row-${file.path}')).evaluate().isNotEmpty,
      );
      await tester.tap(find.byKey(ValueKey('log-row-${file.path}')));
      await until(
        tester,
        () => find.byKey(const Key('log-replay-view')).evaluate().isNotEmpty,
      );
      await tester.tap(find.byKey(const Key('log-replay-view')));
      await tester.pumpAndSettle();
      final text = find.byKey(const Key('log-replay-text'));
      String output() =>
          tester.widget<TerminalView>(text).terminal.buffer.getText();
      void expectGreenVisible() {
        final render = tester.state<TerminalViewState>(text).renderTerminal;
        final buffer = tester.widget<TerminalView>(text).terminal.buffer;
        final viewport = tester.getRect(
          find.byKey(const Key('log-replay-viewport')),
        );
        var visible = false;
        for (var y = 0; y < buffer.lines.length; y++) {
          for (var x = 0; x < buffer.lines[y].length; x++) {
            if (buffer.lines[y].getCodePoint(x) == 82 &&
                buffer.lines[y].getForeground(x) == (CellColor.named | 2)) {
              final cell = render.localToGlobal(
                render.getOffset(CellOffset(x, y)),
              );
              visible = visible || viewport.contains(cell);
            }
          }
        }
        expect(
          visible,
          true,
          reason: 'green SSH output must be visible on screen',
        );
      }

      final slider = find.byKey(const Key('log-replay-seek'));
      final play = find.byKey(const Key('log-replay-play'));
      final restart = find.byKey(const Key('log-replay-restart'));
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      UiRecording? recording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/replay-workflow.mp4');
      addTearDown(() async => recording?.stop());
      expect(output(), isNot(contains('REPLAY_LAST')));
      await tester.tap(play);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(play);
      await tester.pump();
      final paused = tester.widget<Slider>(slider).value;
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.widget<Slider>(slider).value, paused);
      expect(output(), contains('REPLAY_FIRST'));
      expect(output(), isNot(contains('REPLAY_MIDDLE')));
      final terminalView = tester.widget<TerminalView>(text);
      expect(terminalView.readOnly, true);
      expect(terminalView.autoResize, false);
      expectGreenVisible();
      await tester.tap(play);
      await until(tester, () => output().contains('REPLAY_MIDDLE'));
      await tester.tap(play);
      await tester.pump();
      expect(output(), isNot(contains('REPLAY_LAST')));
      await shot(tester, root, 'replay-zh-1280');
      await tester.tap(find.byKey(const Key('log-replay-speed')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2×').last);
      await tester.pumpAndSettle();
      await tester.tap(play);
      await until(tester, () => output().contains('REPLAY_RESIZED'));
      await tester.pump();
      expect(
        tester.widget<Slider>(slider).value,
        tester.widget<Slider>(slider).max,
      );
      expect(output(), isNot(contains('REPLAY_HIDDEN')));
      expect(tester.widget<TerminalView>(text).terminal.viewWidth, 80);
      expect(find.text('80 × 24'), findsOneWidget);
      await tester.tapAt(tester.getTopLeft(slider) + const Offset(24, 20));
      await tester.pump();
      expect(output(), isNot(contains('REPLAY_MIDDLE')));
      await tester.tap(play);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const Key('session-tab-0')));
      await tester.pump();
      final hiddenPosition = tester
          .widget<Slider>(
            find.byKey(const Key('log-replay-seek'), skipOffstage: false),
          )
          .value;
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.byKey(const Key('library-tab')));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(slider).value, hiddenPosition);
      await tester.tap(restart);
      await tester.pumpAndSettle();
      await recording?.stop();
      recording = null;

      final exported = File('${directory.path}/export.txt');
      PlatformFiles.saveFileOverrideForTesting =
          ({
            required String fileName,
            required Uint8List bytes,
            required String mimeType,
          }) async {
            await exported.writeAsBytes(bytes);
            return exported.uri;
          };
      addTearDown(() => PlatformFiles.saveFileOverrideForTesting = null);
      await tester.tap(find.byKey(const Key('log-export')));
      await until(tester, () => exported.existsSync());
      expect(await exported.readAsString(), raw);
      await tester.tap(find.byKey(const Key('log-raw-view')));
      await tester.pumpAndSettle();
      expect(find.textContaining('REPLAY_HIDDEN'), findsOneWidget);
      await tester.tap(find.byKey(const Key('log-readable-view')));
      await tester.pumpAndSettle();
      expect(find.textContaining('REPLAY_LAST'), findsOneWidget);
      expect(find.textContaining('REPLAY_HIDDEN'), findsNothing);
      await tester.tap(find.byKey(const Key('log-replay-view')));
      await tester.pumpAndSettle();
      for (final locale in ['zh', 'en']) {
        repo.appearance.value = repo.appearance.value.copyWith(
          language: locale,
        );
        for (final width in [390.0, 1280.0]) {
          tester.view.physicalSize = Size(width, 800);
          await tester.pumpAndSettle();
          await tester.tap(restart);
          await tester.pumpAndSettle();
          expect(output(), isNot(contains('REPLAY_LAST')));
          await tester.tap(play);
          await until(tester, () => output().contains('REPLAY_MIDDLE'));
          await tester.tap(play);
          await tester.pumpAndSettle();
          expect(output(), contains('REPLAY_FIRST'));
          expect(output(), contains('REPLAY_MIDDLE 完成🙂'));
          expect(output(), isNot(contains('REPLAY_LAST')));
          expectGreenVisible();
          await shot(tester, root, 'replay-$locale-${width.toInt()}');
          expect(tester.takeException(), isNull);
        }
      }
      expect(await file.readAsBytes(), encrypted);
      expect(await SessionLog.read(File(file.path), repo.key), rows);
      debugPrint(
        'LOG_REPLAY_OK real-ssh encrypted-reload ANSI-green-visible readonly recorded-resize backward-size-restore timed-output pause seek speed end restart hidden-pause raw-export-unchanged zh-en-390-1280 duration-ms=${timeline.duration.inMilliseconds} records=${rows.length} elapsed-ms=${recordingClock.elapsedMilliseconds}',
      );
      await tester.pumpWidget(const SizedBox());
    },
    skip: fixture == null,
  );
}
