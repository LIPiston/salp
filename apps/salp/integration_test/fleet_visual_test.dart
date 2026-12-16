import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/fleet.dart';

import 'daily_ssh_visual_test.dart' show shot;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('fleet and workspace menu at desktop and phone widths', (
    tester,
  ) async {
    final dir = await Directory.systemTemp.createTemp('salp-fleet-ui-');
    addTearDown(() => dir.delete(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    repo.appearance.value = const AppearanceSettings(
      language: 'zh',
      themeMode: AppearanceThemeMode.dark,
    );
    for (final name in [
      'web-01',
      'web-02',
      'postgres',
      'redis',
      'build',
      'monitor',
    ]) {
      repo.hosts.add(
        Host(
          id: name,
          name: name,
          address: '$name.example.invalid',
          group: name == 'build'
              ? '开发环境'
              : '生产环境/${name.startsWith('web') ? 'Web' : '服务'}',
        ),
      );
    }
    final root = GlobalKey();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fleet-open')));
    await tester.pumpAndSettle();
    for (final width in [1280.0, 390.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      expect(find.byType(FleetDashboard), findsOneWidget);
      await shot(tester, root, 'fleet-${width.toInt()}');
      final menu = find.byKey(const Key('workspace-layout-menu'));
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('任务中心'), findsOneWidget);
      await tester.tap(find.text('任务中心'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('task-center-scroll')), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const Key('task-center-scroll'))))
          .pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
