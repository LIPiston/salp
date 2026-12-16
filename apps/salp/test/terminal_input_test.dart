import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/background.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/ui/terminal_pane.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_ux_test.dart' show chord;
import 'support/localized_app.dart';

Future<List<TerminalSession>> openPanes(
  WidgetTester tester, {
  int count = 1,
  Brightness brightness = Brightness.dark,
  AppearancePreset preset = AppearancePreset.graphiteTeal,
  AppearanceSettings appearanceSettings = const AppearanceSettings(),
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final appearance = ValueNotifier(appearanceSettings.copyWith(preset: preset));
  final sessions = List.generate(
    count,
    (i) => TerminalSession('会话 ${i + 1}')..connected = true,
  );
  addTearDown(() async {
    appearance.dispose();
    for (final session in sessions) {
      await session.close();
    }
  });
  await tester.pumpWidget(
    localizedTestApp(
      theme: salpTheme(appearance: appearance.value, brightness: brightness),
      home: Scaffold(
        body: Row(
          children: [
            for (final session in sessions)
              Expanded(
                child: TerminalPane(
                  session: session,
                  appearance: appearance,
                  onWorkspaceKey: (_) => KeyEventResult.ignored,
                ),
              ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(TerminalView).first);
  // xterm keeps a 300 ms single/double-tap window even without a scheduled frame.
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
  return sessions;
}

void clipboard(Future<Object?> Function(MethodCall) handler) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, handler);
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
}

void main() {
  testWidgets('terminal background reveals the image layer only in its scope', (
    tester,
  ) async {
    final appearance = ValueNotifier(
      const AppearanceSettings(
        preset: AppearancePreset.graphiteTeal,
        background: BackgroundSettings(file: 'test.image'),
      ),
    );
    final session = TerminalSession('背景');
    final boundary = GlobalKey();
    await tester.pumpWidget(
      localizedTestApp(
        theme: salpTheme(appearance: appearance.value),
        home: RepaintBoundary(
          key: boundary,
          child: ColoredBox(
            color: const Color(0xff7c3344),
            child: TerminalPane(
              session: session,
              appearance: appearance,
              onWorkspaceKey: (_) => KeyEventResult.ignored,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<List<int>> pixel() async => (await tester.runAsync(() async {
      final image =
          await (boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final index = ((image.height - 30) * image.width + image.width - 30) * 4;
      final rgba = data!.buffer.asUint8List().sublist(index, index + 4);
      image.dispose();
      return rgba;
    }))!;
    expect(await pixel(), [0x7c, 0x33, 0x44, 255]);
    appearance.value = const AppearanceSettings(
      preset: AppearancePreset.graphiteTeal,
      background: BackgroundSettings(
        file: 'test.image',
        scope: BackgroundScope.workspace,
      ),
    );
    await tester.pumpAndSettle();
    expect(await pixel(), [0x0f, 0x14, 0x17, 255]);
    await tester.pumpWidget(const SizedBox());
    appearance.dispose();
    await session.close();
  });

  testWidgets('shell control A and V stay shell input', (tester) async {
    final session = (await openPanes(tester)).single;
    final sent = <String>[];
    session.terminal.onOutput = sent.add;
    var reads = 0;
    clipboard((call) async {
      if (call.method == 'Clipboard.getData') {
        reads++;
        return {'text': 'must-not-paste'};
      }
      return null;
    });
    await chord(tester, LogicalKeyboardKey.keyA, shift: false);
    await chord(tester, LogicalKeyboardKey.keyV, shift: false);
    expect(sent, ['\x01', '\x16']);
    expect(reads, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('history completion inserts only the unmatched suffix', (
    tester,
  ) async {
    final session = (await openPanes(
      tester,
      appearanceSettings: const AppearanceSettings(
        importShellHistory: true,
        autocompleteMode: TerminalAutocomplete.shellHistory,
        shellHistory: ['git status'],
      ),
    )).single;
    final sent = <String>[];
    session.setWriterForTesting((bytes, _) async {
      sent.add(utf8.decode(bytes));
    });
    final pane = tester.state(find.byType(TerminalPane)) as TerminalPaneState;

    unawaited(pane.showHistorySuggestions());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('terminal-history-suggestion-search')),
      'git st',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('git status'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('terminal-history-suggestion-insert')),
    );
    await tester.pumpAndSettle();

    expect(sent, ['atus']);
    expect(sent, isNot(contains('\r')));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('disabled history completion leaves Ctrl+Space to the shell', (
    tester,
  ) async {
    final session = (await openPanes(tester)).single;
    final sent = <String>[];
    session.terminal.onOutput = sent.add;

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('terminal-history-suggestion-search')),
      findsNothing,
    );
    expect(sent, ['\x00']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('paste shortcut preserves bracketed paste and clears selection', (
    tester,
  ) async {
    final session = (await openPanes(tester)).single;
    final sent = <String>[];
    session.terminal.write('selected\x1b[?2004h');
    session.terminal.onOutput = sent.add;
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    view.controller!.setSelection(
      session.terminal.buffer.createAnchor(0, 0),
      session.terminal.buffer.createAnchor(8, 0),
    );
    clipboard(
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': '你好\nsecond'} : null,
    );
    await chord(tester, LogicalKeyboardKey.keyV);
    expect(sent.join(), '\x1b[200~你好\nsecond\x1b[201~');
    expect(view.controller!.selection, isNull);
    expect(view.focusNode!.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('select all includes scrollback and copies without shell input', (
    tester,
  ) async {
    final session = (await openPanes(tester)).single;
    session.terminal.write('oldest-visible-history\r\n');
    for (var i = 0; i < 120; i++) {
      session.terminal.write('output $i\r\n');
    }
    final sent = <String>[];
    session.terminal.onOutput = sent.add;
    String? copied;
    clipboard((call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    await chord(tester, LogicalKeyboardKey.keyA);
    await chord(tester, LogicalKeyboardKey.keyC);
    expect(copied, contains('oldest-visible-history'));
    expect(copied, contains('output 119'));
    expect(sent, isEmpty);
    expect(find.text('已复制所选内容'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('select all stops at the last populated cell', (tester) async {
    final session = (await openPanes(tester)).single;
    session.terminal.write('first\r\n最后😀\r\n');
    await chord(tester, LogicalKeyboardKey.keyA);
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    final selected = session.terminal.buffer.getText(
      view.controller!.selection!,
    );
    expect(selected, 'first\n最后😀');
    await tester.pumpWidget(const SizedBox());
  });

  for (final preset in AppearancePreset.values) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'selected terminal text stays legible in ${preset.id} $brightness',
        (tester) async {
          await openPanes(tester, preset: preset, brightness: brightness);
          final theme = tester
              .widget<TerminalView>(find.byType(TerminalView))
              .theme;
          // xterm paints selection over both glyphs and background.
          final foreground = Color.alphaBlend(
            theme.selection,
            theme.foreground,
          );
          final background = Color.alphaBlend(
            theme.selection,
            theme.background,
          );
          final a = foreground.computeLuminance();
          final b = background.computeLuminance();
          final contrast = a > b
              ? (a + 0.05) / (b + 0.05)
              : (b + 0.05) / (a + 0.05);
          expect(contrast, greaterThanOrEqualTo(4.5));
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  for (final change in [
    'lock',
    'disconnect',
    'close',
    'focus',
    'focus-return',
    'dialog',
  ]) {
    testWidgets('late clipboard data cannot cross $change', (tester) async {
      final sessions = await openPanes(tester, count: 2);
      final session = sessions.first;
      final sent = <String>[];
      session.terminal.onOutput = sent.add;
      sessions.last.terminal.onOutput = sent.add;
      final result = Completer<Object?>();
      var reads = 0;
      clipboard((call) {
        if (call.method == 'Clipboard.getData') {
          reads++;
          return result.future;
        }
        return Future.value();
      });
      await chord(tester, LogicalKeyboardKey.keyV);
      expect(reads, 1);
      switch (change) {
        case 'lock':
          session.setLocked(true);
          session.setLocked(false);
        case 'disconnect':
          session.connected = false;
          session.notifyListeners();
        case 'close':
          await session.close();
        case 'focus' || 'focus-return':
          await tester.tap(find.byType(TerminalView).last);
          await tester.pump(const Duration(milliseconds: 350));
          if (change == 'focus-return') {
            await tester.tap(find.byType(TerminalView).first);
            await tester.pump(const Duration(milliseconds: 350));
          }
        case 'dialog':
          unawaited(
            showDialog<void>(
              context: tester.element(find.byType(TerminalPane).first),
              builder: (_) => const AlertDialog(title: Text('另一个操作')),
            ),
          );
      }
      await tester.pumpAndSettle();
      result.complete({'text': 'stale-clipboard'});
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('empty and failed clipboard reads explain the outcome', (
    tester,
  ) async {
    final session = (await openPanes(tester)).single;
    final sent = <String>[];
    session.terminal.onOutput = sent.add;
    var fail = false;
    clipboard((call) async {
      if (call.method == 'Clipboard.getData') {
        if (fail) throw PlatformException(code: 'clipboard-unavailable');
        return {'text': ''};
      }
      return null;
    });
    await chord(tester, LogicalKeyboardKey.keyV);
    expect(find.text('剪贴板中没有可粘贴的文字'), findsOneWidget);
    fail = true;
    await chord(tester, LogicalKeyboardKey.keyV);
    expect(find.text('无法读取剪贴板，请重试'), findsOneWidget);
    expect(sent, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('context menu copies retained output after disconnect', (
    tester,
  ) async {
    final session = (await openPanes(tester)).single;
    session.terminal.write('retained output');
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    view.controller!.setSelection(
      session.terminal.buffer.createAnchor(0, 0),
      session.terminal.buffer.createAnchor(15, 0),
    );
    session.connected = false;
    String? copied;
    clipboard((call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    await tester.tap(find.byType(TerminalView), buttons: 2);
    await tester.pumpAndSettle();
    expect(find.text('复制所选'), findsOneWidget);
    final pasteItem = tester.widget<PopupMenuItem<String>>(
      find.widgetWithText(PopupMenuItem<String>, '粘贴'),
    );
    expect(pasteItem.enabled, isFalse);
    await tester.tap(find.text('复制所选'));
    await tester.pumpAndSettle();
    expect(copied, 'retained output');
    expect(view.focusNode!.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('repeated paste requests do not duplicate a pending read', (
    tester,
  ) async {
    final session = (await openPanes(tester)).single;
    final sent = <String>[];
    session.terminal.onOutput = sent.add;
    final result = Completer<Object?>();
    var reads = 0;
    clipboard((call) {
      if (call.method == 'Clipboard.getData') {
        reads++;
        return result.future;
      }
      return Future.value();
    });
    await chord(tester, LogicalKeyboardKey.keyV);
    await chord(tester, LogicalKeyboardKey.keyV);
    expect(reads, 1);
    result.complete({'text': 'once'});
    await tester.pumpAndSettle();
    expect(sent, ['once']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Shift Insert uses the guarded clipboard path', (tester) async {
    final session = (await openPanes(tester)).single;
    final sent = <String>[];
    session.terminal.onOutput = sent.add;
    clipboard(
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': 'insert-alias'} : null,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.insert);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(sent, ['insert-alias']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed copy keeps the selection and reports the failure', (
    tester,
  ) async {
    final session = (await openPanes(tester)).single;
    session.terminal.write('retain selection');
    clipboard((call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(code: 'clipboard-unavailable');
      }
      return null;
    });
    await chord(tester, LogicalKeyboardKey.keyA);
    await chord(tester, LogicalKeyboardKey.keyC);
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    expect(view.controller!.selection, isNotNull);
    expect(find.text('无法写入剪贴板，请重试'), findsOneWidget);
    expect(find.text('已复制所选内容'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
