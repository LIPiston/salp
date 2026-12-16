import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/alert_settings.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/server_alerts.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/alerts_center.dart';
import 'package:salp/ui/app_theme.dart';

class TrackedRepository extends Repository {
  TrackedRepository(super.directory, super.key);
  Future<void>? lastWrite;
  @override
  Future<void> update(
    void Function(Repository draft) change, {
    int? authority,
    void Function()? authorize,
  }) => lastWrite = super.update(
    change,
    authority: authority,
    authorize: authorize,
  );
}

Widget app(
  Repository repo, {
  String language = 'en',
  Brightness brightness = Brightness.dark,
}) => MaterialApp(
  theme: salpTheme(brightness: brightness),
  locale: Locale(language),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showAlertsCenter(context, repo),
        child: const Text('Open'),
      ),
    ),
  ),
);

void main() {
  late Directory directory;
  late TrackedRepository repo;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('salp-alerts-ui-');
    repo = TrackedRepository(directory, Uint8List(32));
  });
  tearDown(() async => directory.delete(recursive: true));

  testWidgets(
    'controls validate, save encrypted settings, render deliveries, and clear history',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final host = Host(
        id: 'fixture',
        name: 'Fixture server',
        address: 'localhost',
      );
      repo.hosts.add(host);
      await tester.pumpWidget(app(repo));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('No alerts yet.'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(SwitchListTile, 'Desktop notifications'),
      );
      await tester.tap(find.widgetWithText(SwitchListTile, 'Webhook'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Enter an HTTPS URL without embedded credentials or a fragment.',
        ),
        findsOneWidget,
      );
      expect(repo.alertSettings.desktop, isFalse);
      await tester.enterText(
        find.byKey(const Key('alerts-webhook-url')),
        'https://fixture.invalid/notify?token=local',
      );
      await tester.ensureVisible(
        find.widgetWithText(CheckboxListTile, 'Fixture server'),
      );
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Fixture server'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await repo.lastWrite;
      });
      await tester.pumpAndSettle();
      expect(repo.alertSettings.hostIds, {'fixture'});
      expect(repo.alertSettings.desktop, isTrue);
      expect(repo.alertSettings.webhook, isTrue);
      expect(find.text('Saved'), findsOneWidget);
      await tester.runAsync(() async {
        await ServerAlertService(
          repo,
          desktop: (_, _) async {},
          webhook: (_, _) async {
            throw const SocketException('fixture failure');
          },
        ).notify(host, 'CPU crossed the configured limit');
      });
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('CPU crossed the configured limit'));
      expect(find.text('CPU crossed the configured limit'), findsOneWidget);
      expect(find.text('Desktop notifications: Sent'), findsOneWidget);
      expect(find.text('Webhook: Failed or interrupted'), findsOneWidget);
      await tester.ensureVisible(find.text('Clear history'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Clear history'));
        await repo.lastWrite;
      });
      await tester.pumpAndSettle();
      expect(repo.alertHistory, isEmpty);
      expect(find.text('No alerts yet.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertsCenter), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final width in [390.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'flat dialog handles long text at $width $brightness in Chinese',
        (tester) async {
          tester.view.physicalSize = Size(width, 850);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final longName = List.filled(15, '很长的服务器名称与说明').join();
          repo.hosts.add(
            Host(id: 'fixture', name: longName, address: 'localhost'),
          );
          repo.alertHistory.add(
            AlertRecord(
              id: 'record',
              hostId: 'fixture',
              hostLabel: longName,
              message: List.filled(40, 'CPU 告警内容超过阈值 ').join(),
              time: DateTime.utc(2026),
              desktop: AlertDelivery.failed,
              webhook: AlertDelivery.disabled,
            ),
          );
          await tester.pumpWidget(
            app(repo, language: 'zh', brightness: brightness),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          expect(find.text('服务器告警'), findsOneWidget);
          await tester.ensureVisible(find.text('清空历史'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('关闭'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertsCenter), findsNothing);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets('empty state and stale authority save failure remain usable', (
    tester,
  ) async {
    await tester.pumpWidget(app(repo));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      find.text('Add a server to enable threshold alerts.'),
      findsOneWidget,
    );
    repo.locked = true;
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      try {
        await repo.lastWrite;
      } catch (_) {
        /* rendered by dialog */
      }
    });
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save. Unlock the vault and reopen Alerts.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
