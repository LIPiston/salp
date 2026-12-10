import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/rdp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';

// Explicit opt-in: uses the local WinBoat's credentials in memory only.
void main() {
  final enabled = Platform.environment['SALP_TEST_WINBOAT'] == '1';
  late int port;
  late String username, password;
  late Directory folder;
  late Repository repo;
  RdpSession? session;
  var certificates = 0;
  const fingerprint =
      '46:16:28:e5:3e:ee:9e:c9:5a:2c:16:fa:4c:26:01:e3:29:72:fb:2e:15:16:ef:ed:f8:c7:6c:a1:1c:d9:ff:d7';

  Future<void> settled() async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (session!.frame == null &&
        session!.error == null &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  RdpSession create({bool accept = true, int? serverPort}) => RdpSession(
    Host(
      id: 'winboat',
      name: 'WinBoat',
      address: '127.0.0.1',
      port: serverPort ?? port,
      username: username,
      protocol: Protocol.rdp,
    ),
    verifyCertificate: (details) async {
      certificates++;
      expect(details.split('\n').last.toLowerCase(), fingerprint);
      return accept;
    },
  );

  group(
    'real WinBoat NLA',
    () {
      setUpAll(() async {
        final result = await Process.run('docker', ['inspect', 'WinBoat']);
        if (result.exitCode != 0) throw StateError('WinBoat is unavailable');
        final container =
            (jsonDecode(result.stdout as String) as List).single as Map;
        final env = <String, String>{};
        for (final item in container['Config']['Env'] as List) {
          final value = item as String, split = value.indexOf('=');
          env[value.substring(0, split)] = value.substring(split + 1);
        }
        username = env['USERNAME']!;
        password = env['PASSWORD']!;
        port = int.parse(
          container['NetworkSettings']['Ports']['3389/tcp'][0]['HostPort']
              as String,
        );
      });
      setUp(() async {
        folder = await Directory.systemTemp.createTemp('salp-winboat-test-');
        repo = Repository(folder, Uint8List(32));
        certificates = 0;
      });
      tearDown(() async {
        await session?.close();
        session = null;
        LocaleController.synchronize('zh');
        await folder.delete(recursive: true);
      });

      test(
        'unsaved password prompt connects, produces a frame, and reconnects',
        () async {
          for (var attempt = 0; attempt < 2; attempt++) {
            session = create();
            var prompts = 0;
            await session!.open(repo, (_, _, _, _) async => false, (
              request,
            ) async {
              prompts++;
              expect(request.prompts.single.echo, false);
              return [password];
            });
            await settled();
            expect(prompts, 1);
            expect(session!.connected, true, reason: session!.error);
            expect(session!.frame?.length, 1280 * 720 * 4);
            session!.pointer(40, 40, 0);
            // Release-only events avoid modifying the user's Windows desktop.
            session!.key(0xffe3, false);
            expect(repo.credentials, isEmpty);
            await session!.close();
          }
          expect(certificates, 2);
        },
      );

      test(
        'unavailable mapped port reports connection failure before sign-in',
        () async {
          final reservation = await ServerSocket.bind('127.0.0.1', 0);
          final stalePort = reservation.port;
          await reservation.close();
          repo.credentials['winboat'] = Credential(password: password);
          session = create(serverPort: stalePort);
          await session!.open(
            repo,
            (_, _, _, _) async => false,
            (_) async => null,
          );
          await settled();
          expect(session!.connected, false);
          expect(session!.frame, isNull);
          expect(certificates, 0);
          expect(session!.error, contains('映射端口'));
          expect(session!.error, contains('0x00020006'));
          expect(session!.error, isNot(contains('NLA')));
        },
      );

      test(
        'wrong saved password reports NLA login failure with full code',
        () async {
          repo.credentials['winboat'] = const Credential(
            password: 'salp-deliberately-wrong-password',
          );
          session = create();
          await session!.open(
            repo,
            (_, _, _, _) async => false,
            (_) async => fail('Saved credentials should not prompt'),
          );
          await settled();
          expect(session!.connected, false);
          expect(session!.error, contains('NLA'));
          expect(session!.error, contains('ERRCONNECT_LOGON_FAILURE'));
          expect(session!.error, contains('0x00020014'));
          LocaleController.synchronize('en');
          expect(session!.error, contains('login failed'));
        },
      );

      test(
        'rejecting certificate reports certificate refusal, not login failure',
        () async {
          repo.credentials['winboat'] = Credential(password: password);
          session = create(accept: false);
          await session!.open(
            repo,
            (_, _, _, _) async => false,
            (_) async => null,
          );
          await settled();
          expect(session!.connected, false);
          expect(session!.frame, isNull);
          expect(certificates, 1);
          expect(session!.error, contains('证书'));
          expect(session!.error, contains('0x00020008'));
          expect(session!.error, isNot(contains('NLA')));
        },
      );
    },
    skip: enabled
        ? false
        : 'Set SALP_TEST_WINBOAT=1 with the bug-report WinBoat running',
  );
}
