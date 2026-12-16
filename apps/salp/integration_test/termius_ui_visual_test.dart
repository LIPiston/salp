import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/dialogs.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'Termius workspace keeps selection and draft across window sizes',
    (tester) async {
      final directory = await Directory.systemTemp.createTemp(
        'salp-termius-ui-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repository = Repository(directory, Uint8List(32));
      repository.appearance.value = const AppearanceSettings(
        preset: AppearancePreset.termiusBlueGray,
        language: 'zh',
      );
      repository.hosts.add(
        Host(
          id: 'loopback',
          name: '开发主机',
          address: '127.0.0.1',
          port: 39583,
          username: 'dev',
          group: '本机测试',
        ),
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repository),
        ),
      );
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      await tester.tap(find.byKey(const Key('host-card-loopback')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-detail')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(workbench.tabs, isEmpty);
      for (final language in ['zh', 'en']) {
        await repository.update((draft) {
          draft.appearance.value = draft.appearance.value.copyWith(
            language: language,
          );
        });
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(Workbench)), same(workbench));
        for (final width in [1280.0, 960.0, 640.0, 384.0]) {
          tester.view.physicalSize = Size(width, 800);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(workbench.tabs, isEmpty);
          await shot(tester, root, 'termius-hosts-$language-${width.toInt()}');
        }
      }
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-edit')));
      await tester.pumpAndSettle();
      final name = find.byKey(const Key('host-editor-name'));
      await tester.enterText(name, '未保存的开发主机');
      await tester.pumpAndSettle();
      final editorState = tester.state(find.byType(HostEditor));
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-tab')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'termius-editor-preserved');
      expect(tester.state(find.byType(HostEditor)), same(editorState));
      expect(tester.widget<TextField>(name).controller!.text, '未保存的开发主机');
      tester.view.physicalSize = const Size(640, 800);
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(HostEditor)), same(editorState));
      await shot(tester, root, 'termius-editor-640');
      await repository.update((draft) {
        draft.appearance.value = draft.appearance.value.copyWith(
          language: 'zh',
        );
      });
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(HostEditor)), same(editorState));
      expect(tester.widget<TextField>(name).controller!.text, '未保存的开发主机');
      await shot(tester, root, 'termius-editor-zh-640');
      expect(repository.hosts.single.name, '开发主机');
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-editor-save')));
      await until(tester, () => repository.hosts.single.name == '未保存的开发主机');
      await tester.pumpAndSettle();
      expect(workbench.tabs, isEmpty);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'termius-settings');
      expect(find.byKey(const Key('library-nav')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      debugPrint(
        'TERMIUS_UI_OK zh-en selection-no-connect draft-tab-resize-locale save settings',
      );
    },
  );
}
