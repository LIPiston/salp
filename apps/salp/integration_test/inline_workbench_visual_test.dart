import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';

import 'daily_ssh_visual_test.dart' show shot;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('inline details and code editor at desktop and phone widths', (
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
          group: '生产环境',
          username: 'deploy',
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
    Future<void> tap(String id) async {
      final f = find.byKey(Key(id));
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    Future<void> capture(String id) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await shot(tester, root, id);
    }

    await tap('host-view-grid');
    await tap('host-card-build');
    expect(find.byKey(const Key('host-detail')), findsOneWidget);
    await capture('grid');
    await tap('host-view-list');
    await capture('list');
    await tap('host-view-grid');
    tester.view.physicalSize = const Size(720, 840);
    await capture('rail');
    repo.appearance.value = repo.appearance.value.copyWith(
      themeMode: AppearanceThemeMode.light,
    );
    tester.view.physicalSize = const Size(390, 844);
    await capture('phone');
    await tap('library-nav-button');
    await capture('drawer');
    await tap('library-nav-scripts');
    await capture('empty');
    await tap('script-new');
    await tester.enterText(find.byKey(const Key('script-name')), 'report.sh');
    await tap('script-expand');
    const source =
        '#!/bin/sh\n# Daily report\nfor day in Mon Tue Wed; do\n  echo "Report: \$day"\ndone';
    await tester.enterText(find.byKey(const Key('code-body')), source);
    await capture('editor-light');
    repo.appearance.value = repo.appearance.value.copyWith(
      themeMode: AppearanceThemeMode.dark,
    );
    tester.view.physicalSize = const Size(1180, 740);
    await capture('editor');
    await tester.tap(find.byTooltip('查找'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'Report');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(2), 'Summary');
    await tester.pumpAndSettle();
    await capture('find');
    await tester.tap(find.byTooltip('全部替换'));
    await tester.pumpAndSettle();
    await tap('code-save');
    await tester.pump(const Duration(seconds: 1));
    expect(repo.snippets['report.sh'], source.replaceAll('Report', 'Summary'));
    await tester.pumpWidget(const SizedBox());
  });
}
