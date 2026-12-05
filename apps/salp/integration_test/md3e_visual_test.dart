// Native Linux/Xvfb visual harness for the Material 3 Expressive workbench.
//
// All data lives in a private system-temp directory created by this test. It
// never opens the real salp vault, never touches the user's desktop profile and
// never connects to an external host. The SFTP section is an explicitly
// labelled disconnected fixture built from in-memory SftpName records, not
// evidence of a real remote transfer.
//
// Screenshots are written only when SALP_UI_EVIDENCE is set. The render target
// is a RepaintBoundary around the real MaterialApp/Workbench, so the requested
// desktop/medium/compact sizes are captured offscreen instead of cropping the
// whole Xvfb screen.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import 'package:salp/core/host.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/sftp_view.dart';
import 'package:salp/ui/workbench.dart';
import 'package:salp/l10n/localization.dart';

const desktopSize = Size(1280, 844);
const mediumSize = Size(1024, 768);
const compactSize = Size(390, 844);

Future<void> _surface(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  await tester.pump();
}

Future<void> _settingsSection(WidgetTester tester, String section) async {
  final selector = find.byWidgetPredicate(
    (w) =>
        w is DropdownButtonFormField &&
        w.key.toString().contains('settings-category-'),
  );
  if (selector.evaluate().isEmpty) {
    final back = find.byTooltip('返回设置分类');
    if (back.evaluate().isNotEmpty) {
      await tester.tap(back);
      await tester.pumpAndSettle();
    }
  }
  if (selector.evaluate().isNotEmpty) {
    await tester.tap(selector);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(Key('settings-section-$section')).last);
  await tester.pumpAndSettle();
}

Future<void> _until(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(condition(), isTrue);
}

Future<Uint8List> _png(
  WidgetTester tester,
  GlobalKey key,
  Size expected,
) async {
  final object = key.currentContext?.findRenderObject();
  expect(object, isA<RenderRepaintBoundary>());
  final boundary = object! as RenderRepaintBoundary;
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      return await image.toByteData(format: ui.ImageByteFormat.png);
    } finally {
      image.dispose();
    }
  });
  expect(data, isNotNull);
  final png = data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  expect(png, isNotEmpty);
  final decoded = await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    final size = Size(
      frame.image.width.toDouble(),
      frame.image.height.toDouble(),
    );
    frame.image.dispose();
    codec.dispose();
    return size;
  });
  expect(decoded, expected);
  return png;
}

Future<void> _shot(
  WidgetTester tester,
  GlobalKey key,
  String name,
  Size expected,
) async {
  await tester.pump();
  final bytes = await _png(tester, key, expected);
  final root = Platform.environment['SALP_UI_EVIDENCE'];
  if (root == null || root.trim().isEmpty) return;
  final directory = Directory(root);
  await directory.create(recursive: true);
  final file = File('${directory.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  expect(await file.length(), bytes.length);
  debugPrint(
    'SALP_MD3E_VISUAL: $name '
    '${expected.width.toInt()}x${expected.height.toInt()}',
  );
}

Repository _fixtureRepository(Directory directory) {
  final repo = Repository(
    directory,
    Uint8List.fromList(List<int>.generate(32, (i) => i + 1)),
  );
  repo.hosts.addAll([
    Host(
      id: 'fixture-docs',
      name: '文档服务器',
      address: 'docs.example.test',
      username: 'operator',
      group: '文档',
    ),
    Host(
      id: 'fixture-build',
      name: '构建服务器',
      address: 'build.example.test',
      username: 'operator',
      group: '构建',
    ),
    Host(
      id: 'fixture-key',
      name: '密钥示例主机',
      address: 'key.example.test',
      username: 'operator',
      group: '文档',
    ),
  ]);
  repo.credentials['fixture-key'] = const Credential(
    privateKey: 'FIXTURE-PRIVATE-KEY-NOT-REAL',
    passphrase: 'FIXTURE-PASSPHRASE-NOT-REAL',
  );
  repo.snippets.addAll({
    '查看文档目录': 'ls -la /srv/docs',
    '检查服务状态': 'systemctl status docs.service',
    '读取发布说明': 'cat /srv/docs/README.md',
  });
  return repo;
}

class _SftpFixture extends StatelessWidget {
  const _SftpFixture({required this.session});

  final SftpSession session;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const Key('sftp-fixture-banner'),
              color: colors.errorContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 18,
                    color: colors.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'SFTP FIXTURE · 测试数据 · 未连接 · '
                      'UI TEST DATA ONLY · NO NETWORK · 非真实远端连接',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: SftpView(session: session)),
          ],
        ),
      ),
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'settings categories in real desktop at wide narrow and scaled text',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final temp = await Directory.systemTemp.createTemp(
        'salp-settings-visual-',
      );
      addTearDown(() => temp.delete(recursive: true));
      final repo = _fixtureRepository(temp);
      final root = GlobalKey();
      await _surface(tester, const Size(1440, 900));
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      for (final size in [
        const Size(1440, 900),
        const Size(800, 600),
        compactSize,
      ]) {
        await _surface(tester, size);
        for (final category in [
          'appearance',
          'terminal',
          'security',
          'sync',
          'general',
        ]) {
          await _settingsSection(tester, category);
          final compact = size.width < 760;
          expect(
            find
                .byKey(
                  compact
                      ? const Key('settings-close')
                      : const Key('settings-tab-close'),
                )
                .hitTestable(),
            findsOneWidget,
          );
          if (!compact) {
            expect(find.byKey(const Key('settings-close')), findsNothing);
          }
          expect(tester.takeException(), isNull);
          await _shot(
            tester,
            root,
            'new-settings-${size.width.toInt()}-$category.png',
            size,
          );
        }
      }
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      repo.appearance.value = const AppearanceSettings(uiFontSize: 18);
      for (final size in [
        const Size(1440, 900),
        const Size(800, 600),
        compactSize,
      ]) {
        await _surface(tester, size);
        await _settingsSection(tester, 'appearance');
        final compact = size.width < 760;
        expect(
          find
              .byKey(
                compact
                    ? const Key('settings-close')
                    : const Key('settings-tab-close'),
              )
              .hitTestable(),
          findsOneWidget,
        );
        if (!compact) {
          expect(find.byKey(const Key('settings-close')), findsNothing);
        }
        expect(tester.takeException(), isNull);
        await _shot(
          tester,
          root,
          'new-settings-${size.width.toInt()}-text130.png',
          size,
        );
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('empty desktop tree keeps actions in the rail and main content', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final temp = await Directory.systemTemp.createTemp('salp-empty-visual-');
    addTearDown(() => temp.delete(recursive: true));
    final root = GlobalKey();
    await _surface(tester, desktopSize);
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: Repository(temp, Uint8List(32))),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(tester, root, '14-empty-host-tree.png', desktopSize);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '新建主机'), findsOneWidget);
    expect(find.byKey(const Key('library-nav')), findsOneWidget);
    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-connection-local')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rail footer is aligned and disables no-password lock', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final temp = await Directory.systemTemp.createTemp('salp-focus-visual-');
    addTearDown(() => temp.delete(recursive: true));
    final root = GlobalKey();
    await _surface(tester, desktopSize);
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: _fixtureRepository(temp)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.shield_outlined), findsNothing);
    expect(find.byKey(const Key('library-nav')), findsOneWidget);
    expect(find.byTooltip('未设置主密码，无法锁定'), findsOneWidget);
    await _shot(tester, root, '12-library-nav.png', desktopSize);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed font save restores the displayed committed value', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final temp = await Directory.systemTemp.createTemp('salp-rollback-visual-');
    addTearDown(() => temp.delete(recursive: true));
    final repo = _fixtureRepository(temp);
    repo.appearance.value = const AppearanceSettings(
      uiFontFamily: 'Saved Sans',
    );
    await Directory('${temp.path}/vault.salp').create();
    final root = GlobalKey();
    await _surface(tester, desktopSize);
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await _settingsSection(tester, 'appearance');
    final field = find.byKey(const Key('ui-font-family'));
    await tester.enterText(field, 'Unsaved Font');
    await tester.tap(find.byKey(const Key('ui-font-family-apply')));
    await _until(
      tester,
      () => find.textContaining('未保存').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    await _shot(tester, root, '13-font-rollback.png', desktopSize);
    expect(tester.widget<TextField>(field).controller!.text, 'Saved Sans');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('MD3E workbench visual states stay isolated and coherent', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final temp = await Directory.systemTemp.createTemp('salp-md3e-visual-');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final repo = _fixtureRepository(temp);
    await repo.save();
    expect(File('${temp.path}/vault.salp').existsSync(), isTrue);
    expect(
      latin1.decode(await File('${temp.path}/vault.salp').readAsBytes()),
      isNot(contains('FIXTURE-PRIVATE-KEY-NOT-REAL')),
    );

    await _surface(tester, desktopSize);
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('session-tab-strip')), findsOneWidget);
    expect(find.byKey(const Key('library-nav')), findsOneWidget);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(find.text('文档服务器'), findsWidgets);
    expect(find.text('构建服务器'), findsWidgets);
    await _shot(tester, root, '01-desktop-hosts.png', desktopSize);

    await tester.tap(find.byKey(const Key('library-nav-hosts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    await _shot(tester, root, '15-desktop-sidebar-open.png', desktopSize);

    await tester.tap(find.byKey(const Key('new-connection-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-connection-local')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await _shot(tester, root, '16-terminal-opened.png', desktopSize);
    await _until(tester, () => find.byType(TerminalView).evaluate().isNotEmpty);
    await _until(
      tester,
      () => find.textContaining('· 已连接').evaluate().isNotEmpty,
    );
    expect(find.byType(TerminalView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 250));
    await _shot(tester, root, '02-desktop-local-terminal.png', desktopSize);

    await tester.tap(find.byTooltip('关闭会话'));
    await _until(tester, () => find.byType(TerminalView).evaluate().isEmpty);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);

    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-nav-keys')));
    await tester.pumpAndSettle();
    expect(find.text('密钥管理'), findsOneWidget);
    expect(find.text('密钥示例主机'), findsWidgets);
    expect(find.textContaining('operator@key.example.test:22'), findsOneWidget);
    expect(find.text('私钥 · 已配置口令'), findsOneWidget);
    expect(find.text('仅显示认证元数据'), findsOneWidget);
    expect(find.textContaining('FIXTURE-PRIVATE-KEY-NOT-REAL'), findsNothing);
    expect(find.textContaining('FIXTURE-PASSPHRASE-NOT-REAL'), findsNothing);
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '03-desktop-keys.png', desktopSize);

    await tester.tap(find.byKey(const Key('library-nav-scripts')));
    await tester.pumpAndSettle();
    expect(find.text('脚本管理'), findsOneWidget);
    expect(find.byKey(const Key('script-editor-card')), findsOneWidget);
    expect(find.text('查看文档目录'), findsWidgets);
    expect(find.text('粘贴到所选会话'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '04-desktop-scripts.png', desktopSize);

    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await _settingsSection(tester, 'appearance');
    expect(find.text('深岩天青'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _shot(
      tester,
      root,
      '10-desktop-settings-appearance.png',
      desktopSize,
    );
    final workbenchState = tester.state(find.byType(Workbench));
    for (final preset in [
      AppearancePreset.slateAzure,
      AppearancePreset.nocturneAmber,
    ]) {
      await tester.tap(find.byKey(Key('appearance-preset-${preset.name}')));
      await _until(tester, () => repo.appearance.value.preset == preset);
      await tester.pumpAndSettle();
      expect(
        identical(tester.state(find.byType(Workbench)), workbenchState),
        isTrue,
      );
      await _shot(tester, root, 'settings-${preset.id}.png', desktopSize);
    }
    await tester.tap(find.byKey(const Key('appearance-preset-graphiteTeal')));
    await _until(
      tester,
      () => repo.appearance.value.preset == AppearancePreset.graphiteTeal,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('library-nav-hosts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-overview')), findsOneWidget);

    await _surface(tester, const Size(800, 480));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('session-tab-strip')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('session-tab-strip')),
        matching: find.byKey(const Key('settings-open-button')),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '11-short-800x480.png', const Size(800, 480));

    await _surface(tester, mediumSize);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-tab')), findsOneWidget);
    expect(find.byKey(const Key('new-connection-button')), findsOneWidget);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '05-medium-1024-hosts.png', mediumSize);

    await _surface(tester, compactSize);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('session-tab-strip')), findsOneWidget);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    expect(find.byKey(const Key('library-nav-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '06-compact-390-hosts.png', compactSize);

    await tester.tap(find.byKey(const Key('library-nav-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workbench-drawer')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('workbench-drawer')),
        matching: find.byKey(const Key('library-nav-hosts')),
      ),
      findsOneWidget,
    );
    expect(find.text('文档服务器'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '07-compact-390-drawer.png', compactSize);

    await tester.tapAt(const Offset(380, 200));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workbench-drawer')), findsNothing);

    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await _settingsSection(tester, 'appearance');
    expect(tester.takeException(), isNull);
    await _shot(tester, root, 'settings-compact.png', compactSize);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('saved host cards fit long names and enlarged system text', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final temp = await Directory.systemTemp.createTemp('salp-scaled-hosts-');
    addTearDown(() => temp.delete(recursive: true));
    final repo = _fixtureRepository(temp);
    repo.appearance.value = const AppearanceSettings(uiFontSize: 18);
    repo.hosts.insert(
      0,
      Host(
        id: 'fixture-long-name',
        name: '测试环境中名称特别长的文档和构建服务器',
        address: 'long-host-name.documentation.example.test',
        username: 'documentation-operator',
        group: '开发环境 / 文档服务 / 构建节点',
      ),
    );
    final root = GlobalKey();
    await _surface(tester, mediumSize);
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('host-card-fixture-long-name')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '17-scaled-text-desktop.png', mediumSize);

    await _surface(tester, compactSize);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _shot(tester, root, '18-scaled-text-compact.png', compactSize);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'SFTP fixture renders disconnected mock metadata without network',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final host = Host(
        id: 'fixture-sftp',
        name: 'Fixture SFTP',
        address: 'files.example.test',
        username: 'operator',
        group: '文档',
      );
      final session = SftpSession(
        host,
        local: LocalBrowser()..initialized = true,
      );
      try {
        session.local
          ..path = '/workspace'
          ..selectionPath = '/workspace';
        session.status = '测试数据 · 未连接';
        session.path = Uint8List.fromList(utf8.encode('/srv/fixture'));
        session.entries = [
          SftpName(
            filename: 'documents',
            longname: 'drwxr-xr-x 2 operator operator 4096 Jan 1 documents',
            attr: SftpFileAttrs(mode: SftpFileMode.value(0x41ed), size: 4096),
          ),
          SftpName(
            filename: 'readme.md',
            longname: '-rw-r--r-- 1 operator operator 182 Jan 1 readme.md',
            attr: SftpFileAttrs(mode: SftpFileMode.value(0x81a4), size: 182),
          ),
          SftpName(
            filename: 'release.txt',
            longname: '-rw-r--r-- 1 operator operator 4096 Jan 1 release.txt',
            attr: SftpFileAttrs(mode: SftpFileMode.value(0x81a4), size: 4096),
          ),
          SftpName(
            filename: 'current',
            longname:
                'lrwxrwxrwx 1 operator operator 8 Jan 1 current -> release.txt',
            attr: SftpFileAttrs(mode: SftpFileMode.value(0xa1ff)),
          ),
        ];

        await _surface(tester, desktopSize);
        final root = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: const Locale('zh'),
              localizationsDelegates: salpLocalizationDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: salpTheme(),
              home: _SftpFixture(session: session),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sftp-fixture-banner')), findsOneWidget);
        expect(find.textContaining('SFTP FIXTURE'), findsOneWidget);
        expect(find.textContaining('UI TEST DATA ONLY'), findsOneWidget);
        expect(find.textContaining('测试数据 · 未连接'), findsOneWidget);
        expect(find.text('/srv/fixture'), findsOneWidget);
        expect(find.text('documents'), findsOneWidget);
        expect(find.text('readme.md'), findsOneWidget);
        expect(find.text('182 B'), findsOneWidget);
        expect(find.text('目录'), findsOneWidget);
        expect(find.text('符号链接'), findsOneWidget);
        expect(find.text('新建目录'), findsOneWidget);
        expect(find.byTooltip('新建目录'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _shot(tester, root, '08-desktop-sftp-fixture.png', desktopSize);

        await _surface(tester, compactSize);
        await tester.pumpAndSettle();
        expect(find.text('新建目录'), findsNothing);
        expect(find.byTooltip('新建目录'), findsOneWidget);
        expect(find.byTooltip('上传文件'), findsOneWidget);
        expect(find.byTooltip('下载所选'), findsOneWidget);
        expect(find.text('readme.md'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _shot(
          tester,
          root,
          '09-compact-390-sftp-fixture.png',
          compactSize,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      } finally {
        await session.close();
        session.dispose();
      }
    },
  );
}
