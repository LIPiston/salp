import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/vnc.dart';
import 'package:salp/main.dart' as app;
import 'package:salp/ui/vnc_view.dart';
import 'package:salp/ui/workbench.dart';

/// Run with tool/verify_vnc_ui.py.  The wrapper owns the private TigerVNC
/// server, its GTK desktop on a separate X display, the Flutter Xvfb display,
/// the isolated HOME/SALP_DATA_DIR/XDG/keyring and the evidence directory.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized()
          .shouldPropagateDevicePointerEvents =
      true;
  final fixture = Platform.environment['SALP_VNC_FIXTURE'];
  testWidgets(
    'native Linux VNC UI renders the real desktop, carries OS input and holds lock boundaries',
    (tester) async {
      expect(
        fixture,
        isNotNull,
        reason: 'run tool/verify_vnc_ui.py; never point this test at a real desktop',
      );
      final fixtureRoot = Directory(fixture!);
      final config = jsonDecode(
        await File('${fixtureRoot.path}/public.json').readAsString(),
      ) as Map<String, dynamic>;
      final vncPort = config['vnc_port'] as int;
      final remoteDisplay = config['display'] as String;
      final fixturePassword = config['password'] as String;
      final width = config['width'] as int;
      final height = config['height'] as int;
      final eventsFile = File('${fixtureRoot.path}/events.jsonl');
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      final dataDir = Platform.environment['SALP_DATA_DIR'];
      final home = Platform.environment['HOME'];
      final flutterDisplay = Platform.environment['DISPLAY'];

      expect(evidence, isNotNull, reason: 'the wrapper must own evidence');
      expect(dataDir, '${fixtureRoot.path}/vault');
      expect(home, '${fixtureRoot.path}/home');
      expect(
        Platform.environment['XDG_RUNTIME_DIR'],
        '${fixtureRoot.path}/runtime',
      );
      expect(Platform.environment['TMPDIR'], '${fixtureRoot.path}/tmp');
      expect(dataDir, isNot(startsWith('$home/')));
      expect(fixtureRoot.path, isNot(startsWith('$home/')));
      expect(Platform.environment['SSH_AUTH_SOCK'], isNull);
      expect(flutterDisplay, isNotNull);
      expect(
        flutterDisplay,
        isNot(remoteDisplay),
        reason: 'Flutter and the VNC fixture must use separate X displays',
      );
      expect(vncPort, inInclusiveRange(1, 65535));
      expect(width, 640);
      expect(height, 480);

      Future<void> until(
        bool Function() condition, {
        Duration timeout = const Duration(seconds: 30),
        String reason = 'condition',
      }) async {
        final deadline = DateTime.now().add(timeout);
        while (!condition() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(condition(), true, reason: reason);
      }

      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      int code(String value) => value.codeUnitAt(0);

      dynamic workbenchState() => tester.state(find.byType(Workbench));
      List<dynamic> tabs() => workbenchState().tabs as List<dynamic>;

      dynamic tabWhere(bool Function(dynamic tab) test) {
        for (final tab in tabs()) {
          if (test(tab)) return tab;
        }
        return null;
      }

      List<Map<String, dynamic>> gtkEvents() {
        if (!eventsFile.existsSync()) return const [];
        final events = <Map<String, dynamic>>[];
        for (final line in eventsFile.readAsLinesSync()) {
          if (line.trim().isEmpty) continue;
          try {
            events.add(jsonDecode(line) as Map<String, dynamic>);
          } catch (_) {
            // GTK appends a complete line per event; ignore a partial read.
          }
        }
        return events;
      }

      Future<void> xdotool(List<String> arguments) async {
        final result = await Process.run('xdotool', arguments);
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }

      Future<void> clickRawImage({
        double xFraction = 0.25,
        double yFraction = 0.25,
      }) async {
        final rawImage = find.descendant(
          of: find.byType(VncView),
          matching: find.byType(RawImage),
        );
        expect(rawImage, findsOneWidget);
        final bounds = tester.getRect(rawImage);
        final point = Offset(
          bounds.left + bounds.width * xFraction,
          bounds.top + bounds.height * yFraction,
        );
        final window = await _salpWindow();
        await xdotool(['windowfocus', window]);
        await xdotool([
          'mousemove',
          '--window',
          window,
          '${point.dx.round()}',
          '${point.dy.round()}',
          'click',
          '1',
        ]);
        await tester.pump(const Duration(milliseconds: 250));
      }

      Future<void> nativeCommand(String command) async {
        final terminalView = find.byType(TerminalView);
        expect(terminalView, findsOneWidget);
        final point = tester.getCenter(terminalView);
        final window = await _salpWindow();
        for (final arguments in [
          ['windowfocus', window],
          [
            'mousemove',
            '--window',
            window,
            '${point.dx.round()}',
            '${point.dy.round()}',
            'click',
            '1',
          ],
          ['type', '--clearmodifiers', '--delay', '2', command],
          ['key', 'Return'],
        ]) {
          await xdotool(arguments);
        }
        await tester.pump(const Duration(milliseconds: 250));
      }

      Future<void> writeMarker(String name, String content) async {
        final marker = File('${fixtureRoot.path}/$name');
        await nativeCommand(
          "printf '%s' ${_shellQuote(content)} > ${_shellQuote(marker.path)}",
        );
        await until(
          marker.existsSync,
          timeout: const Duration(seconds: 20),
          reason: 'local PTY did not write $name',
        );
        expect(await marker.readAsString(), content);
      }

      Future<Uint8List> rawImageBytes() async {
        final rawImage = find.descendant(
          of: find.byType(VncView),
          matching: find.byType(RawImage),
        );
        expect(rawImage, findsOneWidget);
        final image = tester.widget<RawImage>(rawImage).image;
        expect(image, isNotNull);
        final bytes = await tester.runAsync(
          () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
        );
        expect(bytes, isNotNull);
        return bytes!.buffer.asUint8List();
      }

      app.main();
      await until(
        () => find.byKey(const Key('host-overview')).evaluate().isNotEmpty,
        reason: 'home screen did not appear',
      );
      final repo = tester.widget<Workbench>(find.byType(Workbench)).repository;
      expect(repo.masterPassword, isNull);
      expect(tabs(), isEmpty);

      // Create the application master password through the real settings UI.
      const masterPassword = 'salp-vnc-fixture-master-password';
      await tester.ensureVisible(find.byKey(const Key('settings-open-button')));
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-security')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('设置主密码'));
      await tester.pumpAndSettle();
      await until(
        () => find.text('设置主密码（至少 8 字符）').evaluate().isNotEmpty,
        reason: 'master password prompt did not appear',
      );
      await tester.enterText(find.byType(TextField).last, masterPassword);
      await tester.tap(find.widgetWithText(FilledButton, '确定'));
      await tester.pumpAndSettle();
      await until(
        () => find.text('再次输入主密码').evaluate().isNotEmpty,
        reason: 'master password confirmation did not appear',
      );
      await tester.enterText(find.byType(TextField).last, masterPassword);
      await tester.tap(find.widgetWithText(FilledButton, '确定'));
      await until(
        () => repo.masterPassword != null,
        reason: 'master password was not created through the UI',
      );
      expect(repo.masterPassword, isNotNull);
      await tester.tap(find.widgetWithText(TextButton, '关闭'));
      await until(
        () => find.byType(AlertDialog).evaluate().isEmpty,
        reason: 'settings did not close',
      );

      // Create and persist the direct VNC host through the host editor.
      const name = 'SALP native VNC fixture';
      const address = '127.0.0.1';
      await tester.tap(find.widgetWithText(FilledButton, '新建主机'));
      await tester.pumpAndSettle();
      await tester.enterText(field('名称'), name);
      await tester.tap(find.byType(DropdownButtonFormField<Protocol>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('VNC').last);
      await tester.pumpAndSettle();
      await tester.enterText(field('地址'), address);
      await tester.enterText(field('端口'), '$vncPort');
      await tester.enterText(field('用户名'), 'fixture');
      await tester.enterText(field('密码'), fixturePassword);
      await tester.ensureVisible(find.byKey(const Key('host-editor-save')));
      await tester.tap(find.byKey(const Key('host-editor-save')));
      await until(
        () =>
            repo.hosts.length == 1 &&
            find.byKey(const Key('host-editor-save')).evaluate().isEmpty,
        reason: 'host editor did not close after saving',
      );
      expect(repo.hosts, hasLength(1));
      final stored = repo.hosts.single;
      expect(stored.name, name);
      expect(stored.address, address);
      expect(stored.port, vncPort);
      expect(stored.protocol, Protocol.vnc);
      expect(stored.endpoint, '[$address]:$vncPort');
      expect(
        repo.credentials[stored.id]?.password == fixturePassword,
        true,
        reason: 'fixture credential was not saved',
      );
      expect(tabs(), isEmpty);
      expect(find.text('$name · VNC'), findsNothing);

      // The real plaintext warning must precede the live VNC session.
      await tester.tap(find.byKey(Key('host-card-${stored.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-connect')));
      await tester.pump();
      await until(
        () => find.text('连接未加密的 VNC？').evaluate().isNotEmpty,
        reason: 'plaintext VNC warning did not appear',
      );
      expect(
        find.textContaining('直连 VNC 的画面与键盘输入未加密').evaluate().isNotEmpty,
        true,
      );
      expect(tabs(), isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await until(() {
        final tab = tabWhere((tab) => tab.desktop != null);
        return tab != null;
      }, reason: 'VNC tab did not open after confirmation');
      final vncTab = tabWhere((tab) => tab.desktop != null);
      final vnc = vncTab.desktop as VncSession;
      await until(
        () => vnc.connected || vnc.error != null,
        timeout: const Duration(seconds: 35),
        reason: vnc.error ?? 'VNC did not connect',
      );
      expect(vnc.error, isNull);
      expect(vnc.connected, true);
      expect(vnc.closed, false);
      expect(vnc.locked, false);
      expect(vnc.phase, VncPhase.connected);
      expect(vnc.width, width);
      expect(vnc.height, height);
      expect(vncTab.title, '$name · VNC');
      expect(find.text('$name · VNC'), findsOneWidget);
      expect(find.text('$width×$height'), findsOneWidget);
      expect(find.byType(VncView), findsOneWidget);
      expect(
        identical(tester.widget<VncView>(find.byType(VncView)).session, vnc),
        true,
      );

      await until(() {
        final rawImage = find.descendant(
          of: find.byType(VncView),
          matching: find.byType(RawImage),
        );
        if (rawImage.evaluate().length != 1) return false;
        return tester.widget<RawImage>(rawImage).image != null;
      }, reason: 'VNC RawImage did not receive a decoded frame');
      final rawImage = find.descendant(
        of: find.byType(VncView),
        matching: find.byType(RawImage),
      );
      final rawSize = tester.getSize(rawImage);
      expect(rawSize.width, greaterThan(0));
      expect(rawSize.height, greaterThan(0));
      final decoded = tester.widget<RawImage>(rawImage).image!;
      expect(decoded.width, width);
      expect(decoded.height, height);
      final pixels = await rawImageBytes();
      expect(pixels.length, greaterThanOrEqualTo(width * height * 4));
      final red = (10 * width + 10) * 4;
      final blue = (10 * width + 500) * 4;
      expect(pixels.sublist(red, red + 4), [255, 0, 0, 255]);
      expect(pixels.sublist(blue, blue + 4), [0, 0, 255, 255]);

      // Capture the real Flutter Xvfb window while the VNC desktop is active.
      final screenshot = File('$evidence/vnc-active.png');
      final grabbed = await Process.run('ffmpeg', [
        '-y',
        '-loglevel',
        'error',
        '-f',
        'x11grab',
        '-draw_mouse',
        '0',
        '-video_size',
        '1280x900',
        '-i',
        flutterDisplay!,
        '-frames:v',
        '1',
        screenshot.path,
      ]);
      expect(grabbed.exitCode, 0, reason: '${grabbed.stderr}');
      expect(screenshot.existsSync(), true);
      expect(await screenshot.length(), greaterThan(1000));

      // Real OS pointer and keyboard input must reach the GTK fixture through
      // the product's VncView -> VncSession path.
      final beforeVncInput = gtkEvents().length;
      await clickRawImage();
      await xdotool(['key', '--clearmodifiers', 'F9']);
      await xdotool(['type', '--clearmodifiers', '--delay', '2', 'vnc']);
      await until(
        () {
          final delivered = gtkEvents().skip(beforeVncInput).toList();
          final keys = delivered
              .where((event) => event.containsKey('key'))
              .map((event) => event['key'] as int)
              .toList();
          return delivered.any(
                (event) =>
                    event['button'] == 1 &&
                    (event['x'] as num) >= 0 &&
                    (event['x'] as num) < 320 &&
                    (event['y'] as num) >= 0 &&
                    (event['y'] as num) < height,
              ) &&
              [code('v'), code('n'), code('c')].every(keys.contains) &&
              keys.contains(0xffc6);
        },
        timeout: const Duration(seconds: 15),
        reason: 'GTK did not receive OS input',
      );
      final deliveredInput = gtkEvents().skip(beforeVncInput).toList();
      final pointer = deliveredInput.firstWhere(
        (event) => event['button'] == 1,
      );
      expect(pointer['x'], inInclusiveRange(0, 319));
      expect(pointer['y'], inInclusiveRange(0, height - 1));
      final sentKeys = deliveredInput
          .where((event) => event.containsKey('key'))
          .map((event) => event['key'] as int)
          .toList();
      expect(sentKeys, containsAll([code('v'), code('n'), code('c'), 0xffc6]));

      // A local PTY marker proves tab switching and that VNC did not own every
      // keystroke after the desktop was mounted.
      await tester.tap(find.byKey(const Key('home-tab')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('home-local-terminal')),
      );
      await tester.tap(find.byKey(const Key('home-local-terminal')));
      await until(
        () => find.byType(TerminalView).evaluate().isNotEmpty,
        reason: 'local terminal did not open',
      );
      final localTab = tabWhere((tab) => tab.terminal != null);
      expect(localTab, isNotNull);
      final local = localTab.terminal as TerminalSession;
      await until(
        () => local.connected,
        timeout: const Duration(seconds: 20),
        reason: local.error ?? 'local PTY did not start',
      );
      await writeMarker('local-after-vnc-tab', 'SALP_LOCAL_AFTER_VNC_TAB');

      await tester.tap(find.text('$name · VNC'));
      await tester.pump(const Duration(milliseconds: 250));
      final sameVncTab = tabWhere((tab) => tab.desktop != null);
      expect(sameVncTab, isNotNull);
      expect(identical(sameVncTab.desktop, vnc), true);
      expect(vnc.connected, true);
      expect(vnc.frame, isNotNull);
      expect(find.byType(VncView), findsOneWidget);
      expect(tabWhere((tab) => tab.terminal != null)?.terminal, same(local));
      await until(() {
        final rawImage = find.descendant(
          of: find.byType(VncView),
          matching: find.byType(RawImage),
        );
        if (rawImage.evaluate().length != 1) return false;
        return tester.widget<RawImage>(rawImage).image != null;
      }, reason: 'VNC RawImage did not return after tab switching');
      final eventsBeforeTabSwitchKey = gtkEvents().length;
      await clickRawImage(xFraction: 0.75);
      await xdotool(['key', '--clearmodifiers', 'd']);
      await until(
        () => gtkEvents()
            .skip(eventsBeforeTabSwitchKey)
            .any((event) => event['key'] == code('d')),
        timeout: const Duration(seconds: 15),
        reason: 'VNC key did not reach the GTK fixture after tab switching',
      );

      // Lock the application through its own sidebar action.  The VNC widget
      // must disappear while its connection stays alive.
      final tabsBeforeLock = tabs().length;
      // The lock action lives in the library rail, which is offstage while the
      // session view is visible, so open the library first.
      await tester.tap(find.byKey(const Key('library-tab')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(find.byKey(const Key('library-nav-lock')));
      await tester.tap(find.byKey(const Key('library-nav-lock')));
      await until(
        () => find.text('salp 已锁定').evaluate().isNotEmpty,
        reason: 'application lock screen did not appear',
      );
      expect(find.text('连接保留，解锁后继续工作。'), findsOneWidget);
      expect(find.byType(VncView), findsNothing);
      expect(find.byType(RawImage), findsNothing);
      expect(tabs(), hasLength(tabsBeforeLock));
      expect(vnc.locked, true);
      expect(vnc.connected, true);
      expect(vnc.closed, false);
      expect(
        identical(tabWhere((tab) => tab.desktop != null)?.desktop, vnc),
        true,
      );

      final eventsBeforeLockedAttempts = gtkEvents().length;
      final window = await _salpWindow();
      await xdotool(['windowfocus', window]);
      await xdotool([
        'mousemove',
        '--window',
        window,
        '640',
        '360',
        'click',
        '1',
      ]);
      await xdotool(['key', '--clearmodifiers', 'F9']);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(
        gtkEvents().length,
        eventsBeforeLockedAttempts,
        reason: 'locked VNC leaked pointer or keyboard input',
      );

      // Unlock only through the lock screen, then prove the old F9 attempt was
      // not replayed and a fresh key still works on the same connection.
      final lockField = find.byType(TextField);
      expect(lockField, findsOneWidget);
      await tester.enterText(lockField, masterPassword);
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await until(
        () => find.text('salp 已锁定').evaluate().isEmpty,
        reason: 'lock screen did not close after UI unlock',
      );
      // The lock action was reached from the library rail, so reopen the VNC
      // session before asserting the live connection came back.
      await tester.tap(find.text('$name · VNC'));
      await tester.pump(const Duration(milliseconds: 100));
      await until(
        () => vnc.locked == false && find.byType(VncView).evaluate().isNotEmpty,
        reason: 'VNC did not return after unlock',
      );
      await until(() {
        final rawImage = find.descendant(
          of: find.byType(VncView),
          matching: find.byType(RawImage),
        );
        if (rawImage.evaluate().length != 1) return false;
        return tester.widget<RawImage>(rawImage).image != null;
      }, reason: 'VNC RawImage did not return after unlock');
      expect(vnc.connected, true);
      expect(vnc.closed, false);
      expect(
        gtkEvents()
            .skip(eventsBeforeLockedAttempts)
            .where((event) => event['key'] == 0xffc6),
        isEmpty,
        reason: 'F9 from the locked state was replayed after unlock',
      );

      final eventsBeforeFreshKey = gtkEvents().length;
      await clickRawImage(xFraction: 0.75);
      await xdotool(['key', '--clearmodifiers', 'x']);
      await until(
        () => gtkEvents()
            .skip(eventsBeforeFreshKey)
            .any((event) => event['key'] == code('x')),
        timeout: const Duration(seconds: 15),
        reason: 'fresh key did not reach the GTK fixture after unlock',
      );
      expect(
        gtkEvents()
            .skip(eventsBeforeLockedAttempts)
            .where((event) => event['key'] == 0xffc6),
        isEmpty,
        reason: 'F9 from the locked state was replayed',
      );
      expect(vnc.connected, true);

      // Close only the VNC tab through the tab close button.  Its session must
      // disconnect, while the local PTY remains usable for a second marker.
      final vncTitle = find.text('$name · VNC');
      expect(vncTitle, findsOneWidget);
      final vncRow = find
          .ancestor(of: vncTitle, matching: find.byType(Row))
          .first;
      final vncClose = find.descendant(
        of: vncRow,
        matching: find.byTooltip('关闭会话'),
      );
      expect(vncClose, findsOneWidget);
      await tester.tap(vncClose);
      await until(
        () => tabWhere((tab) => tab.desktop != null) == null,
        reason: 'VNC tab did not close',
      );
      // The model condition above can already be true when `until` first
      // checks it, so it may return without pumping a frame.  Pump once so the
      // widget tree reflects the closed tab before the finders below run.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(vnc.closed, true);
      expect(vnc.connected, false);
      expect(vnc.frame, isNull);
      expect(vnc.phase, VncPhase.closed);
      expect(find.byType(VncView), findsNothing);
      expect(tabWhere((tab) => tab.terminal != null)?.terminal, same(local));
      expect(local.connected, true);
      await until(
        () => find.byType(TerminalView).evaluate().isNotEmpty,
        reason: 'local terminal was not active after VNC close',
      );
      await writeMarker('local-after-vnc-close', 'SALP_LOCAL_AFTER_VNC_CLOSE');
      expect(
        await File('${fixtureRoot.path}/local-after-vnc-tab').readAsString(),
        'SALP_LOCAL_AFTER_VNC_TAB',
      );

      debugPrint(
        'SALP_VNC_UI_ACCEPTANCE_OK direct-vnc=ui plaintext-warning=confirmed '
        'rawimage=pixels os-input=gtk tab-switch=local-pty lock=no-replay '
        'unlock=ui close=disconnect',
      );
      await tester.pumpWidget(const SizedBox());
    },
    skip: fixture == null,
    timeout: const Timeout(Duration(minutes: 6)),
  );
}

String _shellQuote(String value) => "'${value.replaceAll("'", "'\\''")}'";

Future<String> _salpWindow() async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (DateTime.now().isBefore(deadline)) {
    final result = await Process.run('xdotool', [
      'search',
      '--name',
      r'^salp$',
    ]);
    if (result.exitCode == 0) {
      final ids = result.stdout
          .toString()
          .trim()
          .split('\n')
          .where((id) => id.isNotEmpty);
      if (ids.isNotEmpty) return ids.first;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  throw StateError('salp native window was not found by xdotool');
}
