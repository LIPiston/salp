import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/log_replay.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/log_replay_view.dart';
import 'package:xterm/xterm.dart';

void main() {
  testWidgets('a tall recorded viewport keeps early output visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final replay = LogReplay.parse([
      {
        'at': '2026-12-10T00:00:00Z',
        'text': '\x1b[32mfirst\x1b[0m\r\n',
        'columns': 179,
        'rows': 38,
      },
    ])!;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: salpLocalizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LogReplayView(replay: replay, checkAuthority: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final render = tester
        .state<TerminalViewState>(find.byType(TerminalView))
        .renderTerminal;
    final firstCell = render.localToGlobal(
      render.getOffset(const CellOffset(0, 0)),
    );
    final viewport = tester.getRect(
      find.byKey(const Key('log-replay-viewport')),
    );
    expect(firstCell.dy, greaterThanOrEqualTo(viewport.top));
    expect(
      viewport.contains(firstCell),
      true,
      reason: 'early output must be on screen',
    );
    expect(tester.takeException(), isNull);
  });

  final rows = [
    {'at': '2026-12-10T00:00:00Z', 'text': 'first\r\n'},
    {'at': '2026-12-10T00:00:02Z', 'text': 'middle\r\n'},
    {'at': '2026-12-10T00:00:04Z', 'text': 'last'},
  ];
  for (final locale in ['zh', 'en']) {
    for (final width in [390.0, 1280.0]) {
      testWidgets('play, pause, speed, seek and restart at $locale $width', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final replay = LogReplay.parse(rows)!;
        var enabled = true;
        var expired = false;
        Widget app() => MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TickerMode(
              enabled: enabled,
              child: LogReplayView(
                replay: replay,
                checkAuthority: () {
                  if (expired) throw StateError('expired');
                },
              ),
            ),
          ),
        );
        String output() => replay.textAt(
          Duration(
            microseconds:
                (tester
                            .widget<Slider>(
                              find.byKey(const Key('log-replay-seek')),
                            )
                            .value *
                        1000000)
                    .round(),
          ),
        );
        await tester.pumpWidget(app());
        final terminal = tester.widget<TerminalView>(
          find.byKey(const Key('log-replay-text')),
        );
        expect(terminal.readOnly, true);
        expect(terminal.autoResize, false);
        expect(terminal.terminal.viewWidth, 120);
        expect(output(), 'first');
        await tester.tap(find.byKey(const Key('log-replay-play')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(output(), 'first');
        await tester.tap(find.byKey(const Key('log-replay-play')));
        await tester.pump(const Duration(seconds: 3));
        expect(output(), 'first');
        await tester.tap(find.byKey(const Key('log-replay-speed')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('2×').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('log-replay-play')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(output(), 'first\nmiddle');
        enabled = false;
        await tester.pumpWidget(app());
        await tester.pump(const Duration(seconds: 5));
        enabled = true;
        await tester.pumpWidget(app());
        expect(output(), 'first\nmiddle');
        final slider = find.byKey(const Key('log-replay-seek'));
        await tester.tapAt(tester.getTopLeft(slider) + const Offset(24, 20));
        await tester.pump();
        expect(output(), 'first');
        await tester.tap(find.byKey(const Key('log-replay-play')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        expect(output(), 'first\nmiddle\nlast');
        expect(tester.widget<Slider>(slider).value, 4.0);
        await tester.tap(find.byKey(const Key('log-replay-restart')));
        await tester.pump();
        expect(output(), 'first');
        await tester.tap(find.byKey(const Key('log-replay-play')));
        await tester.pump();
        expired = true;
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('log-replay-text')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets(
    'undated recordings explain why only static views are available',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: LogReplayView(replay: null, checkAuthority: () {}),
          ),
        ),
      );
      expect(find.byKey(const Key('log-replay-play')), findsNothing);
      expect(find.textContaining('timestamps'), findsOneWidget);
    },
  );

  testWidgets(
    'changing speed during playback does not jump, and backgrounding pauses',
    (tester) async {
      final replay = LogReplay.parse(rows)!;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: LogReplayView(replay: replay, checkAuthority: () {}),
          ),
        ),
      );
      final slider = find.byKey(const Key('log-replay-seek'));
      await tester.tap(find.byKey(const Key('log-replay-play')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('log-replay-speed')));
      await tester.pump();
      final before = tester.widget<Slider>(slider).value;
      await tester.tap(find.text('4×').last);
      await tester.pump();
      expect(tester.widget<Slider>(slider).value, before);
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.widget<Slider>(slider).value, closeTo(before + 1, 0.01));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      final paused = tester.widget<Slider>(slider).value;
      await tester.pump(const Duration(seconds: 5));
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(tester.widget<Slider>(slider).value, paused);
      expect(find.text('Play'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('one timestamp shows output with playback and seeking disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: salpLocalizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LogReplayView(
            replay: LogReplay.parse([rows.first]),
            checkAuthority: () {},
          ),
        ),
      ),
    );
    final terminal = tester.widget<TerminalView>(
      find.byKey(const Key('log-replay-text')),
    );
    expect(terminal.terminal.buffer.getText(), startsWith('first'));
    expect(
      tester.widget<Slider>(find.byKey(const Key('log-replay-seek'))).onChanged,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('log-replay-play')))
          .onPressed,
      isNull,
    );
  });
}
