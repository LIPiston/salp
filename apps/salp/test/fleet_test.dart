import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/fleet.dart';
import 'package:salp/ui/workbench.dart';

void main() {
  for (final narrow in [false, true]) {
    testWidgets(
      'fleet navigation, wall mode and selection remain local (narrow=$narrow)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = narrow
            ? const Size(390, 844)
            : const Size(1380, 820);
        addTearDown(tester.view.reset);
        final dir = Directory.systemTemp.createTempSync('salp-fleet');
        addTearDown(() => dir.deleteSync(recursive: true));
        final repo = Repository(dir, Uint8List(32));
        repo.appearance.value = AppearanceSettings(
          language: narrow ? 'zh' : 'en',
          themeMode: narrow
              ? AppearanceThemeMode.light
              : AppearanceThemeMode.dark,
        );
        repo.hosts.add(
          Host(
            id: 'demo',
            address: 'demo.invalid',
            group: 'Cloud/Shared',
            name: 'Example',
          ),
        );
        await tester.pumpWidget(SalpRepositoryApp(repository: repo));
        await tester.pumpAndSettle();
        Future<void> tap(String key) async {
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
        }

        await tap('fleet-open');
        final dynamic state = tester.state(find.byType(Workbench));
        expect(find.byType(FleetDashboard), findsOneWidget);
        await tap('fleet-filter-online');
        expect(find.byKey(const Key('fleet-row-demo')), findsNothing);
        await tap('fleet-filter-unknown');
        expect(find.byKey(const Key('fleet-row-demo')), findsOneWidget);
        await tap('fleet-wall');
        expect(find.byKey(const Key('session-tab-strip')), findsNothing);
        await tap('fleet-wall');
        if (narrow) await tap('fleet-open-tree');
        await tap('fleet-group-Cloud');
        expect(find.byKey(const Key('fleet-tree-demo')), findsNothing);
        await tap('fleet-group-Cloud');
        await tap('fleet-tree-demo');
        expect(find.byKey(const Key('fleet-connect')), findsOneWidget);
        expect(state.tabs, isEmpty);
        expect(tester.takeException(), isNull);
        await tap('library-tab');
        expect(find.byKey(const Key('host-overview')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
