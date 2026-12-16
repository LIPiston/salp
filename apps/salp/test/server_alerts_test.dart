import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/alert_settings.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/server_alerts.dart';
import 'package:salp/ui/alerts_center.dart';

void main() {
  late Directory directory;
  late Repository repo;
  late Host host;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('salp-alerts-');
    repo = Repository(directory, Uint8List(32));
    host = Host(id: 'fixture', name: 'Local fixture', address: 'localhost');
    repo.hosts.add(host);
  });
  tearDown(() async => directory.delete(recursive: true));

  Future<void> enable({
    bool desktop = true,
    bool webhook = true,
    int cooldown = 300,
  }) => repo.update(
    (draft) => draft.alertSettings = AlertSettings(
      hostIds: {host.id},
      desktop: desktop,
      webhook: webhook,
      webhookUrl: 'https://fixture.invalid/notify?token=secret-fixture',
      cooldownSeconds: cooldown,
    ),
  );

  test(
    'public hook defaults to opt out; disabled and removed hosts never send',
    () async {
      await notifyServerAlert(repo, host, 'CPU 95%');
      var calls = 0;
      final service = ServerAlertService(
        repo,
        desktop: (_, _) async => calls++,
        webhook: (_, _) async => calls++,
      );
      await service.notify(host, 'CPU 95%');
      await enable();
      await service.notify(
        Host(id: 'other', name: '', address: 'localhost'),
        'CPU 95%',
      );
      repo.hosts.clear();
      await service.notify(host, 'CPU 95%');
      expect(calls, 0);
      expect(repo.alertHistory, isEmpty);
    },
  );

  test('channels are independent; failure is recorded without leaking transport secrets', () async {
    await enable();
    Map<String, Object>? payload;
    final service = ServerAlertService(
      repo,
      desktop: (title, message) async {
        expect(title, 'Local fixture');
        expect(message, 'CPU 95%');
        expect(repo.alertHistory.single.desktop, AlertDelivery.pending);
        throw StateError('secret-fixture');
      },
      webhook: (uri, data) async {
        expect(uri.scheme, 'https');
        payload = data;
      },
      now: () => DateTime.utc(2026, 12, 16),
    );
    await service.notify(host, 'CPU 95%');
    expect(payload, {
      'event': 'server.threshold',
      'hostId': 'fixture',
      'host': 'Local fixture',
      'message': 'CPU 95%',
      'timestamp': '2026-12-16T00:00:00.000Z',
    });
    expect(repo.alertHistory.single.desktop, AlertDelivery.failed);
    expect(repo.alertHistory.single.webhook, AlertDelivery.sent);
    expect(
      jsonEncode(repo.alertHistory.map((e) => e.toJson()).toList()),
      isNot(contains('secret-fixture')),
    );
  });

  test(
    'encrypted settings and history reload locally and stay out of sync',
    () async {
      final syncBefore = jsonEncode(repo.syncEntries());
      await enable();
      final service = ServerAlertService(
        repo,
        desktop: (_, _) async {},
        webhook: (_, _) async {},
      );
      await service.notify(host, 'private alert fixture');
      expect(jsonEncode(repo.syncEntries()), syncBefore);
      final raw = utf8.decode(
        await File('${directory.path}/vault.salp').readAsBytes(),
        allowMalformed: true,
      );
      expect(raw, isNot(contains('secret-fixture')));
      expect(raw, isNot(contains('private alert fixture')));
      final reopened = Repository(directory, repo.key);
      await reopened.load();
      expect(reopened.alertSettings.hostIds, {'fixture'});
      expect(reopened.alertSettings.webhookUrl, contains('secret-fixture'));
      expect(reopened.alertHistory.single.message, 'private alert fixture');
      expect(reopened.alertHistory.single.webhook, AlertDelivery.sent);
    },
  );

  test(
    'concurrent alerts serialize, cooldown expires, channels can be disabled',
    () async {
      await enable(webhook: false, cooldown: 60);
      var now = DateTime.utc(2026);
      var calls = 0;
      final service = ServerAlertService(
        repo,
        now: () => now,
        desktop: (_, _) async {
          calls++;
        },
        webhook: (_, _) async => fail('Webhook is disabled'),
      );
      await Future.wait([
        service.notify(host, 'CPU'),
        service.notify(host, 'Memory'),
      ]);
      expect(calls, 1);
      expect(repo.alertHistory.single.webhook, AlertDelivery.disabled);
      now = now.add(const Duration(seconds: 60));
      await service.notify(host, 'Memory');
      expect(calls, 2);
      expect(repo.alertHistory.length, 2);
      await enable(desktop: false, webhook: false);
      await service.notify(host, 'CPU');
      expect(calls, 2);
    },
  );

  test('lock prevents queued delivery and stops remaining channel after an in-flight send', () async {
    await enable();
    final started = Completer<void>();
    final finish = Completer<void>();
    var calls = 0;
    final service = ServerAlertService(
      repo,
      desktop: (_, _) async {
        calls++;
        started.complete();
        await finish.future;
      },
      webhook: (_, _) async => fail('Must not send after lock'),
    );
    final first = service.notify(host, 'CPU');
    final second = service.notify(host, 'Memory');
    await started.future;
    repo.locked = true;
    finish.complete();
    await Future.wait([first, second]);
    expect(calls, 1);
    final reopened = Repository(directory, repo.key);
    await reopened.load();
    expect(reopened.alertHistory.single.desktop, AlertDelivery.failed);
    expect(reopened.alertHistory.single.webhook, AlertDelivery.failed);
  });

  test(
    'invalid URLs fail locally; empty messages do not send; history is bounded',
    () async {
      for (final url in [
        'http://fixture.invalid',
        'https://user:pass@fixture.invalid',
        'https://fixture.invalid/#token',
        'garbage',
      ]) {
        expect(AlertSettings.webhookUri(url), isNull);
      }
      await enable(desktop: false, cooldown: 0);
      repo.alertSettings = AlertSettings(
        hostIds: {host.id},
        webhook: true,
        webhookUrl: 'http://fixture.invalid',
      );
      final service = ServerAlertService(
        repo,
        webhook: (_, _) async => fail('Invalid URL must not reach transport'),
      );
      await service.notify(host, '   ');
      expect(repo.alertHistory, isEmpty);
      await repo.update((draft) {
        for (var i = 0; i < 100; i++) {
          draft.alertHistory.add(
            AlertRecord(
              id: '$i',
              hostId: host.id,
              hostLabel: host.label,
              message: 'old',
              time: DateTime.utc(2000),
              desktop: AlertDelivery.sent,
              webhook: AlertDelivery.disabled,
            ),
          );
        }
      });
      await service.notify(host, 'latest');
      expect(repo.alertHistory.length, 100);
      expect(repo.alertHistory.first.message, 'latest');
      expect(repo.alertHistory.first.webhook, AlertDelivery.failed);
      expect(repo.alertHistory.last.id, '98');
    },
  );

  test('vault commit failure prevents external delivery and service queue recovers', () async {
    await enable(webhook: false, cooldown: 0);
    var calls = 0;
    final service = ServerAlertService(
      repo,
      desktop: (_, _) async {
        calls++;
      },
    );
    final vault = File('${directory.path}/vault.salp');
    final bytes = await vault.readAsBytes();
    await vault.delete();
    final blocker = await Directory(vault.path).create();
    await expectLater(
      service.notify(host, 'CPU'),
      throwsA(isA<FileSystemException>()),
    );
    expect(calls, 0);
    expect(repo.alertHistory, isEmpty);
    await blocker.delete();
    await vault.writeAsBytes(bytes);
    await service.notify(host, 'CPU');
    expect(calls, 1);
  });
}
