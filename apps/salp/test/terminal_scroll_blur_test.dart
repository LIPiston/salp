import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/background.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/background_surface.dart';
import 'package:salp/ui/terminal_pane.dart';
import 'package:salp/ui/terminal_scroll_activity.dart';
import 'package:xterm/xterm.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

Repository _repository({
  String? file = 'test.image',
  double opacity = .4,
  double blur = 8,
}) {
  final directory = Directory.systemTemp.createTempSync('salp-scroll-blur-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  if (file != null) {
    final backgrounds = Directory('${directory.path}/backgrounds')
      ..createSync(recursive: true);
    File('${backgrounds.path}/$file')
        .writeAsBytesSync(base64.decode(_pngBase64));
  }
  final repository = Repository(directory, Uint8List(32));
  repository.appearance.value = AppearanceSettings(
    background: BackgroundSettings(
      file: file,
      opacity: opacity,
      blur: blur,
      scope: BackgroundScope.both,
    ),
  );
  return repository;
}

TerminalSession _session() => TerminalSession('滚动背景')..connected = true;

Widget _pane(
  Repository repository,
  TerminalSession session, {
  List<bool>? events,
}) {
  final pane = SizedBox(
    width: 640,
    height: 360,
    child: BackgroundSurface(
      repository: repository,
      terminal: true,
      child: TerminalPane(
        session: session,
        appearance: repository.appearance,
        onWorkspaceKey: (_) => KeyEventResult.ignored,
        autofocus: false,
      ),
    ),
  );
  if (events == null) return pane;
  return NotificationListener<TerminalScrollActivityNotification>(
    onNotification: (notification) {
      events.add(notification.active);
      return false;
    },
    child: pane,
  );
}

void _writeScrollback(Terminal terminal) {
  terminal.write(
    List.generate(220, (i) => 'scrollback line $i 0123456789abcdef').join('\n'),
  );
}

ScrollPosition _positionIn(WidgetTester tester, Finder terminalView) {
  for (final element
      in find
          .descendant(of: terminalView, matching: find.byType(Scrollable))
          .evaluate()) {
    if (element is StatefulElement) {
      final state = element.state;
      if (state is ScrollableState &&
          state.position.hasContentDimensions &&
          state.position.maxScrollExtent > 0) {
        return state.position;
      }
    }
  }
  throw TestFailure('terminal Scrollable with scrollback not found');
}

double _sigma(WidgetTester tester, int surface) => tester
    .widget<BackgroundBlur>(
      find.descendant(
        of: find.byType(BackgroundSurface).at(surface),
        matching: find.byType(BackgroundBlur),
      ),
    )
    .sigma;

void main() {
  testWidgets(
    'terminal scrolling degrades blur to zero then restores the user value',
    (tester) async {
      final repository = _repository();
      final session = _session();
      addTearDown(session.close);
      final events = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: _pane(repository, session, events: events)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      _writeScrollback(session.terminal);
      await tester.pump();
      await tester.pump();

      expect(_sigma(tester, 0), 8);
      final position = _positionIn(tester, find.byType(TerminalView));

      position.jumpTo(0);
      await tester.pump();
      expect(events, contains(true));
      expect(_sigma(tester, 0), 0);
      expect(
        tester
            .widgetList<Opacity>(
              find.descendant(
                of: find.byType(BackgroundSurface),
                matching: find.byType(Opacity),
              ),
            )
            .any((widget) => widget.opacity == .4),
        isTrue,
        reason: 'opacity must survive the scroll degradation',
      );
      expect(
        find.descendant(
          of: find.byType(BackgroundSurface),
          matching: find.byType(Image),
        ),
        findsWidgets,
        reason: 'the background image must survive the scroll degradation',
      );

      // Multiple scroll updates inside the idle window must not emit a second
      // activation or restore early.
      position.jumpTo(20);
      await tester.pump(const Duration(milliseconds: 40));
      position.jumpTo(40);
      await tester.pump(const Duration(milliseconds: 40));
      expect(events.where((active) => active).length, 1);
      expect(events.last, isTrue);
      expect(_sigma(tester, 0), 0);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(events.last, isFalse);
      expect(_sigma(tester, 0), 8);
      expect(repository.appearance.value.background.blur, 8);
    },
  );

  testWidgets(
    'nested workspace and terminal surfaces both degrade and restore',
    (tester) async {
      final repository = _repository();
      final session = _session();
      addTearDown(session.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BackgroundSurface(
              repository: repository,
              child: SizedBox(
                width: 640,
                height: 360,
                child: BackgroundSurface(
                  repository: repository,
                  terminal: true,
                  child: TerminalPane(
                    session: session,
                    appearance: repository.appearance,
                    onWorkspaceKey: (_) => KeyEventResult.ignored,
                    autofocus: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      _writeScrollback(session.terminal);
      await tester.pump();
      await tester.pump();

      List<double> sigmas() => [
        for (final blur in tester.widgetList<BackgroundBlur>(
          find.byType(BackgroundBlur),
        ))
          blur.sigma,
      ];
      expect(find.byType(BackgroundSurface), findsNWidgets(2));
      expect(sigmas(), [8, 8]);
      _positionIn(tester, find.byType(TerminalView)).jumpTo(0);
      await tester.pump();
      expect(sigmas(), [0, 0]);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(sigmas(), [8, 8]);
    },
  );

  testWidgets('disposing a terminal ends its scroll activity', (tester) async {
    final repository = _repository();
    final session = _session();
    addTearDown(session.close);
    final events = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: _pane(repository, session, events: events)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    _writeScrollback(session.terminal);
    await tester.pump();
    await tester.pump();

    _positionIn(tester, find.byType(TerminalView)).jumpTo(0);
    await tester.pump();
    expect(events, [true]);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 250));
    expect(events, [true, false]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing a scrolling pane restores its background surface', (
    tester,
  ) async {
    final repository = _repository();
    final session = _session();
    addTearDown(session.close);
    final showPane = ValueNotifier(true);
    addTearDown(showPane.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 640,
            height: 360,
            child: BackgroundSurface(
              repository: repository,
              terminal: true,
              child: ValueListenableBuilder<bool>(
                valueListenable: showPane,
                builder: (context, show, _) => show
                    ? TerminalPane(
                        session: session,
                        appearance: repository.appearance,
                        onWorkspaceKey: (_) => KeyEventResult.ignored,
                        autofocus: false,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    _writeScrollback(session.terminal);
    await tester.pump();
    await tester.pump();

    expect(_sigma(tester, 0), 8);
    _positionIn(tester, find.byType(TerminalView)).jumpTo(0);
    await tester.pump();
    expect(_sigma(tester, 0), 0);

    // Remove only the pane; its ancestor background surface stays mounted.
    showPane.value = false;
    await tester.pump();
    await tester.pump();
    expect(find.byType(TerminalView), findsNothing);
    expect(_sigma(tester, 0), 8);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'one terminal stopping keeps blur degraded while another still scrolls',
    (tester) async {
      final repository = _repository();
      final first = _session();
      final second = _session();
      addTearDown(first.close);
      addTearDown(second.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 640,
              height: 360,
              child: BackgroundSurface(
                repository: repository,
                terminal: true,
                child: Row(
                  children: [
                    Expanded(
                      child: TerminalPane(
                        session: first,
                        appearance: repository.appearance,
                        onWorkspaceKey: (_) => KeyEventResult.ignored,
                        autofocus: false,
                      ),
                    ),
                    Expanded(
                      child: TerminalPane(
                        session: second,
                        appearance: repository.appearance,
                        onWorkspaceKey: (_) => KeyEventResult.ignored,
                        autofocus: false,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      _writeScrollback(first.terminal);
      _writeScrollback(second.terminal);
      await tester.pump();
      await tester.pump();

      expect(_sigma(tester, 0), 8);
      _positionIn(tester, find.byType(TerminalView).at(0)).jumpTo(0);
      await tester.pump();
      expect(_sigma(tester, 0), 0);

      // The second pane starts before the first pane's idle window expires.
      await tester.pump(const Duration(milliseconds: 100));
      _positionIn(tester, find.byType(TerminalView).at(1)).jumpTo(0);
      await tester.pump();
      expect(_sigma(tester, 0), 0);

      // Past the first pane's 180 ms idle timer, not the second pane's.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(
        _sigma(tester, 0),
        0,
        reason: 'the second pane is still scrolling',
      );

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(_sigma(tester, 0), 8);
    },
  );

  testWidgets('one terminal scrolling does not degrade another terminal', (
    tester,
  ) async {
    final repository = _repository();
    final first = _session();
    final second = _session();
    addTearDown(first.close);
    addTearDown(second.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              Expanded(child: _pane(repository, first)),
              Expanded(child: _pane(repository, second)),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    _writeScrollback(first.terminal);
    _writeScrollback(second.terminal);
    await tester.pump();
    await tester.pump();

    expect(_sigma(tester, 0), 8);
    expect(_sigma(tester, 1), 8);
    _positionIn(tester, find.byType(TerminalView).at(0)).jumpTo(0);
    await tester.pump();
    expect(_sigma(tester, 0), 0);
    expect(_sigma(tester, 1), 8);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(_sigma(tester, 0), 8);
    expect(_sigma(tester, 1), 8);
  });

  testWidgets('a blur=0 background does no scroll-driven rebuild work', (
    tester,
  ) async {
    final repository = _repository(blur: 0);
    final session = _session();
    addTearDown(session.close);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: _pane(repository, session))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    _writeScrollback(session.terminal);
    await tester.pump();
    await tester.pump();

    expect(_sigma(tester, 0), 0);
    final blurBefore = tester.widget<BackgroundBlur>(
      find.byType(BackgroundBlur),
    );
    _positionIn(tester, find.byType(TerminalView)).jumpTo(0);
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    expect(_sigma(tester, 0), 0);
    expect(
      identical(
        blurBefore,
        tester.widget<BackgroundBlur>(find.byType(BackgroundBlur)),
      ),
      isTrue,
      reason: 'a zero-blur surface must not rebuild on terminal scrolling',
    );
    expect(repository.appearance.value.background.blur, 0);
  });

  testWidgets('a surface without a background ignores terminal scrolling', (
    tester,
  ) async {
    final repository = _repository(file: null);
    final session = _session();
    addTearDown(session.close);
    final events = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: _pane(repository, session, events: events)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    _writeScrollback(session.terminal);
    await tester.pump();
    await tester.pump();

    expect(find.byType(BackgroundBlur), findsNothing);
    _positionIn(tester, find.byType(TerminalView)).jumpTo(0);
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    expect(find.byType(BackgroundBlur), findsNothing);
    expect(repository.appearance.value.background.blur, 8);
    expect(tester.takeException(), isNull);
  });
}
