import 'dart:io';

import 'package:flutter/foundation.dart';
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

  testWidgets('terminal scroll diagnostic', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final directory = Directory(
      '${benchmarkDataRoot().path}/terminal-probe-'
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
    for (var i = 0; i < 20; i++) {
      final found = <String>[];
      for (final element in find.byType(Scrollable).evaluate()) {
        if (element is StatefulElement) {
          final state = element.state;
          if (state is ScrollableState) {
            found.add(
              '${state.widget.runtimeType} '
              'hasDims=${state.position.hasContentDimensions} '
              'pixels=${state.position.pixels} '
              'max=${state.position.maxScrollExtent} '
              'viewport=${state.position.viewportDimension}',
            );
          }
        }
      }
      // ignore: avoid_print
      final text = terminal.terminal.buffer.getText();
      final textLines = text.split('\n');
      // ignore: avoid_print
      print(
        'TERMINAL_PROBE i=$i lines=${terminal.terminal.buffer.lines.length} '
        'height=${terminal.terminal.buffer.height} '
        'scrollBack=${terminal.terminal.buffer.scrollBack} '
        'alt=${terminal.terminal.isUsingAltBuffer} '
        'textLines=${textLines.length} '
        'first=${textLines.first.substring(0, textLines.first.length.clamp(0, 60))} '
        'last=${textLines.last} '
        'viewHeight=${terminal.terminal.viewHeight} '
        'scrollables=${found.length} $found',
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
