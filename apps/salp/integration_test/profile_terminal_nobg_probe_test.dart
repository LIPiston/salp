import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'profile_frame_support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('terminal scroll without a background image', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final recorder = ProfileFrameRecorder();
    addTearDown(recorder.dispose);
    final directory = Directory(
      '${benchmarkDataRoot().path}/terminal-nobg-'
      '${DateTime.now().microsecondsSinceEpoch}',
    )..createSync(recursive: true);
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final repo = Repository(directory, Uint8List(32));
    await tester.pumpWidget(SalpRepositoryApp(repository: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('本地终端'));
    await tester.pumpAndSettle();
    final dynamic workbench = tester.state(find.byType(Workbench));
    final dynamic session = workbench.tabs.first.terminal;
    await waitUntil(
      tester,
      () => session.connected as bool,
      reason: 'local PTY connected',
    );
    final terminal = tester.widget<TerminalView>(find.byType(TerminalView));
    await session.send(
      "seq -f 'scrollback line %04g 0123456789abcdef' 1 420; "
      "printf 'SCROLL_READY\\n'\n",
    );
    await waitUntil(
      tester,
      () => terminal.terminal.buffer.getText().contains('SCROLL_READY'),
      reason: 'output',
    );
    await waitUntil(
      tester,
      () =>
          _position(tester)?.maxScrollExtent != null &&
          _position(tester)!.maxScrollExtent > 0,
      reason: 'scroll extent',
    );
    _position(tester)!.jumpTo(_position(tester)!.maxScrollExtent);
    await tester.pump();
    final frames = <Map<String, Object?>>[];
    for (var round = 0; round < 3; round++) {
      final first = recorder.count;
      final startUs =
          SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
      await realClockDrag(
        tester,
        find.byType(TerminalView),
        Offset(0, round.isEven ? 300 : -300),
        steps: 66,
      );
      await tester.pump(const Duration(milliseconds: 32));
      final endUs =
          SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
      await tester.pump(const Duration(seconds: 2));
      frames.addAll(framesInWindow(recorder, first, startUs, endUs));
    }
    final summary = summarizeFrames(frames);
    final label = benchmarkLabel();
    await writeBenchmarkEvidence('frame_nobg_$label.json', <String, Object?>{
      'scenario': 'terminal_touch_scroll_without_background',
      'frames': frames,
      'summary': summary,
    });
    printFrameSummary('${label}_terminal_nobg', summary);
  });
}

ScrollPosition? _position(WidgetTester tester) {
  for (final element
      in find
          .descendant(
            of: find.byType(TerminalView),
            matching: find.byType(Scrollable),
          )
          .evaluate()) {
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
