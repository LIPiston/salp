// Real Linux workbench coverage for hierarchical host-group navigation.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets(
    'manage empty groups and browse nested hosts without connecting',
    (tester) async {
      final directory = await Directory.systemTemp.createTemp(
        'salp-groups-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        language: 'zh',
        preset: AppearancePreset.termiusBlueGray,
      );
      repo.hosts.addAll([
        Host(
          id: 'api',
          name: 'API 服务',
          address: 'api.example.test',
          group: '生产/Web/API',
          tags: ['web', 'Production'],
        ),
        Host(
          id: 'database',
          name: '数据库',
          address: 'db.example.test',
          group: '生产/数据库',
          tags: ['database'],
        ),
        Host(
          id: 'direct',
          name: '生产入口',
          address: 'prod.example.test',
          group: '生产',
          tags: ['Production'],
        ),
        Host(
          id: 'backup',
          name: '备份环境',
          address: 'backup.example.test',
          group: '生产备份/Web',
          tags: ['web'],
        ),
        Host(id: 'legacy', name: '未分组旧主机', address: 'legacy.example.test'),
      ]);
      await repo.save();

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      Future<void> tap(Key key) async {
        final target = find.byKey(key);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await shot(tester, root, 'host-groups-zh-1280-root');
      UiRecording? recording;
      final evidencePath = Platform.environment['SALP_UI_EVIDENCE'];
      if (evidencePath != null) {
        await tester.runAsync(() async {
          recording = await UiRecording.start(
            root,
            '$evidencePath/host-groups-managed-workflow.mp4',
          );
        });
      }

      Future<void> saveGroup() async {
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
        expect(tester.takeException(), isNull);
      }

      await tap(const Key('host-group-create'));
      await tester.enterText(find.byKey(const Key('host-group-name')), '待上线');
      await saveGroup();
      expect(repo.hostGroups, contains('待上线'));
      expect(find.text('此分组还没有主机'), findsOneWidget);
      await shot(tester, root, 'host-groups-managed-zh-1280-empty');
      await tap(const Key('host-group-all'));
      await tap(const Key('host-group-生产'));
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-database')), findsOneWidget);
      expect(find.byKey(const Key('host-card-direct')), findsOneWidget);
      expect(find.byKey(const Key('host-card-backup')), findsNothing);
      expect(find.byKey(const Key('host-card-legacy')), findsNothing);
      await tap(const Key('host-group-生产/Web'));
      expect(find.byKey(const Key('host-group-生产/Web/API')), findsOneWidget);
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-database')), findsNothing);
      await tap(const Key('host-group-生产/Web/API'));
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-breadcrumb-生产')), findsOneWidget);
      expect(find.byKey(const Key('host-breadcrumb-生产/Web')), findsOneWidget);
      await tap(const Key('host-breadcrumb-生产'));
      await tap(const Key('host-tag-web'));
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-database')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('host-overview-search')),
        'API 服务',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      await tap(const Key('host-group-edit'));
      await tester.enterText(find.byKey(const Key('host-group-name')), '正式');
      await shot(tester, root, 'host-groups-managed-zh-1280-edit');
      await saveGroup();
      expect(repo.host('api').group, '正式/Web/API');
      expect(repo.host('database').group, '正式/数据库');
      expect(find.byKey(const Key('host-breadcrumb-正式')), findsOneWidget);
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-database')), findsNothing);

      await tap(const Key('host-group-edit'));
      await tap(const Key('host-group-parent'));
      await tester.tap(find.text('待上线').last);
      await tester.pumpAndSettle();
      await saveGroup();
      expect(repo.host('api').group, '待上线/正式/Web/API');
      expect(repo.host('database').group, '待上线/正式/数据库');
      expect(repo.host('direct').group, '待上线/正式');
      expect(repo.host('backup').group, '生产备份/Web');
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-database')), findsNothing);
      await tap(const Key('host-clear-filters'));
      expect(find.byKey(const Key('host-card-api')), findsOneWidget);
      expect(find.byKey(const Key('host-card-database')), findsOneWidget);
      expect(find.byKey(const Key('host-card-direct')), findsOneWidget);
      await shot(tester, root, 'host-groups-managed-zh-1280-moved');
      await tester.runAsync(() async => recording?.stop());

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tap(const Key('host-group-待上线/正式/Web'));
      await tap(const Key('host-group-edit'));
      await tester.enterText(
        find.byKey(const Key('host-group-name')),
        'Services',
      );
      await shot(tester, root, 'host-groups-managed-zh-390-edit');
      await saveGroup();
      expect(repo.host('api').group, '待上线/正式/Services/API');
      final currentBreadcrumb = tester.getRect(
        find.byKey(const Key('host-breadcrumb-待上线/正式/Services')),
      );
      expect(currentBreadcrumb.right, lessThanOrEqualTo(390));
      await shot(tester, root, 'host-groups-managed-zh-390-services');
      expect(
        find.byKey(const Key('host-group-待上线/正式/Services/API')),
        findsOneWidget,
      );
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'en',
        ),
      );
      await tester.pumpAndSettle();
      await shot(tester, root, 'host-groups-managed-en-390-services');
      expect(
        workbench.tabs,
        isEmpty,
        reason: 'Browsing groups must not connect hosts.',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      final reopened = Repository(directory, Uint8List(32));
      await reopened.load();
      expect(reopened.host('api').group, '待上线/正式/Services/API');
      expect(reopened.host('database').group, '待上线/正式/数据库');
      expect(reopened.host('direct').group, '待上线/正式');
      expect(reopened.host('backup').group, '生产备份/Web');
      expect(reopened.host('legacy').group, '');
      expect(reopened.hostGroups, contains('待上线/正式/Services'));
      debugPrint(
        'HOST_GROUP_MANAGEMENT_OK empty-create subtree-rename-move descendants '
        'tag-search-retained narrow-rename no-connection encrypted-reload '
        'zh-1280-390 en-390',
      );
    },
  );
}
