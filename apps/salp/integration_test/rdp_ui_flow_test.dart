import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/rdp.dart';
import 'package:salp/core/vnc.dart';
import 'package:salp/main.dart' as app;
import 'package:salp/ui/vnc_view.dart';
import 'package:salp/ui/workbench.dart';

/// Run with tool/verify_rdp_ui.py.  The wrapper owns the private FreeRDP
/// sample server, its loopback proxy, the Flutter Xvfb display, the isolated
/// HOME/SALP_DATA_DIR/XDG/keyring tree and the evidence directory.  The test
/// never starts a server or talks to RdpSession directly: every action goes
/// through the real host editor, host list, certificate dialog, VncView and
/// xdotool.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized()
          .shouldPropagateDevicePointerEvents =
      true;
  final fixture = Platform.environment['SALP_RDP_FIXTURE'];
  testWidgets(
    'native Linux RDP UI prompts per connection, renders the real frame, carries OS input and holds lock boundaries',
    (tester) async {
      expect(
        fixture,
        isNotNull,
        reason:
            'run tool/verify_rdp_ui.py; never point this test at a real host',
      );
      final fixtureRoot = Directory(fixture!);
      expect(fixtureRoot.existsSync(), true);
      final publicFile = File('${fixtureRoot.path}/public.json');
      expect(publicFile.existsSync(), true);
      final config =
          jsonDecode(await publicFile.readAsString()) as Map<String, dynamic>;
      final host = config['host'] as String;
      final port = config['port'] as int;
      final certSha = config['cert_sha256'] as String;
      final user = config['user'] as String;
      final fixturePassword = config['password'] as String;
      final width = config['width'] as int;
      final height = config['height'] as int;
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      final dataDir = Platform.environment['SALP_DATA_DIR'];
      final home = Platform.environment['HOME'];
      final flutterDisplay = Platform.environment['DISPLAY'];

      // (1) The wrapper must have created a private tree; nothing may leak
      // into the real user's HOME, XDG directories, TMPDIR or SSH agent.
      expect(evidence, isNotNull, reason: 'the wrapper must own evidence');
      expect(Platform.environment['SALP_RDP_PORT'], '$port');
      expect(Platform.environment['SALP_RDP_CERT_SHA256'], certSha);
      expect(Platform.environment['SALP_TOOLCHAIN'], isNotNull);
      expect(config['evidence'], evidence);
      expect(dataDir, '${fixtureRoot.path}/vault');
      expect(home, '${fixtureRoot.path}/home');
      expect(
        Platform.environment['XDG_RUNTIME_DIR'],
        '${fixtureRoot.path}/runtime',
      );
      expect(
        Platform.environment['XDG_DATA_HOME'],
        '${fixtureRoot.path}/xdg-data',
      );
      expect(
        Platform.environment['XDG_CONFIG_HOME'],
        '${fixtureRoot.path}/xdg-config',
      );
      expect(
        Platform.environment['XDG_CACHE_HOME'],
        '${fixtureRoot.path}/xdg-cache',
      );
      expect(Platform.environment['TMPDIR'], '${fixtureRoot.path}/tmp');
      expect(Platform.environment['SSH_AUTH_SOCK'], isNull);
      expect(dataDir, isNot(startsWith('$home/')));
      expect(fixtureRoot.path, isNot(startsWith('$home/')));
      expect(flutterDisplay, isNotNull);
      expect(port, inInclusiveRange(1, 65535));
      expect(certSha, matches(RegExp(r'^[0-9a-f]{64}$')));
      // The wrapper records the framebuffer its --check probe really
      // negotiated; a stale plan value must not be used.
      expect(width, 1280, reason: 'unexpected negotiated frame width');
      expect(height, 720, reason: 'unexpected negotiated frame height');
      expect(config['server_log'], '${fixtureRoot.path}/server.log');
      final serverLog = File(config['server_log'] as String);
      expect(serverLog.existsSync(), true);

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
      dynamic workbenchState() => tester.state(find.byType(Workbench));
      List<dynamic> tabs() => workbenchState().tabs as List<dynamic>;

      dynamic tabWhere(bool Function(dynamic tab) test) {
        for (final tab in tabs()) {
          if (test(tab)) return tab;
        }
        return null;
      }

      Finder rawImage() => find.descendant(
        of: find.byType(VncView),
        matching: find.byType(RawImage),
      );

      Future<void> xdotool(List<String> arguments) async {
        final result = await Process.run('xdotool', arguments);
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }

      Future<void> clickRawImage(Offset point) async {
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

      String appendedLog(int offset) {
        final length = serverLog.lengthSync();
        if (length <= offset) return '';
        final reader = serverLog.openSync();
        try {
          reader.setPositionSync(offset);
          return utf8.decode(
            reader.readSync(length - offset),
            allowMalformed: true,
          );
        } finally {
          reader.closeSync();
        }
      }

      List<String> appendedLines(int offset) =>
          appendedLog(offset)
              .split('\n')
              .where((line) => line.trim().isNotEmpty)
              .toList();

      bool isInputLine(String line) {
        final value = line.toLowerCase();
        return value.contains('tf_peer_mouse_event') ||
            value.contains('tf_peer_extended_mouse_event') ||
            value.contains('tf_peer_rel_mouse_event') ||
            value.contains('tf_peer_keyboard_event') ||
            value.contains('tf_peer_unicode_keyboard_event');
      }

      int? inputFlags(String line) {
        final match = RegExp(r'flags:\s*0x([0-9a-fA-F]+)').firstMatch(line);
        return match == null ? null : int.parse(match.group(1)!, radix: 16);
      }

      String certificateDetails() {
        final dialog = find.ancestor(
          of: find.text('核对 RDP 证书'),
          matching: find.byType(AlertDialog),
        );
        expect(dialog, findsOneWidget);
        final texts = tester
            .widgetList<Text>(
              find.descendant(of: dialog, matching: find.byType(Text)),
            )
            .map((text) => text.data ?? '');
        final details = texts.firstWhere(
          (text) => text.contains('系统无法自动信任此证书'),
          orElse: () => '',
        );
        expect(details, isNotEmpty, reason: 'certificate details were empty');
        return details;
      }

      String normalizedCertificate(String details) =>
          details.replaceAll(RegExp(r'[\s:]'), '').toLowerCase();

      app.main();
      await until(
        () => find.byKey(const Key('host-overview')).evaluate().isNotEmpty,
        reason: 'home screen did not appear',
      );
      final repo = tester.widget<Workbench>(find.byType(Workbench)).repository;
      expect(repo.masterPassword, isNull);
      expect(repo.hosts, isEmpty);
      expect(tabs(), isEmpty);

      // (2) Create the application master password and persist a real RDP host
      // through the settings and host editor UIs only.
      const masterPassword = 'salp-rdp-fixture-master-password';
      await tester.ensureVisible(find.byKey(const Key('settings-open-button')));
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-security')));
      await tester.pumpAndSettle();
      await until(
        () => find.text('设置主密码').evaluate().isNotEmpty,
        reason: 'settings dialog did not open',
      );
      await tester.tap(find.text('设置主密码'));
      await until(
        () => find.text('设置主密码（至少 8 字符）').evaluate().isNotEmpty,
        reason: 'master password prompt did not appear',
      );
      await tester.enterText(
        find.descendant(
          of: find.ancestor(
            of: find.text('设置主密码（至少 8 字符）'),
            matching: find.byType(AlertDialog),
          ),
          matching: find.byType(TextField),
        ),
        masterPassword,
      );
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('设置主密码（至少 8 字符）'),
            matching: find.byType(AlertDialog),
          ),
          matching: find.widgetWithText(FilledButton, '确定'),
        ),
      );
      await until(
        () => find.text('再次输入主密码').evaluate().isNotEmpty,
        reason: 'master password confirmation did not appear',
      );
      await tester.enterText(
        find.descendant(
          of: find.ancestor(
            of: find.text('再次输入主密码'),
            matching: find.byType(AlertDialog),
          ),
          matching: find.byType(TextField),
        ),
        masterPassword,
      );
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('再次输入主密码'),
            matching: find.byType(AlertDialog),
          ),
          matching: find.widgetWithText(FilledButton, '确定'),
        ),
      );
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

      const name = 'SALP native RDP fixture';
      await tester.tap(find.widgetWithText(FilledButton, '新建主机'));
      await until(
        () => find.byKey(const Key('host-editor-save')).evaluate().isNotEmpty,
        reason: 'host editor did not open',
      );
      await tester.enterText(field('名称'), name);
      await tester.tap(find.byType(DropdownButtonFormField<Protocol>));
      await until(
        () => find.text('RDP').evaluate().isNotEmpty,
        reason: 'protocol menu did not open',
      );
      await tester.tap(find.text('RDP').last);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.enterText(field('地址'), host);
      await tester.enterText(field('端口'), '$port');
      await tester.enterText(field('用户名'), user);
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
      expect(stored.address, host);
      expect(stored.port, port);
      expect(stored.protocol, Protocol.rdp);
      expect(stored.endpoint, '[$host]:$port');
      expect(
        repo.credentials[stored.id]?.password == fixturePassword,
        true,
        reason: 'fixture credential was not saved through the host editor',
      );
      expect(tabs(), isEmpty);

      // (3) The first connection must show a cancellable certificate prompt.
      await tester.tap(find.byKey(Key('host-card-${stored.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-connect')));
      await until(
        () => find.text('核对 RDP 证书').evaluate().isNotEmpty,
        timeout: const Duration(seconds: 15),
        reason: 'RDP certificate prompt did not appear',
      );
      final pendingTab = tabWhere((tab) => tab.desktop != null);
      expect(pendingTab, isNotNull);
      final pending = pendingTab.desktop as RdpSession;
      expect(pending.frame, isNull);
      expect(find.byType(RawImage), findsNothing);
      final firstDetails = certificateDetails();
      final firstNormalized = normalizedCertificate(firstDetails);
      expect(firstNormalized, contains(certSha));
      expect(firstNormalized, contains('salp-fixture.invalid'));
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await until(
        () => pending.phase == VncPhase.failed && pending.error != null,
        timeout: const Duration(seconds: 20),
        reason: 'cancelled RDP certificate did not fail the session',
      );
      expect(find.byType(RawImage), findsNothing);
      expect(pending.frame, isNull);
      expect(pending.connected, false);
      expect(pending.error, isNotEmpty);

      final failedTitle = find.text('$name · RDP');
      expect(failedTitle, findsOneWidget);
      final failedRow = find
          .ancestor(of: failedTitle, matching: find.byType(Row))
          .first;
      final failedClose = find.descendant(
        of: failedRow,
        matching: find.byTooltip('关闭会话'),
      );
      expect(failedClose, findsOneWidget);
      await tester.tap(failedClose);
      await until(
        () => tabWhere((tab) => tab.desktop != null) == null,
        reason: 'failed RDP tab did not close',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(VncView), findsNothing);
      expect(find.text('$name · RDP'), findsNothing);

      // (4) The same host must prompt again: no certificate is remembered.
      await tester.tap(find.byKey(Key('host-card-${stored.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-detail-connect')));
      await until(
        () => find.text('核对 RDP 证书').evaluate().isNotEmpty,
        timeout: const Duration(seconds: 15),
        reason: 'the certificate prompt was not shown on the second connection',
      );
      final secondNormalized = normalizedCertificate(certificateDetails());
      expect(secondNormalized, contains(certSha));
      expect(secondNormalized, contains('salp-fixture.invalid'));
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await until(
        () {
          final tab = tabWhere((candidate) => candidate.desktop != null);
          if (tab == null) return false;
          final session = tab.desktop as RdpSession;
          return session.phase == VncPhase.connected && session.connected;
        },
        timeout: const Duration(seconds: 15),
        reason: 'RDP did not connect',
      );
      final liveTab = tabWhere((tab) => tab.desktop != null);
      expect(liveTab, isNotNull);
      final rdp = liveTab.desktop as RdpSession;
      expect(rdp.error, isNull);
      expect(rdp.closed, false);
      expect(rdp.locked, false);
      expect(find.text('$name · RDP'), findsOneWidget);
      expect(find.byType(VncView), findsOneWidget);
      expect(
        identical(tester.widget<VncView>(find.byType(VncView)).session, rdp),
        true,
      );

      await until(() {
        final image = rawImage();
        if (image.evaluate().length != 1) return false;
        return tester.widget<RawImage>(image).image != null;
      }, reason: 'RDP RawImage did not receive a decoded frame');
      expect(rdp.width, width);
      expect(rdp.height, height);
      expect(find.text('$width×$height'), findsOneWidget);
      final source = tester.widget<RawImage>(rawImage()).image!;
      final decoded = source.clone();
      addTearDown(decoded.dispose);
      final imageFinder = rawImage();
      final rawSize = tester.getSize(imageFinder);
      expect(rawSize.width, greaterThan(0));
      expect(rawSize.height, greaterThan(0));
      expect(decoded.width, width);
      expect(decoded.height, height);
      final pixels = await tester.runAsync(() async {
        final data = await decoded.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(data, isNotNull);
        return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      });
      expect(pixels, isNotNull);
      final pixelBytes = pixels!;
      expect(pixelBytes.length, width * height * 4);
      // The FreeRDP sample server paints a known solid grey background
      // (test_peer_draw_background), so this fixture-specific check is not a
      // generic desktop pixel assertion.
      const grey = [160, 160, 160, 255];
      for (final (x, y) in [
        (0, 0),
        (width - 1, 0),
        (0, height - 1),
        (width - 1, height - 1),
        (width ~/ 2, height ~/ 2),
      ]) {
        final offset = (y * width + x) * 4;
        expect(
          pixelBytes.sublist(offset, offset + 4),
          grey,
          reason: 'FreeRDP sample background at ($x,$y)',
        );
      }
      final png = await tester.runAsync(
        () => decoded.toByteData(format: ui.ImageByteFormat.png),
      );
      expect(png, isNotNull);
      final frameFile = File('$evidence/rdp-frame.png');
      await frameFile.writeAsBytes(
        png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
      expect(await frameFile.length(), greaterThan(1000));

      // (5) Real OS input must travel VncView -> RdpSession -> native bridge
      // and be visible in the sample server's DEBUG log.
      final window = await _salpWindow();
      final imageBounds = tester.getRect(rawImage());
      final inputOffset = serverLog.lengthSync();
      await clickRawImage(imageBounds.center);
      await xdotool(['key', '--clearmodifiers', 'ctrl+c']);
      await tester.pump(const Duration(milliseconds: 250));
      await until(
        () {
          final lines = appendedLines(inputOffset);
          final keyboard = lines.any(
            (line) =>
                line.toLowerCase().contains('tf_peer_keyboard_event') &&
                line.toLowerCase().contains('code:0x002e'),
          );
          if (!keyboard) return false;
          final mouse = lines
              .where(
                (line) =>
                    line.toLowerCase().contains('tf_peer_mouse_event') &&
                    line.toLowerCase().contains('pos:'),
              )
              .toList();
          if (mouse.isEmpty) return false;
          return mouse.any((line) {
            final flags = inputFlags(line);
            return flags != null && (flags & 0x1000) != 0;
          });
        },
        timeout: const Duration(seconds: 15),
        reason: 'the RDP server log did not receive OS input',
      );
      final delivered = appendedLines(inputOffset);
      final keyboardLine = delivered.firstWhere(
        (line) =>
            line.toLowerCase().contains('tf_peer_keyboard_event') &&
            line.toLowerCase().contains('code:0x002e'),
      );
      final mouseLines = delivered
          .where(
            (line) =>
                line.toLowerCase().contains('tf_peer_mouse_event') &&
                line.toLowerCase().contains('pos:'),
          )
          .toList();
      final buttonLine = mouseLines.firstWhere((line) {
        final flags = inputFlags(line);
        return flags != null && (flags & 0x1000) != 0;
      });
      debugPrint('SALP_RDP_INPUT keyboard=${keyboardLine.trim()}');
      debugPrint('SALP_RDP_INPUT pointer=${mouseLines.first.trim()}');
      debugPrint('SALP_RDP_INPUT button=${buttonLine.trim()}');

      // (6) Locking must hide the view, keep the connection, and suppress new
      // OS input.  The locked F9 attempt must not replay after unlocking.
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
      expect(rdp.locked, true);
      expect(rdp.connected, true);
      expect(rdp.closed, false);

      final lockedOffset = serverLog.lengthSync();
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
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await tester.pump();
      final leaked = appendedLines(lockedOffset).where(isInputLine).toList();
      expect(
        leaked,
        isEmpty,
        reason: 'locked RDP leaked pointer or keyboard input',
      );

      final lockField = find.byType(TextField);
      expect(lockField, findsOneWidget);
      await tester.enterText(lockField, masterPassword);
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await until(
        () => find.text('salp 已锁定').evaluate().isEmpty,
        reason: 'lock screen did not close after UI unlock',
      );
      // The lock action was reached from the library rail, so reopen the RDP
      // session before asserting the live connection came back.
      await tester.tap(find.text('$name · RDP'));
      await tester.pump(const Duration(milliseconds: 100));
      await until(
        () => rdp.locked == false && find.byType(VncView).evaluate().isNotEmpty,
        reason: 'RDP did not return after unlock',
      );
      await until(() {
        final image = rawImage();
        if (image.evaluate().length != 1) return false;
        return tester.widget<RawImage>(image).image != null;
      }, reason: 'RDP RawImage did not return after unlock');
      expect(rdp.connected, true);
      expect(rdp.closed, false);
      final replayed = appendedLines(lockedOffset).where((line) {
        final value = line.toLowerCase();
        return value.contains('tf_peer_keyboard_event') &&
            value.contains('code:0x0043');
      }).toList();
      expect(
        replayed,
        isEmpty,
        reason: 'F9 from the locked state was replayed after unlock',
      );

      final freshBounds = tester.getRect(rawImage());
      await clickRawImage(freshBounds.center);
      final freshOffset = serverLog.lengthSync();
      await xdotool(['key', '--clearmodifiers', 'ctrl+c']);
      await until(
        () => appendedLines(freshOffset).any(
          (line) =>
              line.toLowerCase().contains('tf_peer_keyboard_event') &&
              line.toLowerCase().contains('code:0x002e'),
        ),
        timeout: const Duration(seconds: 15),
        reason: 'fresh Ctrl-C did not reach the RDP server after unlock',
      );
      expect(
        appendedLines(lockedOffset).where(
          (line) =>
              line.toLowerCase().contains('tf_peer_keyboard_event') &&
              line.toLowerCase().contains('code:0x0043'),
        ),
        isEmpty,
        reason: 'F9 was replayed after the fresh connection input',
      );

      // (7) A local PTY must survive closing only the RDP tab.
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
      await writeMarker('local-after-rdp-tab', 'SALP_LOCAL_AFTER_RDP_TAB');

      await tester.tap(find.text('$name · RDP'));
      await tester.pump(const Duration(milliseconds: 250));
      final sameTab = tabWhere((tab) => tab.desktop != null);
      expect(sameTab, isNotNull);
      expect(identical(sameTab.desktop, rdp), true);
      expect(rdp.connected, true);
      expect(rdp.frame, isNotNull);
      await until(() {
        final image = rawImage();
        if (image.evaluate().length != 1) return false;
        return tester.widget<RawImage>(image).image != null;
      }, reason: 'RDP RawImage did not return after tab switching');

      final rdpTitle = find.text('$name · RDP');
      expect(rdpTitle, findsOneWidget);
      final rdpRow = find
          .ancestor(of: rdpTitle, matching: find.byType(Row))
          .first;
      final rdpClose = find.descendant(
        of: rdpRow,
        matching: find.byTooltip('关闭会话'),
      );
      expect(rdpClose, findsOneWidget);
      await tester.tap(rdpClose);
      await until(
        () => tabWhere((tab) => tab.desktop != null) == null,
        reason: 'RDP tab did not close',
      );
      // The model condition can already be true when `until` first checks it,
      // so pump once to make the widget tree reflect the closed tab.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(rdp.closed, true);
      expect(rdp.connected, false);
      expect(rdp.frame, isNull);
      expect(rdp.phase, VncPhase.closed);
      expect(find.byType(VncView), findsNothing);
      expect(tabWhere((tab) => tab.terminal != null)?.terminal, same(local));
      expect(local.connected, true);
      await until(
        () => find.byType(TerminalView).evaluate().isNotEmpty,
        reason: 'local terminal was not active after RDP close',
      );
      await writeMarker('local-after-rdp-close', 'SALP_LOCAL_AFTER_RDP_CLOSE');
      expect(
        await File('${fixtureRoot.path}/local-after-rdp-tab').readAsString(),
        'SALP_LOCAL_AFTER_RDP_TAB',
      );

      // (8) Exactly this marker is printed once on success.
      debugPrint(
        'SALP_RDP_UI_ACCEPTANCE_OK cert=per-connection '
        'frame=${width}x$height os-input=server-log lock=no-replay '
        'close=isolated',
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
