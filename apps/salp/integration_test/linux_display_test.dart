// Native compositor-driven probe. The Python driver supplies real Wayland
// pointer/keyboard events and checks compositor screenshots; no view-size or
// devicePixelRatio overrides are used here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized()
          .shouldPropagateDevicePointerEvents =
      true;

  testWidgets('native Wayland display keeps pixels, input and state aligned', (
    tester,
  ) async {
    final path = Platform.environment['SALP_DISPLAY_TEST'];
    expect(path, isNotNull, reason: 'Run through tool/verify_wayland.py');
    final status = File('$path/status.json');
    final control = File('$path/finish');
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var taps = 0;
    var keys = 0;
    var target = '';
    Offset position = Offset.zero;
    var frames = 0;
    Widget quadrant(String name, Color color) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          taps++;
          target = name;
        },
        child: ColoredBox(color: color),
      ),
    );

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Focus(
          focusNode: focus,
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.keyA) {
              keys++;
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Listener(
            onPointerDown: (event) => position = event.position,
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      quadrant('nw', const Color(0xffcc2222)),
                      quadrant('ne', const Color(0xff22cc22)),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      quadrant('sw', const Color(0xff2222cc)),
                      quadrant('se', const Color(0xffcccc22)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final deadline = DateTime.now().add(const Duration(minutes: 2));
    while (!control.existsSync() && DateTime.now().isBefore(deadline)) {
      await tester.pump();
      final view = tester.view;
      final snapshot = {
        'pid': pid,
        'frames': ++frames,
        'dpr': view.devicePixelRatio,
        'physical': [view.physicalSize.width, view.physicalSize.height],
        'logical': [
          view.physicalSize.width / view.devicePixelRatio,
          view.physicalSize.height / view.devicePixelRatio,
        ],
        'taps': taps,
        'keys': keys,
        'target': target,
        'pointer': [position.dx, position.dy],
      };
      // Atomic publication prevents the driver from reading a partial JSON.
      final pending = File('$path/status.tmp');
      pending.writeAsStringSync(jsonEncode(snapshot));
      pending.renameSync(status.path);
      expect(tester.takeException(), isNull);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    expect(control.existsSync(), isTrue, reason: 'Native driver timed out');
    expect(taps, greaterThanOrEqualTo(16));
    expect(keys, greaterThanOrEqualTo(4));
  });
}
