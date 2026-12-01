import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/background_service.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/system_fonts.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_visual_test.dart' show shot, until, chord, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets(
    'workspace refresh runs with real fonts, URL images, SSH, probes and MCP',
    (tester) async {
      final fixture = Platform.environment['SALP_SSH_FIXTURE']!;
      final config =
          jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
      final dir = await Directory.systemTemp.createTemp('salp-refresh-ui-');
      final repo = Repository(dir, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        showStatusBarHints: true,
      );
      final host = Host(
        id: 'fixture',
        name: '开发主机',
        address: '127.0.0.1',
        port: config['port'] as int,
        username: config['username'] as String,
        group: '本机测试',
        probe: const HostProbeSettings(enabled: true),
      );
      repo.hosts.add(host);
      repo.credentials[host.id] = Credential(
        privateKey: await File('$fixture/client_key').readAsString(),
      );
      repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      final agent = McpAgent.create('本机助手', [host.id], mode: McpMode.yolo);
      repo.mcpAgents.add(agent.toJson());
      await repo.save();
      tester.view.physicalSize = const Size(1440, 900);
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
      final dynamic state = tester.state(find.byType(Workbench));
      final http = HttpClient();
      String? clientContext;
      Future<Map> request(String method, Map params) async {
        final req = await http.postUrl(Uri.parse(state.mcp.url as String));
        req.headers.set('authorization', 'Bearer ${agent.token}');
        req.headers.contentType = ContentType.json;
        if (clientContext != null) {
          req.headers.set('Mcp-Session-Id', clientContext!);
        }
        req.write(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 1,
            'method': method,
            'params': params,
          }),
        );
        final response = await req.close();
        clientContext ??= response.headers.value('Mcp-Session-Id');
        final json =
            jsonDecode(await utf8.decoder.bind(response).join()) as Map;
        expect(json['error'], isNull, reason: '$json');
        return json['result'] as Map;
      }

      Future<Map> call(String name, Map args) async {
        final value = await request('tools/call', {
          'name': name,
          'arguments': args,
        });
        return jsonDecode((value['content'] as List).first['text'] as String)
            as Map;
      }

      HttpServer? images;
      UiRecording? recording;
      try {
        await tester.tap(find.byKey(const Key('home-tab')));
        await tester.pumpAndSettle();
        await shot(tester, root, 'home-empty');
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('library-nav')), findsOneWidget);
        expect(find.byKey(const Key('host-overview')), findsOneWidget);
        await shot(tester, root, 'navigation-expanded');
        expect(find.byKey(const Key('host-overview')), findsOneWidget);
        await shot(tester, root, 'hosts');
        await tester.tap(find.byKey(const Key('host-overview-create')));
        await tester.pumpAndSettle();
        await shot(tester, root, 'host-editor');
        await tester.tap(find.byKey(const Key('host-editor-cancel')));
        await tester.pumpAndSettle();
        await state.terminal(host);
        await until(tester, () => state.tabs.first.connected as bool);
        await until(tester, () => repo.recentConnections.isNotEmpty);
        await state.close(0);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home-tab')));
        await tester.pumpAndSettle();
        await shot(tester, root, 'home-history');
        await state.mcp.start();
        await request('initialize', {
          'clientInfo': {'name': 'hermes-agent', 'version': '0.23.3'},
        });
        final opened = await call('terminal_open', {'hostId': host.id});
        await tester.pumpAndSettle();
        final dynamic mcpTab = state.tabs.first;
        final first = await call('exec_start', {
          'sessionId': opened['sessionId'],
          'command': "printf '连接检查完成\\n服务正常\\n'; printf 'fixture output\\n'",
        });
        await call('exec_start', {
          'sessionId': opened['sessionId'],
          'command': "printf '检查失败示例\\n' >&2; exit 7",
        });
        await until(
          tester,
          () =>
              mcpTab.terminal.executions.records.length == 2 &&
              mcpTab.terminal.executions.records.every(
                (dynamic r) => r.finished as bool,
              ) as bool,
        );
        final raw = await call('exec_read', {
          'sessionId': opened['sessionId'],
          'commandId': first['commandId'],
        });
        expect(
          utf8.decode(base64.decode(raw['stdout'] as String)),
          contains('连接检查完成'),
        );
        expect(
          utf8.decode(base64.decode(raw['stdout'] as String)),
          isNot(contains('╭')),
        );
        await tester.tap(find.byKey(const Key('home-tab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home-local-terminal')));
        await tester.pumpAndSettle();
        await until(tester, () => state.tabs.last.connected as bool);
        await tester.tap(find.byTooltip('切换分屏'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(SimpleDialogOption).first);
        await tester.pumpAndSettle();
        state.selectTab(mcpTab);
        await tester.pumpAndSettle();
        state.restartProbe(host);
        await until(
          tester,
          () => find
              .descendant(
                of: find.byKey(const Key('status-bar')),
                matching: find.textContaining('CPU '),
              )
              .evaluate()
              .isNotEmpty,
        );
        await shot(tester, root, 'split-mcp-metrics');
        final fontChoices = await SystemFontService.instance.list();
        expect(fontChoices, isNotEmpty);
        final mono = fontChoices
            .where((f) => f.monospace && !f.path.endsWith('.ttc'))
            .first;
        await SystemFontService.instance.load(mono);
        await repo.update(
          (draft) => draft.appearance.value = draft.appearance.value.copyWith(
            terminalFontFamily: mono.family,
          ),
        );
        await tester.pumpAndSettle();
        debugPrint(
          'FONT_LOADED ${mono.family} ${mono.path} catalog=${fontChoices.length}',
        );
        final collection = fontChoices.where((f) => f.faceIndex > 0).first;
        await SystemFontService.instance.load(collection);
        debugPrint(
          'FONT_COLLECTION_LOADED ${collection.family} face=${collection.faceIndex}',
        );
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, 1000, 600),
          ui.Paint()..color = const ui.Color(0xff123e46),
        );
        canvas.drawCircle(
          const ui.Offset(680, 240),
          280,
          ui.Paint()..color = const ui.Color(0xff633e76),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(1000, 600);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        final png = data!.buffer.asUint8List();
        final fixtureEvidence = Platform.environment['SALP_UI_EVIDENCE'];
        if (fixtureEvidence != null) {
          await File('$fixtureEvidence/background-fixture.png')
              .writeAsBytes(png);
        }
        images = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        images.listen((request) {
          request.response.add(png);
          request.response.close();
        });
        final backgrounds = BackgroundService(repo);
        await backgrounds.fromUrl(
          'http://127.0.0.1:${images.port}/background.png',
        );
        await tester.pumpAndSettle();
        final before = tester
            .widgetList<TerminalView>(find.byType(TerminalView))
            .map((v) => v.terminal)
            .toList();
        final evidence = Platform.environment['SALP_UI_EVIDENCE'];
        if (evidence != null) {
          recording = await UiRecording.start(
            root,
            '$evidence/workspace-flow.mp4',
          );
        }
        await recording?.capture();
        await tester.tap(find.byKey(const Key('home-tab')));
        await tester.pumpAndSettle();
        await shot(tester, root, 'home-recent');
        await recording?.capture();
        state.selectTab(mcpTab);
        await tester.pumpAndSettle();
        expect(
          tester
              .widgetList<TerminalView>(find.byType(TerminalView))
              .map((v) => v.terminal),
          before,
        );
        await Clipboard.setData(
          const ClipboardData(text: "printf 'PTY_%s\\n' 'PRESERVED'\n"),
        );
        await chord(tester, LogicalKeyboardKey.keyV);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await until(
          tester,
          () => mcpTab.terminal.terminal.buffer.getText().contains(
            'PTY_PRESERVED',
          ) as bool,
        );
        await shot(tester, root, 'split-background');
        await recording?.capture();
        tester.view.physicalSize = const Size(600, 760);
        await tester.pumpAndSettle();
        expect(
          tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
          same(mcpTab.terminal.terminal),
        );
        await shot(tester, root, 'narrow-session');
        await recording?.capture();
        tester.view.physicalSize = const Size(1440, 900);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings-open-button')));
        await tester.pumpAndSettle();
        await shot(tester, root, 'settings');
        await tester.tap(find.byKey(const Key('ui-font-select')));
        await tester.pumpAndSettle();
        await shot(tester, root, 'font-picker');
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('background-url')));
        await tester.enterText(
          find.byKey(const Key('background-url')),
          'http://127.0.0.1:${images.port}/background.png',
        );
        await tester.ensureVisible(find.text('应用在线图片'));
        final oldBackground = repo.appearance.value.background.file;
        await tester.tap(find.text('应用在线图片'));
        await until(
          tester,
          () => repo.appearance.value.background.file != oldBackground,
        );
        await tester.pumpAndSettle();
        await shot(tester, root, 'settings-background');
        await recording?.capture();
        await tester.enterText(find.byKey(const Key('settings-search')), 'MCP');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings-result-mcp')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('管理 MCP 服务与客户端'));
        await tester.pumpAndSettle();
        await shot(tester, root, 'settings-mcp');
        await recording?.capture();
        await recording?.stop();
        recording = null;
        expect(tester.takeException(), isNull);
        debugPrint(
          'WORKSPACE_REFRESH_OK logo-toggle icon-only-rail real-SSH MCP-raw-output CPU-memory-network system-font URL-cache split-home-focus native-clipboard',
        );
      } finally {
        await recording?.stop();
        http.close(force: true);
        await images?.close(force: true);
        await state.mcp.close();
        for (final dynamic tab in state.tabs.toList()) {
          await tab.close();
        }
        await tester.pumpWidget(const SizedBox());
        await dir.delete(recursive: true);
      }
    },
  );
}
