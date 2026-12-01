import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/known_hosts_page.dart';

class _FailingRepository extends Repository {
  _FailingRepository(super.directory, super.key);

  @override
  Future<void> update(
    void Function(Repository draft) change, {
    int? authority,
    void Function()? authorize,
  }) async {
    throw StateError('simulated write failure');
  }
}

Widget page(Repository repository) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: KnownHostsPage(repository: repository)),
);

void main() {
  testWidgets('lists endpoint, algorithm and fingerprint and filters them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.hosts.add(
      Host(id: 'dev', name: '开发主机', address: '127.0.0.1', port: 39583),
    );
    repo.knownHosts['[127.0.0.1]:39583'] = 'ssh-ed25519 SHA256:AAAABBBBCCCC';
    repo.knownHosts['[127.0.0.1]:22'] = 'ssh-rsa SHA256:DDDDEEEEFFFF';

    await tester.pumpWidget(page(repo));
    await tester.pumpAndSettle();

    expect(find.text('已知主机'), findsOneWidget);
    expect(find.text('2 个 pin'), findsOneWidget);
    expect(find.text('开发主机'), findsOneWidget);
    expect(find.text('[127.0.0.1]:39583'), findsOneWidget);
    expect(find.text('ssh-ed25519'), findsOneWidget);
    expect(find.text('SHA256:AAAABBBBCCCC'), findsOneWidget);
    expect(find.text('SHA256:DDDDEEEEFFFF'), findsOneWidget);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.tap(find.byTooltip('复制公开指纹').last);
    await tester.pump();
    expect(copied, 'SHA256:AAAABBBBCCCC');
    expect(find.text('已复制公开指纹'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('known-hosts-search')), 'DDDD');
    await tester.pump();
    expect(find.text('开发主机'), findsNothing);
    expect(find.text('[127.0.0.1]:22'), findsOneWidget);
    expect(find.text('SHA256:AAAABBBBCCCC'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('known-hosts-search')),
      'no-such-host',
    );
    await tester.pump();
    expect(find.text('没有匹配的信任记录'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('removal asks for credentialEdit authorization before deleting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final master = await tester.runAsync(
      () => MasterPassword.create('correct-password'),
    );
    repo.masterPassword = master;
    repo.knownHosts['[127.0.0.1]:39583'] = 'ssh-ed25519 SHA256:AAAABBBBCCCC';

    await tester.pumpWidget(page(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('移除信任记录'));
    await tester.pumpAndSettle();

    expect(find.text('移除已知主机信任？'), findsOneWidget);
    expect(find.textContaining('[127.0.0.1]:39583'), findsWidgets);
    expect(find.textContaining('下次连接该端点将重新要求信任'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();

    expect(find.text('修改凭据或主机信任前验证主密码'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(repo.knownHosts['[127.0.0.1]:39583'], isNotNull);
    expect(find.text('SHA256:AAAABBBBCCCC'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed transaction keeps the row and shows an error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FailingRepository(Directory.systemTemp, Uint8List(32));
    repo.knownHosts['[127.0.0.1]:39583'] = 'ssh-ed25519 SHA256:AAAABBBBCCCC';

    await tester.pumpWidget(page(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('移除信任记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('known-hosts-error')), findsOneWidget);
    expect(find.textContaining('记录已保留'), findsOneWidget);
    expect(find.text('SHA256:AAAABBBBCCCC'), findsOneWidget);
    expect(repo.knownHosts['[127.0.0.1]:39583'], isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
