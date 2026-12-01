import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/background.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/background_settings.dart';
import 'package:salp/ui/background_surface.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'profile_frame_support.dart';

const _window = Size(1280, 720);
const _rounds = 3;
const _dragSteps = 66;
const _postDrag = Duration(milliseconds: 300);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'profile: background opacity and blur sliders under real timed drags',
    (tester) async {
      expect(
        kProfileMode,
        isTrue,
        reason: 'run with flutter drive --profile so FrameTiming is meaningful',
      );
      tester.view.physicalSize = _window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final recorder = ProfileFrameRecorder();
      addTearDown(recorder.dispose);

      final label = benchmarkLabel();
      final result = await _backgroundScenario(tester, recorder, label);
      await writeBenchmarkEvidence(
        'frame_benchmark_${label}_background.json',
        result,
      );

      final summary = result['summary'] as Map<String, Object?>;
      final frames = summary['frames'] as int;
      expect(
        frames,
        greaterThanOrEqualTo(120),
        reason: 'needs at least 120 real frames for the scenario',
      );
      final writes = result['writes'] as Map<String, Object?>;
      expect(writes['opacityAndBlurChanged'], isTrue);
      expect(writes['eachRoundChanged'], isTrue);
      printFrameSummary(
        '${label}_background',
        summary,
        detail:
            'updates=${writes['updateCalls']} '
            'completed=${writes['writesCompleted']} '
            'dragCalls=${writes['callsDuringDrag']} '
            'vaultBytes=${result['vaultBytes']}',
      );
    },
  );

  testWidgets('profile: touch scroll of a real local PTY inside TerminalView', (
    tester,
  ) async {
    expect(
      kProfileMode,
      isTrue,
      reason: 'run with flutter drive --profile so FrameTiming is meaningful',
    );
    tester.view.physicalSize = _window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final recorder = ProfileFrameRecorder();
    addTearDown(recorder.dispose);

    final label = benchmarkLabel();
    final result = await _terminalScenario(tester, recorder, label);
    await writeBenchmarkEvidence(
      'frame_benchmark_${label}_terminal.json',
      result,
    );

    final summary = result['summary'] as Map<String, Object?>;
    final frames = summary['frames'] as int;
    expect(
      frames,
      greaterThanOrEqualTo(120),
      reason: 'needs at least 120 real frames for the scenario',
    );
    final scroll = result['scroll'] as Map<String, Object?>;
    expect(scroll['eachRoundMoved'], isTrue);
    expect(scroll['maxScrollExtent'] as double, greaterThan(0));
    printFrameSummary(
      '${label}_terminal',
      summary,
      detail:
          'scrollbackLines=${scroll['scrollbackLines']} '
          'maxScrollExtent=${scroll['maxScrollExtent']}',
    );
  });
}

Future<Map<String, Object?>> _backgroundScenario(
  WidgetTester tester,
  ProfileFrameRecorder recorder,
  String label,
) async {
  final directory = Directory(
    '${benchmarkDataRoot().path}/profile-bg-$label-'
    '${DateTime.now().microsecondsSinceEpoch}',
  )..createSync(recursive: true);
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  final repo = BenchRepository(directory, Uint8List(32));
  final vaultBytes = await _buildVault(repo);
  final imageBytes = File('${directory.path}/backgrounds/bench.image')
      .lengthSync();

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BackgroundSettingsPanel(repository: repo),
        ),
      ),
    ),
  );
  await waitUntil(
    tester,
    () => find.byType(BackgroundSurface).evaluate().isNotEmpty,
    reason: 'background settings preview',
  );
  await tester.pump(const Duration(milliseconds: 500));
  final slider0 = find.byType(Slider).at(0);
  final slider1 = find.byType(Slider).at(1);
  await tester.ensureVisible(slider1);
  await tester.pump();

  // Warm up image decode, layout and the first commit path before measuring.
  await realClockDrag(tester, slider0, const Offset(35, 0), steps: 18);
  await tester.pump(_postDrag);
  await repo.drain();
  await tester.pump();
  repo.resetCounters();

  final initial = repo.appearance.value.background;
  final rounds = <Map<String, Object?>>[];
  final frames = <Map<String, Object?>>[];
  var eachRoundChanged = true;
  for (var round = 0; round < _rounds; round++) {
    final direction = round.isEven ? 1.0 : -1.0;
    final opacity = await _measureSliderDrag(
      tester: tester,
      recorder: recorder,
      repo: repo,
      sliderIndex: 0,
      dx: 75 * direction,
      round: round,
    );
    final blur = await _measureSliderDrag(
      tester: tester,
      recorder: recorder,
      repo: repo,
      sliderIndex: 1,
      dx: -75 * direction,
      round: round,
    );
    frames.addAll(opacity['frames'] as List<Map<String, Object?>>);
    frames.addAll(blur['frames'] as List<Map<String, Object?>>);
    final changed = opacity['changed'] as bool && blur['changed'] as bool;
    eachRoundChanged &= changed;
    rounds.add(<String, Object?>{
      'round': round,
      'changed': changed,
      'opacity': opacity,
      'blur': blur,
    });
  }

  final summary = summarizeFrames(frames);
  return <String, Object?>{
    'scenario': 'background_slider_drag',
    'label': label,
    'profileMode': kProfileMode,
    'physicalSize': <String, Object?>{
      'width': tester.view.physicalSize.width,
      'height': tester.view.physicalSize.height,
    },
    'devicePixelRatio': tester.view.devicePixelRatio,
    'vaultBytes': vaultBytes,
    'imageBytes': imageBytes,
    'initial': _backgroundJson(initial),
    'final': _backgroundJson(repo.appearance.value.background),
    'rounds': rounds,
    'writes': <String, Object?>{
      'updateCalls': repo.updateCalls,
      'writesCompleted': repo.writesCompleted,
      'callsDuringDrag': rounds.fold<int>(
        0,
        (sum, round) =>
            sum +
            ((round['opacity'] as Map)['callsDuringDrag'] as int) +
            ((round['blur'] as Map)['callsDuringDrag'] as int),
      ),
      'writeLatencyMs': percentiles(repo.writeLatencyMs),
      'writeLatencyMaxMs': repo.writeLatencyMs.isEmpty
          ? 0
          : repo.writeLatencyMs.reduce((a, b) => a > b ? a : b),
      'warmupExcluded': true,
      'opacityAndBlurChanged':
          repo.appearance.value.background.opacity != initial.opacity &&
          repo.appearance.value.background.blur != initial.blur,
      'eachRoundChanged': eachRoundChanged,
    },
    'frames': frames,
    'summary': summary,
  };
}

Future<Map<String, Object?>> _measureSliderDrag({
  required WidgetTester tester,
  required ProfileFrameRecorder recorder,
  required BenchRepository repo,
  required int sliderIndex,
  required double dx,
  required int round,
}) async {
  final finder = find.byType(Slider).at(sliderIndex);
  final before = repo.appearance.value.background;
  final center = tester.getCenter(finder);
  final hitTestable = finder.hitTestable().evaluate().isNotEmpty;
  final callsBefore = repo.updateCalls;
  final firstTiming = recorder.count;
  final startUs =
      SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
  final dragWatch = Stopwatch()..start();
  await realClockDrag(tester, finder, Offset(dx, 0), steps: _dragSteps);
  dragWatch.stop();
  await tester.pump(const Duration(milliseconds: 32));
  final endUs =
      SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
  await tester.pump(_postDrag);
  final callsDuringDrag = repo.updateCalls - callsBefore;
  final completedAtDragEnd = repo.writesCompleted;
  final drainWatch = Stopwatch()..start();
  await repo.drain();
  drainWatch.stop();
  // The engine may batch FrameTimings for up to about a second.
  await tester.pump(const Duration(seconds: 2));
  final captured = framesInWindow(recorder, firstTiming, startUs, endUs);
  await tester.pump();
  final after = repo.appearance.value.background;
  final changed = sliderIndex == 0
      ? after.opacity != before.opacity
      : after.blur != before.blur;
  final slider = sliderIndex == 0 ? 'opacity' : 'blur';
  final tagged = <Map<String, Object?>>[
    for (final frame in captured)
      <String, Object?>{...frame, 'round': round, 'slider': slider},
  ];
  return <String, Object?>{
    'slider': slider,
    'frames': tagged,
    'dragMs': dragWatch.elapsedMilliseconds,
    'centerX': center.dx,
    'centerY': center.dy,
    'hitTestable': hitTestable,
    'callsDuringDrag': callsDuringDrag,
    'writesCompletedAtDragEnd': completedAtDragEnd,
    'drainMs': drainWatch.elapsedMilliseconds,
    'before': _backgroundJson(before),
    'after': _backgroundJson(after),
    'changed': changed,
  };
}

Future<Map<String, Object?>> _terminalScenario(
  WidgetTester tester,
  ProfileFrameRecorder recorder,
  String label,
) async {
  final directory = Directory(
    '${benchmarkDataRoot().path}/profile-terminal-$label-'
    '${DateTime.now().microsecondsSinceEpoch}',
  )..createSync(recursive: true);
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  final repo = Repository(directory, Uint8List(32));
  final backgrounds = Directory('${directory.path}/backgrounds')
    ..createSync(recursive: true);
  File('${backgrounds.path}/bench.image')
      .writeAsBytesSync(base64Decode(benchmarkBackgroundPngBase64));
  repo.appearance.value = const AppearanceSettings(
    background: BackgroundSettings(
      file: 'bench.image',
      opacity: .35,
      blur: 8,
      scope: BackgroundScope.both,
      fit: BackgroundFit.cover,
    ),
  );

  await tester.pumpWidget(SalpRepositoryApp(repository: repo));
  await tester.pumpAndSettle();
  final localTerminal = find.byTooltip('本地终端');
  await waitUntil(
    tester,
    () => localTerminal.evaluate().isNotEmpty,
    reason: 'local terminal entry',
  );
  await tester.tap(localTerminal);
  await tester.pumpAndSettle();
  final dynamic workbench = tester.state(find.byType(Workbench));
  final dynamic session = workbench.tabs.first.terminal;
  await waitUntil(
    tester,
    () => session.connected as bool,
    reason: 'local PTY connected',
  );
  final terminalView = tester.widget<TerminalView>(find.byType(TerminalView));
  await session.send(
    "seq -f 'scrollback line %04g 0123456789abcdef' 1 420; "
    "printf 'SCROLL_READY\\n'\n",
  );
  await waitUntil(
    tester,
    () => terminalView.terminal.buffer.getText().contains('SCROLL_READY'),
    reason: 'real PTY scrollback output',
  );
  await waitUntil(
    tester,
    () => (_tryTerminalPosition(tester)?.maxScrollExtent ?? 0) > 0,
    reason: 'terminal scroll extent',
  );
  final lines = terminalView.terminal.buffer.lines.length;

  // Warm up the scroll gesture and re-anchor to the newest output.
  await realClockDrag(
    tester,
    find.byType(TerminalView),
    const Offset(0, 120),
    steps: 18,
  );
  await tester.pump(_postDrag);
  _terminalPosition(tester).jumpTo(_terminalPosition(tester).maxScrollExtent);
  await tester.pump();

  final rounds = <Map<String, Object?>>[];
  final frames = <Map<String, Object?>>[];
  var eachRoundMoved = true;
  var maxScrollExtent = 0.0;
  for (var round = 0; round < _rounds; round++) {
    final position = _terminalPosition(tester);
    maxScrollExtent = position.maxScrollExtent;
    final before = position.pixels;
    final direction = round.isEven ? 1.0 : -1.0;
    final firstTiming = recorder.count;
    final startUs =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final dragWatch = Stopwatch()..start();
    await realClockDrag(
      tester,
      find.byType(TerminalView),
      Offset(0, 300 * direction),
      steps: _dragSteps,
    );
    dragWatch.stop();
    await tester.pump(const Duration(milliseconds: 32));
    final endUs =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    await tester.pump(_postDrag);
    await tester.pump(const Duration(seconds: 2));
    final captured = framesInWindow(recorder, firstTiming, startUs, endUs);
    final after = _terminalPosition(tester).pixels;
    final moved = (after - before).abs() > 1;
    eachRoundMoved &= moved;
    final tagged = <Map<String, Object?>>[
      for (final frame in captured) <String, Object?>{...frame, 'round': round},
    ];
    frames.addAll(tagged);
    rounds.add(<String, Object?>{
      'round': round,
      'frames': tagged.length,
      'dragMs': dragWatch.elapsedMilliseconds,
      'beforePixels': before,
      'afterPixels': after,
      'deltaPixels': after - before,
      'maxScrollExtent': maxScrollExtent,
      'moved': moved,
    });
  }

  final summary = summarizeFrames(frames);
  return <String, Object?>{
    'scenario': 'terminal_touch_scroll',
    'label': label,
    'profileMode': kProfileMode,
    'physicalSize': <String, Object?>{
      'width': tester.view.physicalSize.width,
      'height': tester.view.physicalSize.height,
    },
    'devicePixelRatio': tester.view.devicePixelRatio,
    'scroll': <String, Object?>{
      'scrollbackLines': lines,
      'maxScrollExtent': maxScrollExtent,
      'eachRoundMoved': eachRoundMoved,
      'rounds': rounds,
    },
    'frames': frames,
    'summary': summary,
  };
}

ScrollPosition? _tryTerminalPosition(WidgetTester tester) {
  final elements = find
      .descendant(
        of: find.byType(TerminalView),
        matching: find.byType(Scrollable),
      )
      .evaluate();
  for (final element in elements) {
    if (element is StatefulElement) {
      final state = element.state;
      if (state is ScrollableState &&
          state.position.hasContentDimensions &&
          state.position.maxScrollExtent > 0) {
        return state.position;
      }
    }
  }
  return null;
}

ScrollPosition _terminalPosition(WidgetTester tester) =>
    _tryTerminalPosition(tester) ??
    (throw TestFailure('terminal Scrollable with scrollback not found'));

Future<int> _buildVault(Repository repository) async {
  for (var i = 0; i < 800; i++) {
    repository.hosts.add(
      Host(
        id: 'host-$i',
        name: 'Workstation $i',
        address: '192.0.2.${i % 254}',
        username: 'operator-$i',
        group: 'group-${i % 12}',
      ),
    );
  }
  for (var i = 0; i < 200; i++) {
    repository.credentials['host-$i'] = Credential(
      password: 'password-$i-${'p' * 48}',
      privateKey:
          '-----BEGIN PRIVATE KEY-----\n${'k' * 1800}\n-----END PRIVATE KEY-----',
      passphrase: 'passphrase-$i',
    );
  }
  for (var i = 0; i < 100; i++) {
    repository.snippets['snippet-$i'] = 'command-$i ' * 40;
  }
  repository.appearance.value = repository.appearance.value.copyWith(
    background: const BackgroundSettings(
      file: 'bench.image',
      opacity: .35,
      blur: 8,
      scope: BackgroundScope.both,
      fit: BackgroundFit.cover,
    ),
  );
  final backgrounds = Directory('${repository.directory.path}/backgrounds')
    ..createSync(recursive: true);
  File('${backgrounds.path}/bench.image')
      .writeAsBytesSync(base64Decode(benchmarkBackgroundPngBase64));
  await repository.save();
  return File('${repository.directory.path}/vault.salp').lengthSync();
}

Map<String, Object?> _backgroundJson(BackgroundSettings settings) =>
    <String, Object?>{
      'file': settings.file,
      'opacity': settings.opacity,
      'blur': settings.blur,
      'scope': settings.scope.name,
      'fit': settings.fit.name,
    };
