import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/background_service.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/mcp_execution.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/system_fonts.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:salp/ui/mcp_execution_overlay.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_visual_test.dart' show shot, until, chord, UiRecording;

// Register the actual Linux font faces for deterministic, readable evidence.
// Flutter's test font otherwise masks the header glyphs with rectangles.
Future<void> _loadEvidenceFonts() async {
  const cjk = '/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc';
  final toolchain =
      Platform.environment['SALP_TOOLCHAIN'] ??
      '${Platform.environment['HOME']}/.local/share/salp-flutter-spike';
  final icons =
      '$toolchain/flutter/bin/cache/artifacts/material_fonts/'
      'MaterialIcons-Regular.otf';
  final choices = {
    // These collection indices are the named SC proportional/mono faces,
    // rather than TTC's first (JP proportional) face.
    'Noto Sans CJK SC': (cjk, 2),
    'Noto Sans Mono CJK SC': (cjk, 7),
    'monospace': (cjk, 7),
    'MaterialIcons': (icons, 0),
  };
  for (final entry in choices.entries) {
    final bytes = prepareFontBytes(
      await File(entry.value.$1).readAsBytes(),
      entry.value.$2,
    );
    await (FontLoader(
      entry.key,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

Future<void> _executionScenes(
  WidgetTester tester,
  GlobalKey root,
  TerminalSession session,
  String sessionId,
  Future<Map> Function(String, Map) call,
) async {
  final terminal = session.terminal;
  TerminalView getView() =>
      tester.widget<TerminalView>(find.byType(TerminalView));
  Future<void> capture(String state) async {
    for (final size in [const Size(1440, 900), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final view = getView();
      view.scrollController!.jumpTo(
        view.scrollController!.position.maxScrollExtent,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('session-toolbar')), findsOneWidget);
      expect(find.byKey(const Key('mcp-execution-frame')), findsOneWidget);
      expect(find.byType(McpExecutionOverlay), findsOneWidget);
      await shot(
        tester,
        root,
        'mcp-$state-${size.width.toInt()}x${size.height.toInt()}',
      );
      for (final record in session.executions.records) {
        final region = record.region;
        final header = region?.header;
        debugPrint(
          'MCP_REGION #${record.sequence} viewport=$size '
          'valid=${region?.valid} body=${region?.hasBody} '
          'generation=${region?.eraseGeneration}/${terminal.mainBuffer.displayEraseGeneration} '
          'header=${header?.attached == true ? header!.offset : 'detached'} '
          'start=${region?.start.attached == true ? region!.start.offset : 'detached'} '
          'end=${region?.end.attached == true ? region!.end.offset : 'detached'}',
        );
        if (header?.attached == true) {
          debugPrint(
            'MCP_HEADER #${record.sequence} '
            '${terminal.mainBuffer.lines[header!.offset.y].getText()} | '
            '${terminal.mainBuffer.lines[header.offset.y + 1].getText()}',
          );
        }
        expect(
          region?.drawable,
          isTrue,
          reason: 'execution #${record.sequence} at $size',
        );
      }
    }
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
  }

  // HTTP exec_start opens a real SSH exec channel. A fixture file gates its
  // completion, keeping the running screenshots repeatable even on slow CI.
  final gate =
      '${Directory.systemTemp.path}/salp-overlay-${DateTime.now().microsecondsSinceEpoch}';
  final running = await call('exec_start', {
    'sessionId': sessionId,
    'command':
        "printf 'RUNNING_READY\\n'; while [ ! -f '$gate' ]; do sleep 0.1; done; printf 'FINISHED_READY\\n'",
  });
  final record = session.executions.records.last;
  expect(record.sequence, 3);
  try {
    await until(tester, () => record.stdout.contains('RUNNING_READY'));
    expect(record.finished, isFalse);
    await capture('running');
    await File(gate).writeAsString('finish');
    await until(tester, () => record.finished);
    expect(record.exitCode, 0);
    expect(record.stdout, contains('FINISHED_READY'));
    await capture('finished');
    final raw = await call('exec_read', {
      'sessionId': sessionId,
      'commandId': running['commandId'],
    });
    final stdout = utf8.decode(base64.decode(raw['stdout'] as String));
    expect(stdout, contains('RUNNING_READY\nFINISHED_READY\n'));
    expect(stdout, isNot(contains(record.agentLabel)));
    expect(stdout, isNot(contains('#3')));
  } finally {
    // Always release the remote process if a visual assertion fails.
    await File(gate).writeAsString('finish');
  }

  // HTTP terminal_write sends bytes through the actual SSH PTY; the remote
  // echo and output, rather than a synthetic record, extend this region.
  await session.send("stty echo; printf 'ECHO_%s\\n' 'READY'\n");
  await until(tester, () => terminal.buffer.getText().contains('ECHO_READY'));
  await call('terminal_write', {
    'sessionId': sessionId,
    'base64': base64.encode(
      utf8.encode("printf 'INTERACTIVE_%s\\n' 'READY'\n"),
    ),
  });
  final interactive = session.executions.records.last;
  await until(tester, () => interactive.stdout.contains('INTERACTIVE_READY'));
  expect(interactive.sequence, 4);
  expect(interactive.interactive, isTrue);
  expect(interactive.sent, isTrue);
  await capture('interactive');
  // Human takeover freezes the record before the controlled viewport probes.
  await session.send('\n');
  await until(tester, () => interactive.finished);
  await tester.pumpAndSettle();

  // These two probes deliberately control the existing buffer/scroll API;
  // they test viewport behaviour, not another HTTP or remote-shell execution.
  for (var row = 0; row < 100; row++) {
    terminal.write('viewport history $row\r\n');
  }
  await tester.pumpAndSettle();
  final view = getView();
  final render =
      (view.key! as GlobalKey<TerminalViewState>).currentState!.renderTerminal;
  final scroll = view.scrollController!;
  expect(scroll.position.maxScrollExtent, greaterThan(0));
  scroll.jumpTo(0);
  await tester.pumpAndSettle();
  expect(
    render.getOffset(record.region!.header.offset).dy,
    greaterThanOrEqualTo(0),
  );
  await shot(tester, root, 'mcp-history-scroll-1440x900');
  terminal.write(
    '\x1b[?1049h\x1b[2J\x1b[HAlt-screen viewport probe\r\nNo main-buffer execution frames',
  );
  await tester.pumpAndSettle();
  expect(terminal.isUsingAltBuffer, isTrue);
  expect(record.region!.drawable, isTrue);
  await shot(tester, root, 'mcp-alt-hidden-1440x900');
  terminal.write('\x1b[?1049l');
  await tester.pumpAndSettle();
  scroll.jumpTo(0);
  await tester.pumpAndSettle();
  expect(terminal.isUsingAltBuffer, isFalse);
  expect(record.region!.drawable, isTrue);
  await shot(tester, root, 'mcp-main-restored-1440x900');
  debugPrint(
    'MCP_OVERLAY_UI_OK HTTP+SSH running=#3 finished=#3 interactive=#4 '
    '1440x900 390x844; direct-buffer history/alt/main; local=${record.startedAt.toLocal()}',
  );
}

// The existing history/alt probes above write directly to the buffer. Every
// setup, control sequence and marker below instead travels through HTTP
// terminal_write -> SSH PTY -> remote bash printf -> session terminal output.
Future<void> _partialEraseScenes(
  WidgetTester tester,
  GlobalKey root,
  TerminalSession session,
  String sessionId,
  Future<Map> Function(String, Map) call,
) async {
  final terminal = session.terminal;
  final original = session.executions.records.toList();
  expect(original.map((record) => record.sequence), [1, 2, 3, 4]);
  final oldText = terminal.buffer.getText();
  expect(oldText, contains('RUNNING_READY'));
  expect(oldText, contains('INTERACTIVE_READY'));

  TerminalView getView() =>
      tester.widget<TerminalView>(find.byType(TerminalView));

  Future<void> bottom() async {
    await tester.pumpAndSettle();
    final scroll = getView().scrollController!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
  }

  void expectFrame(McpExecutionRecord record, {bool visible = true}) {
    final region = record.region!;
    expect(region.drawable, visible, reason: 'region #${record.sequence}');
    if (!region.header.attached) {
      expect(visible, isFalse);
      return;
    }
    final render = (getView().key! as GlobalKey<TerminalViewState>)
        .currentState!
        .renderTerminal;
    final box = tester.renderObject<RenderBox>(find.byType(McpExecutionOverlay));
    final origin = render.localToGlobal(Offset.zero, ancestor: box);
    final top = render.getOffset(region.header.offset).dy + origin.dy + 0.5;
    expect(
      _borders(_recordPaint(tester)).any((rect) => (rect.top - top).abs() < 0.01),
      visible,
      reason: 'painted border for #${record.sequence}, top=$top',
    );
  }

  Future<void> revealFrame(McpExecutionRecord record) async {
    final view = getView();
    final render = (view.key! as GlobalKey<TerminalViewState>)
        .currentState!
        .renderTerminal;
    final scroll = view.scrollController!;
    final row = render.getOffset(record.region!.header.offset).dy;
    scroll.jumpTo(
      (scroll.offset + row).clamp(0.0, scroll.position.maxScrollExtent).toDouble(),
    );
    await tester.pumpAndSettle();
    expectFrame(record);
  }

  Future<void> expectOldFrames() async {
    for (final record in original) {
      expect(record.region!.drawable, isTrue, reason: 'old #${record.sequence}');
      await revealFrame(record);
    }
    expect(terminal.buffer.getText(), contains('RUNNING_READY'));
    expect(terminal.buffer.getText(), contains('INTERACTIVE_READY'));
  }

  Future<McpExecutionRecord> remote(String script, String tag) async {
    // The full acknowledgement never occurs in the command's echoed text.
    // Waiting for cells as well as stdout waits for terminal parsing to finish.
    final marker = 'PTY_ED_$tag';
    expect(terminal.buffer.getText(), isNot(contains(marker)));
    await call('terminal_write', {
      'sessionId': sessionId,
      'base64': base64.encode(
        utf8.encode("$script; printf 'PTY_ED_%s\\n' '$tag'\n"),
      ),
    });
    final record = session.executions.records.last;
    expect(record.interactive, isTrue);
    expect(record.sent, isTrue);
    await until(
      tester,
      () =>
          record.stdout.contains(marker) &&
          terminal.buffer.getText().contains(marker),
    );
    await bottom();
    return record;
  }

  Future<void> finish(McpExecutionRecord record) async {
    // Human takeover freezes this record before the next HTTP command. No ED
    // is sent here; every erase is an explicit printf in remote() below.
    await session.send('\n');
    await until(tester, () => record.finished);
    await tester.pumpAndSettle();
  }

  int screenRow(String marker) {
    final buffer = terminal.mainBuffer;
    var row = 0;
    for (; row < buffer.height; row++) {
      if (buffer.lines[row].getText().contains(marker)) break;
    }
    expect(row, lessThan(buffer.height), reason: 'cells before erase: $marker');
    final screen = row - buffer.scrollBack + 1;
    expect(screen, inInclusiveRange(1, terminal.viewHeight));
    return screen;
  }

  int eraseRowAfterReservation(String marker) {
    final row = screenRow(marker);
    final buffer = terminal.mainBuffer;
    expect(buffer.cursorX, 0, reason: 'acknowledgement ends in newline');
    // terminal_write reserves exactly two CRLF rows before sending input.
    // With echo disabled those are the only rows added before printf's CUP.
    final overflow = buffer.cursorY + 2 - (terminal.viewHeight - 1);
    final target = row - (overflow > 0 ? overflow : 0);
    expect(target, inInclusiveRange(1, terminal.viewHeight));
    return target;
  }

  await expectOldFrames();
  for (final record in original) {
    expect(
      record.region!.end.offset.y,
      lessThan(terminal.mainBuffer.scrollBack),
      reason: 'original #${record.sequence} is outside the erase viewport',
    );
  }
  // Keep deterministic bash/no prompt redraw, but explicitly output actual ED
  // bytes from that shell. Disabling echo also prevents long control commands
  // from wrapping and moving the precomputed cursor target before printf runs.
  final keep = await remote(
    "stty -echo; printf 'ED_KEEP_%s\\n' 'BODY'",
    'KEEP_READY',
  );
  await revealFrame(keep);
  await finish(keep);
  final ed0 = await remote("printf 'ED0_ERASE_%s\\n' 'BODY'", 'ED0_READY');
  await revealFrame(keep);
  await revealFrame(ed0);
  await finish(ed0);
  final ed0Region = ed0.region!;

  // ED0 begins on future blank cells below every completed region, as a prompt
  // redraw would. A global generation invalidation would fail these assertions.
  final outside = await remote("printf '\\033[0J'", 'OUTSIDE_DONE');
  expect(terminal.buffer.getText(), contains('ED_KEEP_BODY'));
  expect(terminal.buffer.getText(), contains('ED0_ERASE_BODY'));
  await revealFrame(keep);
  await revealFrame(ed0);
  await revealFrame(outside);
  await expectOldFrames();
  await finish(outside);

  // Target the actual output cells, adjusted for this next record's two rows.
  // ACK is then written at the viewport bottom, away from the kept region.
  final ed0Row = eraseRowAfterReservation('ED0_ERASE_BODY');
  expect(ed0Region.drawable, isTrue);
  expect(terminal.buffer.getText(), contains('ED_KEEP_BODY'));
  final erase0 = await remote(
    "printf '\\033[$ed0Row;1H\\033[0J"
    "\\033[${terminal.viewHeight};1H'",
    'ERASE0_DONE',
  );
  expect(terminal.buffer.getText(), isNot(contains('ED0_ERASE_BODY')));
  expect(terminal.buffer.getText(), contains('ED_KEEP_BODY'));
  expect(ed0Region.valid, isFalse);
  expect(ed0Region.drawable, isFalse);
  expectFrame(ed0, visible: false);
  await revealFrame(keep);
  await expectOldFrames();
  await finish(erase0);

  // New padding is real SSH output too, not another direct-buffer probe. It
  // resumes below existing text, then moves the kept region into scrollback.
  final padding = await remote(
    "printf '\\033[${terminal.viewHeight};1H\\n'; "
    "for ((i=0; i<${terminal.viewHeight + 12}; i++)); do "
    "printf 'SSH padding %s\\n' \"\$i\"; done",
    'PADDING_DONE',
  );
  await finish(padding);
  expect(keep.region!.end.offset.y, lessThan(terminal.mainBuffer.scrollBack));
  final ed1 = await remote("printf 'ED1_ERASE_%s\\n' 'BODY'", 'ED1_READY');
  await finish(ed1);
  final later = await remote("printf 'ED1_KEEP_%s\\n' 'BODY'", 'LATER_READY');
  await revealFrame(ed1);
  await revealFrame(later);
  await finish(later);
  final ed1Region = ed1.region!;
  final ed1Row = eraseRowAfterReservation('ED1_ERASE_BODY');
  expect(ed1Region.drawable, isTrue);
  expect(later.region!.drawable, isTrue);
  expect(terminal.buffer.getText(), contains('ED1_KEEP_BODY'));
  final erase1 = await remote(
    "printf '\\033[$ed1Row;${terminal.viewWidth}H\\033[1J"
    "\\033[${terminal.viewHeight};1H'",
    'ERASE1_DONE',
  );
  expect(terminal.buffer.getText(), isNot(contains('ED1_ERASE_BODY')));
  expect(terminal.buffer.getText(), contains('ED1_KEEP_BODY'));
  expect(terminal.buffer.getText(), contains('ED_KEEP_BODY'));
  expect(ed1Region.valid, isFalse);
  expect(ed1Region.drawable, isFalse);
  expect(keep.region!.drawable, isTrue, reason: 'untouched scrollback');
  expectFrame(ed1, visible: false);
  await revealFrame(keep);
  await revealFrame(later);
  await expectOldFrames();
  await finish(erase1);

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    expect(ed0Region.valid, isFalse);
    expect(ed0Region.drawable, isFalse);
    expect(ed1Region.valid, isFalse);
    expect(ed1Region.drawable, isFalse);
    expect(keep.region!.drawable, isTrue);
    expect(later.region!.drawable, isTrue);
    expect(terminal.buffer.getText(), isNot(contains('ED0_ERASE_BODY')));
    expect(terminal.buffer.getText(), isNot(contains('ED1_ERASE_BODY')));
    expect(terminal.buffer.getText(), contains('ED1_KEEP_BODY'));
    await expectOldFrames();
    await revealFrame(later);
    expectFrame(ed1, visible: false);
    expect(find.byKey(const Key('session-toolbar')), findsOneWidget);
    expect(find.byKey(const Key('mcp-execution-frame')), findsOneWidget);
    expect(find.byType(McpExecutionOverlay), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Every state/text/paint assertion above precedes the new evidence image.
    await shot(
      tester,
      root,
      'mcp-partial-clear-preserved-${size.width.toInt()}x${size.height.toInt()}',
    );
  }
  debugPrint(
    'MCP_PARTIAL_ERASE_OK HTTP terminal_write -> SSH PTY -> bash printf '
    'ED0 future blank kept history; ED0/ED1 intersections invalid; '
    'ED1 later/scrollback preserved; 390x844 1440x900',
  );
}

TestRecordingCanvas _recordPaint(WidgetTester tester) {
  final paint = tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(McpExecutionOverlay),
          matching: find.byType(CustomPaint),
        ),
      )
      .firstWhere((paint) => paint.foregroundPainter != null);
  final canvas = TestRecordingCanvas();
  paint.foregroundPainter!.paint(
    canvas,
    tester.getSize(find.byType(McpExecutionOverlay)),
  );
  return canvas;
}

List<Rect> _borders(TestRecordingCanvas canvas) => canvas.invocations
    .where(
      (call) =>
          call.invocation.memberName == #drawRect &&
          (call.invocation.positionalArguments[1] as Paint).style ==
              PaintingStyle.stroke,
    )
    .map((call) => call.invocation.positionalArguments.first as Rect)
    .toList();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets(
    'workspace refresh runs with real fonts, URL images, SSH, probes and MCP',
    (tester) async {
      await _loadEvidenceFonts();
      final fixture = Platform.environment['SALP_SSH_FIXTURE']!;
      final config =
          jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
      final dir = await Directory.systemTemp.createTemp('salp-refresh-ui-');
      final repo = Repository(dir, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        showStatusBarHints: true,
        uiFontFamily: 'Noto Sans CJK SC',
        terminalFontFamily: 'Noto Sans Mono CJK SC',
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
      repo.mcpMode = McpMode.yolo;
      final agent = McpAgent.create('hermes', [host.id]);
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
        await state.mcp.start(port: 0);
        await request('initialize', {
          'clientInfo': {'name': 'hermes-agent', 'version': '0.23.3'},
        });
        final opened = await call('terminal_open', {'hostId': host.id});
        await tester.pumpAndSettle();
        final dynamic mcpTab = state.tabs.first;
        // The SSH fixture authenticates as the local user. Replace their shell
        // before reserving regions so prompt frameworks cannot issue ED while
        // the exec channel streams output. This still uses the real SSH PTY.
        final session = mcpTab.terminal as TerminalSession;
        await session.send("exec /bin/bash --noprofile --norc\n");
        await tester.pumpAndSettle();
        await session.send(
          "export PS1=''; set +o emacs; set +o vi; stty -echo; printf 'FIXTURE_%s\\n' 'READY'\n",
        );
        await until(
          tester,
          () => session.terminal.buffer.getText().contains('FIXTURE_READY'),
        );
        await tester.pumpAndSettle();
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
        await _executionScenes(
          tester,
          root,
          mcpTab.terminal as TerminalSession,
          opened['sessionId'] as String,
          call,
        );
        await _partialEraseScenes(
          tester,
          root,
          session,
          opened['sessionId'] as String,
          call,
        );
        await tester.tap(find.byKey(const Key('new-connection-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new-connection-local')));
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
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
        await shot(tester, root, 'library-after-background');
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
        await shot(tester, root, 'settings-mcp');
        await recording?.capture();
        await recording?.stop();
        recording = null;
        expect(tester.takeException(), isNull);
        debugPrint(
          'WORKSPACE_REFRESH_OK logo-toggle icon-only-rail real-SSH MCP-raw-output CPU-memory-network system-font URL-cache split-local-focus native-clipboard',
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
