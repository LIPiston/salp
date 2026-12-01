import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'profile_frame_support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('profile frame timing probe', (tester) async {
    expect(
      kProfileMode,
      isTrue,
      reason: 'run with flutter drive --profile so FrameTiming is meaningful',
    );
    final recorder = ProfileFrameRecorder();
    addTearDown(recorder.dispose);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('profile frame timing probe'))),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final firstTiming = recorder.count;
    final startUs =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 32));
    final endUs =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    await tester.pump(const Duration(seconds: 2));
    final frames = framesInWindow(recorder, firstTiming, startUs, endUs);
    final summary = summarizeFrames(frames);
    final label = benchmarkLabel();
    await writeBenchmarkEvidence('frame_probe_$label.json', <String, Object?>{
      'scenario': 'profile_frame_probe',
      'label': label,
      'profileMode': kProfileMode,
      'physicalSize': <String, Object?>{
        'width': tester.view.physicalSize.width,
        'height': tester.view.physicalSize.height,
      },
      'devicePixelRatio': tester.view.devicePixelRatio,
      'frames': frames,
      'summary': summary,
    });
    printFrameSummary('${label}_probe', summary);
    expect(
      summary['frames'] as int,
      greaterThan(0),
      reason: 'FrameTiming must be reported in profile mode',
    );
    // ignore: avoid_print
    print(
      'FRAME_PROBE_OK profile=$kProfileMode '
      'frames=${summary['frames']}',
    );
  });
}
