import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/tunnels.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/forwarding_page.dart';

Widget page(
  Repository repo,
  List<TerminalSession> sessions, {
  VoidCallback? onConnectHosts,
}) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: ForwardingPage(
      repository: repo,
      sessions: sessions,
      onConnectHosts: onConnectHosts,
    ),
  ),
);

void main() {
  testWidgets('only connected SSH sessions can originate a tunnel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final ssh =
        TerminalSession(
            'SSH 会话',
            host: Host(id: 'ssh', name: 'SSH', address: '127.0.0.1'),
          )
          ..connected = true
          ..ssh = SshConnection([]);
    final mosh =
        TerminalSession(
            'Mosh 会话',
            host: Host(
              id: 'mosh',
              name: 'Mosh',
              address: '127.0.0.1',
              protocol: Protocol.mosh,
            ),
          )
          ..connected = true
          ..ssh = SshConnection([]);
    final disconnected = TerminalSession(
      '已断开',
      host: Host(id: 'off', name: 'Off', address: '127.0.0.1'),
    )..ssh = SshConnection([]);

    await tester.pumpWidget(page(repo, [ssh, mosh, disconnected]));
    await tester.tap(find.byKey(const Key('forwarding-live')));
    await tester.pumpAndSettle();

    expect(find.text('端口转发'), findsOneWidget);
    expect(find.text('1 个会话 · 0 条运行'), findsOneWidget);
    expect(find.text('没有可用的 SSH 会话'), findsNothing);
    expect(find.text('选择已连接的 SSH 会话'), findsOneWidget);

    await tester.pumpWidget(page(repo, [mosh, disconnected]));
    await tester.pumpAndSettle();
    expect(find.text('没有可用的 SSH 会话'), findsOneWidget);
    expect(find.textContaining('不会自动发起连接'), findsOneWidget);

    var hostsOpened = 0;
    await tester.pumpWidget(
      page(repo, const [], onConnectHosts: () => hostsOpened++),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('前往主机连接'));
    expect(hostsOpened, 1);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('close ends the exact running tunnel and keeps the other', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final session =
        TerminalSession(
            '开发主机',
            host: Host(id: 'dev', name: '开发主机', address: '127.0.0.1'),
          )
          ..connected = true
          ..ssh = SshConnection([]);
    var firstClosed = false, secondClosed = false;
    final first = Tunnel(
      kind: TunnelKind.local,
      listenPort: 8080,
      target: '127.0.0.1',
      targetPort: 80,
      stop: () async {
        firstClosed = true;
      },
    );
    final second = Tunnel(
      kind: TunnelKind.local,
      listenPort: 9090,
      target: '127.0.0.1',
      targetPort: 443,
      stop: () async {
        secondClosed = true;
      },
    );
    session.tunnels.addAll([first, second]);

    await tester.pumpWidget(page(repo, [session]));
    await tester.tap(find.byKey(const Key('forwarding-live')));
    await tester.pumpAndSettle();
    expect(find.text('127.0.0.1:8080 → 127.0.0.1:80'), findsOneWidget);
    expect(find.text('127.0.0.1:9090 → 127.0.0.1:443'), findsOneWidget);
    expect(find.text('1 个会话 · 2 条运行'), findsOneWidget);

    await tester.tap(find.byTooltip('关闭隧道').first);
    await tester.pumpAndSettle();

    expect(firstClosed, true);
    expect(secondClosed, false);
    expect(first.active, false);
    expect(second.active, true);
    expect(find.text('127.0.0.1:8080 → 127.0.0.1:80'), findsNothing);
    expect(find.text('127.0.0.1:9090 → 127.0.0.1:443'), findsOneWidget);
    expect(find.text('1 个会话 · 1 条运行'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
