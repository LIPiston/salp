import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/forwarding_rule.dart';
import 'package:salp/core/tunnels.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/forwarding_page.dart';
import 'package:salp/main.dart';

import 'support/localized_app.dart';

Future<void> committed(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(condition(), isTrue);
}

void main() {
  testWidgets(
    'wizard validates each step, retains backtracking and saves offline',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync(
        'salp-forwarding-wizard-',
      );
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = (await tester.runAsync(
        () async => Repository(dir, Uint8List(32)),
      ))!;
      repo.hosts.add(Host(id: 'ssh', name: 'Jump host', address: 'ssh.test'));
      var connects = 0;
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: ForwardingPage(
              repository: repo,
              sessions: const [],
              onConnectHost: (_) async {
                connects++;
                return null;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('forwarding-new')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-name')), findsNothing);
      expect(find.byKey(const Key('forwarding-save')), findsNothing);
      await tester.tap(find.text('远程'));
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-name')), findsOneWidget);
      expect(repo.forwardingRules, isEmpty);
      await tester.enterText(
        find.byKey(const Key('forwarding-name')),
        'Callback',
      );
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-name')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('forwarding-listen')),
        '65536',
      );
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-listen')), findsOneWidget);
      expect(find.byKey(const Key('forwarding-save')), findsNothing);
      await tester.enterText(find.byKey(const Key('forwarding-listen')), '0');
      await tester.enterText(
        find.byKey(const Key('forwarding-target')),
        'bad host',
      );
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-target')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('forwarding-target')),
        'db.internal',
      );
      await tester.enterText(find.byKey(const Key('forwarding-port')), '0');
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-port')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('forwarding-port')), '5432');
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.text('Callback'), findsOneWidget);
      expect(find.text('db.internal:5432'), findsOneWidget);
      await tester.tap(find.byKey(const Key('forwarding-back')));
      await tester.pumpAndSettle();
      expect(find.text('db.internal'), findsOneWidget);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('5432'), findsOneWidget);
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('forwarding-save')));
        await committed(() => repo.forwardingRules.isNotEmpty);
      });
      await tester.pumpAndSettle();
      expect(repo.forwardingRules.single.kind, TunnelKind.remote);
      expect(repo.forwardingRules.single.listenPort, 0);
      expect(repo.forwardingRules.single.target, 'db.internal');
      expect(repo.forwardingRules.single.targetPort, 5432);
      expect(connects, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'skip and reopen wizard share the draft, dynamic omits destination',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: ForwardingPage(repository: repo, sessions: const []),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('forwarding-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('forwarding-skip-wizard')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('forwarding-name')),
        'Proxy draft',
      );
      await tester.tap(find.text('动态'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-target')), findsNothing);
      await tester.ensureVisible(
        find.byKey(const Key('forwarding-open-wizard')),
      );
      await tester.tap(find.byKey(const Key('forwarding-open-wizard')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.text('Proxy draft'), findsOneWidget);
      await tester.tap(find.byKey(const Key('forwarding-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('forwarding-name')), findsOneWidget);
      expect(
        repo.forwardingRules,
        isEmpty,
        reason: 'no SSH host cannot advance',
      );
      await tester.tap(find.byKey(const Key('forwarding-editor-close')));
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的规则更改？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('Proxy draft'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('forwarding draft survives visiting an earlier library section', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(SalpRepositoryApp(repository: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-nav-tunnels')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('forwarding-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('forwarding-skip-wizard')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('forwarding-name')),
      'Keep this draft',
    );
    await tester.tap(find.byKey(const Key('library-nav-keys')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-nav-tunnels')));
    await tester.pumpAndSettle();
    expect(find.text('Keep this draft'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'starting with unsaved changes asks before using the saved rule',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.hosts.add(Host(id: 'ssh', name: 'Server', address: 'example.test'));
      repo.forwardingRules.add(
        const ForwardingRule(
          id: 'rule',
          name: 'Saved',
          hostId: 'ssh',
          kind: TunnelKind.local,
          listenPort: 8080,
          target: '127.0.0.1',
          targetPort: 80,
        ),
      );
      var connects = 0;
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: ForwardingPage(
              repository: repo,
              sessions: const [],
              onConnectHost: (_) async {
                connects++;
                return null;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('forwarding-rule-rule')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('forwarding-name')),
        'Unsaved',
      );
      await tester.tap(find.byKey(const ValueKey('forwarding-toggle-rule')));
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的规则更改？'), findsOneWidget);
      expect(connects, 0);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved'), findsOneWidget);
      expect(repo.forwardingRules.single.name, 'Saved');
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'create offline, preserve draft on resize, save, edit and reload',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('salp-forwarding-ui-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = (await tester.runAsync(
        () async => Repository(dir, Uint8List(32)),
      ))!;
      repo.hosts.add(Host(id: 'ssh', name: 'Server', address: 'example.test'));
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: ForwardingPage(repository: repo, sessions: const []),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('forwarding-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('forwarding-skip-wizard')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('forwarding-name')),
        'Database',
      );
      await tester.enterText(
        find.byKey(const Key('forwarding-listen')),
        '5433',
      );
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('Database'), findsOneWidget);
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('forwarding-save')));
        await committed(() => repo.forwardingRules.isNotEmpty);
      });
      await tester.pumpAndSettle();
      expect(repo.forwardingRules.single.listenPort, 5433);
      await tester.enterText(
        find.byKey(const Key('forwarding-name')),
        'Database edited',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('forwarding-save')));
        await committed(
          () => repo.forwardingRules.single.name == 'Database edited',
        );
      });
      final reopened = (await tester.runAsync(
        () async => Repository(dir, Uint8List(32)),
      ))!;
      await tester.runAsync(reopened.load);
      expect(reopened.forwardingRules.single.name, 'Database edited');
      expect(reopened.forwardingRules, hasLength(1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
