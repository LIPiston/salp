import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/session_containers.dart';
import 'package:salp/ui/session_containers_panel.dart';

import 'session_containers_test.dart' show ownedList, ok;
import 'support/localized_app.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [280.0, 900.0]) {
      testWidgets(
        'confirmation, details, runtime switch at $width $brightness',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final commands = <String>[];
          final controller = SessionContainers(
            run: (command, authorize) async {
              authorize();
              commands.add(command);
              if (command.contains('ps -a')) {
                return ok(
                  ownedList.replaceAll(
                    'web',
                    'a very long container name with many words',
                  ),
                );
              }
              if (command.contains('logs')) return ok('fixture logs');
              if (command.contains('stats')) {
                return ok('{"CPUPerc":"42%","MemPerc":"5%"}');
              }
              return ok('');
            },
            authorize: () {},
            canRun: () => true,
          );
          addTearDown(controller.dispose);
          await tester.pumpWidget(
            localizedTestApp(
              locale: Locale(width == 280 ? 'zh' : 'en'),
              theme: ThemeData(brightness: brightness),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: SessionContainersPanel(
                    controller: controller,
                    enabled: true,
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byKey(const Key('session-panel-docker')));
          await tester.pumpAndSettle();
          final other = tester.widget<TextButton>(
            find.byKey(const Key('container-start-123456789abc')),
          );
          expect(other.onPressed, isNull);
          final stop = find.byKey(const Key('container-stop-abcdef012345'));
          await tester.ensureVisible(stop);
          await tester.tap(stop);
          await tester.pumpAndSettle();
          expect(commands.length, 1);
          await tester.tap(find.text(width == 280 ? '取消' : 'Cancel'));
          await tester.pumpAndSettle();
          expect(commands.length, 1);
          await tester.tap(stop);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('container-confirm')));
          await tester.pumpAndSettle();
          expect(commands.any((c) => c.contains('&& docker stop')), isTrue);
          final details = find.byKey(
            const Key('container-details-abcdef012345'),
          );
          await tester.ensureVisible(details);
          await tester.tap(details);
          await tester.pumpAndSettle();
          expect(find.text('fixture logs'), findsOneWidget);
          expect(find.text('CPU · 42.0%'), findsOneWidget);
          await tester.ensureVisible(find.text('Podman'));
          await tester.tap(find.text('Podman'));
          await tester.pumpAndSettle();
          expect(commands.last, contains('podman ps -a'));
          expect(find.text('fixture logs'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
