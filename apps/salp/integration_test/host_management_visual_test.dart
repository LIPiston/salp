import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/dialogs.dart';

import '../test/host_editor_test.dart' show input, chooseProtocol;
import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

Future<void> fillEditor(WidgetTester tester, String label, String value) async {
  final field = input(label);
  await tester.ensureVisible(field);
  // Native desktop buttons take keyboard focus. showKeyboard caches the last
  // EditableText, so re-enter the field as a user does before replacing text.
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
  expect(tester.widget<TextField>(field).controller!.text, value);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('host editing in the native workbench', (tester) async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-host-visual-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    await repo.upsert(
      Host(
        id: 'api',
        name: '应用服务器',
        address: 'api.example.test',
        username: 'deploy',
        group: '生产环境',
      ),
      const Credential(password: 'fixture-only-password'),
    );
    await repo.upsert(
      Host(
        id: 'stage',
        name: '测试入口',
        address: 'staging.example.test',
        group: '测试环境',
      ),
      const Credential(),
    );
    tester.view.physicalSize = const Size(1280, 900);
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
    await tester.tap(find.byTooltip('主机操作').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await shot(tester, root, 'editor-desktop');
    tester.view.physicalSize = const Size(390, 600);
    await tester.pumpAndSettle();
    await shot(tester, root, 'editor-narrow');
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    await chooseProtocol(tester, 'RDP');
    await chooseProtocol(tester, 'SSH');
    await shot(tester, root, 'protocol-return');
    expect(tester.widget<TextField>(input('端口')).controller!.text, '22');
    await fillEditor(tester, '端口', '70000');
    await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
    await tester.pumpAndSettle();
    expect(find.text('端口须为 1–65535 的整数'), findsOneWidget);
    await shot(tester, root, 'field-error');
    await fillEditor(tester, '端口', '22');
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsNothing);
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    UiRecording? recording;
    if (evidence != null) {
      recording = await UiRecording.start(root, '$evidence/copy-workflow.mp4');
      addTearDown(() async {
        await recording?.stop();
        recording = null;
      });
      await recording?.capture();
    }
    await tester.tap(find.byTooltip('主机操作').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制配置'));
    await tester.pumpAndSettle();
    expect(find.text('复制主机'), findsOneWidget);
    await shot(tester, root, 'copy-draft');
    await tester.pump(const Duration(seconds: 1));
    await fillEditor(tester, '名称', '应用服务器 · 预发布');
    await fillEditor(tester, '地址', 'preview.example.test');
    await tester.ensureVisible(find.byTooltip('选择已有分组'));
    await tester.tap(find.byTooltip('选择已有分组'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '测试环境'));
    await tester.pumpAndSettle();
    await shot(tester, root, 'copy-edited');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
    await until(
      tester,
      () =>
          repo.hosts.length == 3 && find.byType(HostEditor).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'copy-saved');
    await tester.pump(const Duration(seconds: 1));
    await recording?.capture();
    await recording?.stop();
    recording = null;
    final copy = repo.hosts.singleWhere(
      (host) => host.address == 'preview.example.test',
    );
    expect(copy.group, '测试环境');
    expect(repo.credentials[copy.id]!.password, 'fixture-only-password');
    expect(repo.host('api').address, 'api.example.test');
    expect(repo.host('api').group, '生产环境');
    debugPrint(
      'HOST_MANAGEMENT_UI_OK protocol-defaults inline-errors copy-draft group-choice independent-host saved',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('stale jump reference remains editable', (tester) async {
    final directory = await Directory.systemTemp.createTemp(
      'salp-jump-visual-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    repo.hosts.addAll([
      Host(
        id: 'target',
        name: '待修正的连接',
        address: 'target.example.test',
        jumpIds: ['removed'],
      ),
      Host(id: 'gateway', name: '可用跳板', address: 'gateway.example.test'),
    ]);
    tester.view.physicalSize = const Size(1280, 900);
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
    await tester.tap(find.byTooltip('主机操作').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    if (find.byTooltip('移除跳板 1').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.byTooltip('移除跳板 1'));
      await tester.pumpAndSettle();
    }
    await shot(tester, root, 'missing-jump');
    expect(tester.takeException(), isNull);
    expect(find.text('跳板主机已不存在'), findsOneWidget);
    await tester.tap(find.byTooltip('移除跳板 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
    await until(tester, () => repo.host('target').jumpIds.isEmpty);
    expect(repo.host('target').jumpIds, isEmpty);
    debugPrint(
      'HOST_JUMP_REPAIR_UI_OK missing-reference rendered removable saved',
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'host editor retains its actions at large text and short heights',
    (tester) async {
      final directory = await Directory.systemTemp.createTemp(
        'salp-host-layout-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '新建主机'));
      await tester.pumpAndSettle();
      for (final preset in AppearancePreset.values) {
        repo.appearance.value = AppearanceSettings(
          preset: preset,
          uiFontSize: 18,
        );
        await tester.pumpAndSettle();
        await shot(tester, root, 'large-${preset.id}');
        expect(tester.takeException(), isNull);
      }
      tester.view.physicalSize = const Size(390, 300);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('host-editor-save')));
      await tester.tap(find.byKey(const Key('host-editor-save')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'editor-short-large');
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('host-editor-save')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text('请输入主机名或 IP 地址').hitTestable(), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(find.byType(HostEditor), findsNothing);
      debugPrint(
        'HOST_LAYOUT_UI_OK three-presets large-text short-height save-cancel visible-inline-error',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
