import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/rdp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/vnc_view.dart';
import 'package:salp/ui/workbench.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('WinBoat empty saved password can sign in through the real UI', (
    tester,
  ) async {
    final evidence = Platform.environment['SALP_WINBOAT_EVIDENCE']!;
    final result = await Process.run('docker', ['inspect', 'WinBoat']);
    expect(result.exitCode, 0);
    final container =
        (jsonDecode(result.stdout as String) as List).single as Map;
    final env = <String, String>{};
    for (final item in container['Config']['Env'] as List) {
      final value = item as String, split = value.indexOf('=');
      env[value.substring(0, split)] = value.substring(split + 1);
    }
    final port = int.parse(
      container['NetworkSettings']['Ports']['3389/tcp'][0]['HostPort']
          as String,
    );
    final folder = await Directory.systemTemp.createTemp('salp-winboat-ui-');
    final repo = Repository(folder, Uint8List(32));
    repo.appearance.value = const AppearanceSettings(language: 'zh');
    final host = Host(
      id: 'winboat',
      name: 'WinBoat',
      address: '127.0.0.1',
      port: port,
      username: env['USERNAME']!,
      protocol: Protocol.rdp,
    );
    repo.hosts.add(host);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await folder.delete(recursive: true);
    });

    Future<void> until(bool Function() condition, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 35));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(condition(), true, reason: reason);
    }

    Future<void> capture(String name) async {
      final shot = await Process.run('ffmpeg', [
        '-y',
        '-loglevel',
        'error',
        '-f',
        'x11grab',
        '-video_size',
        '1440x1000',
        '-i',
        Platform.environment['DISPLAY']!,
        '-frames:v',
        '1',
        '$evidence/$name.png',
      ]);
      expect(shot.exitCode, 0);
    }

    await tester.pumpWidget(SalpRepositoryApp(repository: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('host-inspect-${host.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('host-detail-connect')));
    await until(
      () => find.text('RDP 登录').evaluate().isNotEmpty,
      'Missing password dialog',
    );
    await capture('password-prompt');
    final passwordField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == '密码',
    );
    expect(tester.widget<TextField>(passwordField).obscureText, true);
    await tester.enterText(passwordField, env['PASSWORD']!);
    await tester.tap(find.widgetWithText(FilledButton, '继续'));
    await until(
      () => find.text('核对 RDP 证书').evaluate().isNotEmpty,
      'Missing certificate dialog',
    );
    final dialogText = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data ?? '')
        .join('\n')
        .toLowerCase();
    expect(
      dialogText,
      contains(
        '46:16:28:e5:3e:ee:9e:c9:5a:2c:16:fa:4c:26:01:e3:29:72:fb:2e:15:16:ef:ed:f8:c7:6c:a1:1c:d9:ff:d7',
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    final image = find.descendant(
      of: find.byType(VncView),
      matching: find.byType(RawImage),
    );
    await until(
      () =>
          image.evaluate().length == 1 &&
          tester.widget<RawImage>(image).image != null,
      'No rendered Windows frame',
    );
    final dynamic workbench = tester.state(find.byType(Workbench));
    final tabs = workbench.tabs as List<dynamic>;
    final rdp =
        tabs.singleWhere((dynamic tab) => tab.desktop != null).desktop
            as RdpSession;
    expect(rdp.connected, true, reason: rdp.error);
    expect(rdp.width, 1280);
    expect(rdp.height, 720);
    expect(find.text('1280×720'), findsOneWidget);
    expect(repo.credentials, isEmpty);
    // Let the real Windows shell finish its welcome animation for the capture.
    await tester.pump(const Duration(seconds: 12));
    await capture('desktop');
    // ignore: avoid_print
    print(
      'SALP_WINBOAT_UI_OK password=prompted certificate=matched rendered=1280x720 persisted=false',
    );
    await rdp.close();
  }, skip: Platform.environment['SALP_TEST_WINBOAT'] != '1');
}
