// Real Linux workbench, encrypted repositories and the normal host editor.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('host tags edit, filter, encrypted reload and sync apply', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-tags-native-',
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
        username: 'deploy',
        group: '华东',
        tags: ['Production', 'web', '客户甲'],
      ),
      Host(
        id: 'database',
        name: '数据库',
        address: 'db.example.test',
        username: 'operator',
        group: '华西',
        tags: ['production', 'database'],
      ),
      Host(
        id: 'development',
        name: '开发环境',
        address: 'dev.example.test',
        group: '华东',
        tags: ['web'],
      ),
      Host(id: 'legacy', name: '无标签旧主机', address: 'legacy.example.test'),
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
    await shot(tester, root, 'host-tags-zh-1280');
    final dynamic workbench = tester.state(find.byType(Workbench));
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    if (evidence != null) await Directory(evidence).create(recursive: true);
    UiRecording? recording = evidence == null
        ? null
        : await UiRecording.start(root, '$evidence/host-tags-workflow.mp4');
    addTearDown(() async => recording?.stop());
    Future<void> tap(Key key) async {
      final target = find.byKey(key);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await tap(const Key('host-tag-production'));
    expect(find.byKey(const Key('host-card-api')), findsOneWidget);
    expect(find.byKey(const Key('host-card-database')), findsOneWidget);
    expect(find.byKey(const Key('host-card-development')), findsNothing);
    await tap(const Key('host-tag-web'));
    expect(find.byKey(const Key('host-card-api')), findsOneWidget);
    expect(find.byKey(const Key('host-card-database')), findsNothing);
    await tap(const ValueKey('host-group-华西'));
    expect(find.byKey(const Key('host-card-api')), findsNothing);
    await tap(const Key('host-clear-filters'));
    expect(find.byKey(const Key('host-card-database')), findsOneWidget);
    expect(find.byKey(const Key('host-card-api')), findsNothing);
    await tap(const Key('host-group-all'));
    await tester.enterText(
      find.byKey(const Key('host-overview-search')),
      '客户甲',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-card-api')), findsOneWidget);
    expect(find.byKey(const Key('host-card-database')), findsNothing);
    await tap(const Key('host-clear-filters'));
    await tap(const Key('host-inspect-api'));
    await tap(const Key('host-detail-edit'));
    final tags = find.byKey(const Key('host-editor-tags'));
    await tester.ensureVisible(tags);
    await tester.enterText(tags, 'x' * 41);
    await tap(const Key('host-editor-save'));
    expect(tester.widget<TextField>(tags).decoration!.errorText, isNotNull);
    expect(repo.host('api').tags, ['Production', 'web', '客户甲']);
    // Re-focus the actual field after Save moved focus away. On a live Linux
    // binding, enterText alone can retain the previous EditableText connection.
    await tester.tap(tags);
    await tester.pumpAndSettle();
    await tester.enterText(tags, ' Production, web，客户甲, production ');
    expect(
      tester.widget<TextField>(tags).controller!.text,
      ' Production, web，客户甲, production ',
    );
    await tester.ensureVisible(find.byTooltip('选择已有标签'));
    await tester.tap(find.byTooltip('选择已有标签'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'database'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(tags).controller!.text,
      'Production, web, 客户甲, database',
    );
    await recording?.stop();
    recording = null;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.ensureVisible(tags);
    await tester.pumpAndSettle();
    await shot(tester, root, 'host-tags-editor-zh-390');
    await tap(const Key('host-editor-save'));
    await until(tester, () => repo.host('api').tags.length == 4);
    await tester.pumpAndSettle();
    await tap(const Key('host-detail-back'));
    await repo.update(
      (draft) => draft.appearance.value = draft.appearance.value.copyWith(
        language: 'en',
      ),
    );
    await tester.pumpAndSettle();
    await tap(const Key('host-tag-production'));
    await tap(const Key('host-tag-web'));
    expect(find.byKey(const Key('host-card-api')), findsOneWidget);
    expect(find.byKey(const Key('host-card-database')), findsNothing);
    expect(find.byKey(const Key('host-card-development')), findsNothing);
    await shot(tester, root, 'host-tags-en-390');
    expect(
      workbench.tabs,
      isEmpty,
      reason: 'Organizing must not connect hosts.',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());

    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.host('api').tags, ['Production', 'web', '客户甲', 'database']);
    expect(reopened.host('legacy').tags, isEmpty);
    final bytes = await File('${directory.path}/vault.salp').readAsBytes();
    expect(latin1.decode(bytes), isNot(contains('Production')));
    final entries =
        jsonDecode(jsonEncode(reopened.syncEntries())) as Map<String, dynamic>;
    final syncedDirectory = await Directory('${directory.path}/sync').create();
    final synced = Repository(
      syncedDirectory,
      Uint8List(32)..fillRange(0, 32, 1),
    );
    await synced.applySync(
      entries,
      base: entries,
      endpoint: '',
      keyPin: '',
      backup: {},
      authority: synced.epoch,
    );
    final syncReload = Repository(syncedDirectory, synced.key);
    await syncReload.load();
    expect(syncReload.host('api').tags, [
      'Production',
      'web',
      '客户甲',
      'database',
    ]);
    expect(syncReload.hosts, hasLength(4));
    debugPrint(
      'HOST_TAGS_OK native-editor existing-tag invalid-bound '
      'cross-group-AND group-search-clear no-connection '
      'encrypted-reload sync-apply-reload zh-1280-en-390',
    );
  });
}
