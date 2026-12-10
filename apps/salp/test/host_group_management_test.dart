import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/workbench.dart';

import 'support/localized_app.dart';

void main() {
  testWidgets('an empty vault can create and browse its first empty group', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-empty-library-'),
    ))!;
    addTearDown(() => dir.delete(recursive: true));
    final repo = Repository(dir, Uint8List(32));
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-group-create')), findsOneWidget);
    expect(find.text('此保险库还没有已保存主机。'), findsOneWidget);
    await tester.tap(find.byKey(const Key('host-group-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('host-group-name')), '待整理');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('host-group-save')));
      for (
        var i = 0;
        i < 200 &&
            find.byKey(const Key('host-group-save')).evaluate().isNotEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(repo.hostGroups, contains('待整理'));
    expect(find.text('此分组还没有主机'), findsOneWidget);
    expect(find.byKey(const Key('host-card-api')), findsNothing);
    final dynamic workbench = tester.state(find.byType(Workbench));
    expect(workbench.tabs, isEmpty);
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets('create empty group and relocate filtered subtree at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-group-ui-'),
      ))!;
      addTearDown(() => dir.delete(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      repo.hosts.addAll([
        Host(
          id: 'api',
          name: 'API',
          address: 'api.test',
          group: '生产/Web/API',
          tags: ['web'],
        ),
        Host(
          id: 'db',
          name: 'DB',
          address: 'db.test',
          group: '生产/数据库',
          tags: ['database'],
        ),
      ]);
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      Future<void> tap(String key) async {
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> save() async {
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('host-group-save')));
          for (
            var i = 0;
            i < 200 &&
                find.byKey(const Key('host-group-save')).evaluate().isNotEmpty;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('host-group-save')), findsNothing);
      }

      await tap('host-group-create');
      await tester.enterText(find.byKey(const Key('host-group-name')), '待上线');
      await save();
      expect(repo.hostGroups, contains('待上线'));
      expect(find.text('此分组还没有主机'), findsOneWidget);
      await tap('host-group-all');
      await tap('host-group-生产');
      await tap('host-tag-web');
      await tester.enterText(
        find.byKey(const Key('host-overview-search')),
        'API',
      );
      await tester.pumpAndSettle();
      await tap('host-group-edit');
      await tester.enterText(find.byKey(const Key('host-group-name')), '正式');
      await save();
      expect(repo.host('api').group, '正式/Web/API');
      expect(find.byKey(const Key('host-breadcrumb-正式')), findsOneWidget);
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-db')), findsNothing);
      await tap('host-group-edit');
      await tap('host-group-parent');
      await tester.tap(find.text('待上线').last);
      await tester.pumpAndSettle();
      await save();
      expect(repo.host('api').group, '待上线/正式/Web/API');
      expect(repo.host('db').group, '待上线/正式/数据库');
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-db')), findsNothing);
      expect(workbench.tabs, isEmpty);
      await tap('host-clear-filters');
      expect(find.byKey(const Key('host-card-db')), findsOneWidget);
      var expectedApiGroup = '待上线/正式/Web/API';
      if (width == 390) {
        await tap('host-group-待上线/正式/Web');
        await tap('host-group-edit');
        await tester.enterText(
          find.byKey(const Key('host-group-name')),
          'Web Services Production Cluster',
        );
        await save();
        expectedApiGroup = '待上线/正式/Web Services Production Cluster/API';
        final currentBreadcrumb = tester.getRect(
          find.byKey(
            const Key('host-breadcrumb-待上线/正式/Web Services Production Cluster'),
          ),
        );
        expect(
          currentBreadcrumb.right,
          lessThanOrEqualTo(tester.view.physicalSize.width),
        );
      }
      await tester.pumpWidget(const SizedBox());
      final reload = Repository(dir, repo.key);
      await tester.runAsync(reload.load);
      expect(reload.host('api').group, expectedApiGroup);
      expect(reload.hostGroups, contains('待上线'));
    });
  }
}
