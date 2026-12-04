import 'dart:async';
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/ui/connection_overlay.dart';

import 'support/localized_app.dart';

TerminalSession _session() => TerminalSession(
  'test',
  host: Host(id: 'one', name: 'test', address: 'example.com', username: 'me'),
);

Widget _app(
  TerminalSession session, {
  bool reduceMotion = false,
  VoidCallback? onEditHost,
}) => localizedTestApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: child!,
  ),
  home: Scaffold(
    body: Stack(
      children: [ConnectionOverlay(session: session, onEditHost: onEditHost)],
    ),
  ),
);

void main() {
  test('connection steps stay bounded and collapse adjacent duplicates', () {
    final session = _session();
    addTearDown(session.dispose);
    expect(session.connectionSteps, [TerminalConnectionStep.connecting]);
    for (var index = 0; index < 40; index++) {
      session.setPhaseForTesting(
        index.isEven
            ? TerminalConnectionPhase.connecting
            : TerminalConnectionPhase.failed,
      );
    }
    final steps = session.connectionSteps;
    expect(steps.length, TerminalSession.maxConnectionSteps);
    for (var index = 1; index < steps.length; index++) {
      expect(steps[index], isNot(steps[index - 1]));
    }
    expect(steps.last, TerminalConnectionPhase.failed.step);
  });

  test(
    'telnet records connecting then connected without terminal output',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final accepted = Completer<Socket>();
      final listener = server.listen(accepted.complete);
      final session = TerminalSession(
        'telnet',
        host: Host(
          id: 'one',
          name: 'local',
          address: '127.0.0.1',
          port: server.port,
          protocol: Protocol.telnet,
        ),
      );
      Socket? peer;
      try {
        await session.openTelnet();
        peer = await accepted.future;
        peer.add('secret terminal output'.codeUnits);
        await peer.flush();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(session.connectionSteps, [
          TerminalConnectionStep.connecting,
          TerminalConnectionStep.connected,
        ]);
        expect(
          session.connectionSteps,
          isNot(contains('secret terminal output')),
        );
      } finally {
        peer?.destroy();
        await session.close();
        await listener.cancel();
        await server.close();
      }
    },
  );

  test('failed connection records a safe failed step', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close();
    final session = TerminalSession(
      'telnet',
      host: Host(
        id: 'one',
        name: 'local',
        address: '127.0.0.1',
        port: port,
        protocol: Protocol.telnet,
      ),
    );
    addTearDown(session.dispose);
    await session.openTelnet();
    expect(session.connectionSteps, [
      TerminalConnectionStep.connecting,
      TerminalConnectionStep.failed,
    ]);
    expect(session.error, isNot(contains('SocketException')));
  });

  testWidgets('connecting overlay shows safe localized steps', (tester) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    expect(find.byKey(const Key('connection-overlay')), findsOneWidget);
    expect(find.byKey(const Key('connection-step-connecting')), findsOneWidget);
    expect(find.text('example.com'), findsNothing);
  });

  testWidgets('success slides the overlay upward and removes it', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.connected);
    await tester.pump();
    expect(find.byKey(const Key('connection-overlay')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    final slide = tester.widget<SlideTransition>(
      find.byKey(const Key('connection-overlay-slide')),
    );
    final fade = tester.widget<FadeTransition>(
      find.byKey(const Key('connection-overlay-fade')),
    );
    expect(slide.position.value.dy, lessThan(0));
    expect(fade.opacity.value, lessThan(1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('connection-overlay')), findsNothing);
  });

  testWidgets('success snaps away when animations are disabled', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session, reduceMotion: true));
    session.setPhaseForTesting(TerminalConnectionPhase.connected);
    await tester.pump();
    expect(find.byKey(const Key('connection-overlay')), findsNothing);
  });

  testWidgets('failure offers a vault edit action that invokes its callback', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    var edits = 0;
    await tester.pumpWidget(_app(session, onEditHost: () => edits++));

    final edit = find.byKey(const Key('connection-overlay-edit-host'));
    expect(edit, findsNothing);

    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();
    expect(edit, findsOneWidget);
    expect(find.text('前往保险库修改'), findsOneWidget);

    await tester.tap(edit);
    expect(edits, 1);
  });

  testWidgets('failure without an edit callback stays non-interactive', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();
    expect(
      find.byKey(const Key('connection-overlay-edit-host')),
      findsNothing,
    );
  });

  testWidgets('failure close button keeps a 48x48 target and compact icon', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();

    final close = find.byKey(const Key('connection-overlay-close'));
    expect(close, findsOneWidget);
    final target = tester.getSize(close);
    expect(target.width, greaterThanOrEqualTo(48));
    expect(target.height, greaterThanOrEqualTo(48));

    final icon = tester.widget<Icon>(
      find.descendant(of: close, matching: find.byType(Icon)),
    );
    expect(icon.size, inInclusiveRange(16, 18));

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connection-overlay')), findsNothing);
  });

  testWidgets('dragging follows the finger and a short release returns', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byKey(const Key('connection-overlay-grabber')), findsOneWidget);
    final overlay = find.byKey(const Key('connection-overlay'));
    final before = tester.getTopLeft(overlay).dy;

    final gesture = await tester.startGesture(tester.getCenter(overlay));
    await gesture.moveBy(
      const Offset(0, -12),
      timeStamp: const Duration(milliseconds: 100),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(0, -8),
      timeStamp: const Duration(milliseconds: 600),
    );
    await tester.pump();

    expect(tester.getTopLeft(overlay).dy, closeTo(before - 20, 0.5));

    await gesture.up(timeStamp: const Duration(milliseconds: 1200));
    await tester.pump();
    expect(tester.getTopLeft(overlay).dy, lessThan(before));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(overlay).dy, closeTo(before, 0.5));
    expect(overlay, findsOneWidget);
    expect(session.phase, TerminalConnectionPhase.failed);
  });

  testWidgets('a cancelled drag returns the overlay to its origin', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();

    final overlay = find.byKey(const Key('connection-overlay'));
    final before = tester.getTopLeft(overlay).dy;
    final gesture = await tester.startGesture(tester.getCenter(overlay));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(tester.getTopLeft(overlay).dy, closeTo(before - 20, 0.5));

    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(overlay).dy, closeTo(before, 0.5));
    expect(overlay, findsOneWidget);
  });

  testWidgets('a short swipe snaps back at once when animations are disabled', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session, reduceMotion: true));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();

    final overlay = find.byKey(const Key('connection-overlay'));
    final before = tester.getTopLeft(overlay).dy;
    final gesture = await tester.startGesture(tester.getCenter(overlay));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(tester.getTopLeft(overlay).dy, closeTo(before - 20, 0.5));

    await gesture.up();
    await tester.pump();
    expect(tester.getTopLeft(overlay).dy, closeTo(before, 0.5));
    expect(overlay, findsOneWidget);
  });

  testWidgets('a drag past the threshold exits without jumping back', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();

    final overlay = find.byKey(const Key('connection-overlay'));
    final before = tester.getTopLeft(overlay).dy;
    final gesture = await tester.startGesture(tester.getCenter(overlay));
    await gesture.moveBy(
      const Offset(0, -60),
      timeStamp: const Duration(milliseconds: 100),
    );
    await tester.pump();
    final released = tester.getTopLeft(overlay).dy;
    expect(released, closeTo(before - 60, 0.5));

    await gesture.up(timeStamp: const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getTopLeft(overlay).dy, lessThanOrEqualTo(released + 0.5));
    await tester.pumpAndSettle();
    expect(overlay, findsNothing);
    expect(session.phase, TerminalConnectionPhase.failed);
  });

  testWidgets('the overlay exposes an accessible dismiss action and hint', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();

    final overlaySemantics = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == '连接' &&
          widget.properties.onDismiss != null,
    );
    expect(overlaySemantics, findsOneWidget);
    final node = tester.getSemantics(overlaySemantics);
    expect(node.label, contains('连接'));
    expect(node.hint, '关闭提示');
    expect(node.getSemanticsData().hasAction(SemanticsAction.dismiss), isTrue);
    handle.dispose();
  });

  testWidgets('failure stays until an upward swipe dismisses it', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    session.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();
    expect(find.byKey(const Key('connection-step-failed')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('connection-overlay')), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('connection-overlay')),
      const Offset(0, -80),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connection-overlay')), findsNothing);
  });

  testWidgets('upward swipe while connecting does not cancel the connection', (
    tester,
  ) async {
    final session = _session();
    addTearDown(session.dispose);
    await tester.pumpWidget(_app(session));
    await tester.drag(
      find.byKey(const Key('connection-overlay')),
      const Offset(0, -80),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connection-overlay')), findsNothing);
    expect(session.phase, TerminalConnectionPhase.connecting);
    expect(session.closed, isFalse);
  });

  testWidgets('a replacement session rebinds the overlay listener', (
    tester,
  ) async {
    final first = _session();
    final second = _session();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await tester.pumpWidget(_app(first));
    await tester.pumpWidget(_app(second));
    first.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();
    expect(find.byKey(const Key('connection-step-failed')), findsNothing);
    second.setPhaseForTesting(TerminalConnectionPhase.failed);
    await tester.pump();
    expect(find.byKey(const Key('connection-step-failed')), findsOneWidget);
  });
}
