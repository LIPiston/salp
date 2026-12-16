import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_browser_state.dart';
import 'package:salp/ui/sftp_view.dart';
import 'package:salp/ui/app_theme.dart';

import 'daily_ssh_ux_test.dart' show chord;
import 'settings_workspace_test.dart' show setup;
import 'terminal_settings_test.dart' show waitFor;
import 'terminal_input_test.dart' show openPanes, clipboard;
import 'sftp_browser_widget_test.dart' show mount;
import 'support/localized_app.dart';

Future<void> shortcuts(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('settings-open-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings-section-shortcuts')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'recording rejects defaults and typing, persists, restores, and dispatches',
    (tester) async {
      final repo = await setup(tester);
      await shortcuts(tester);
      await tester.enterText(find.byKey(const Key('shortcuts-search')), '全局');
      await tester.pumpAndSettle();
      final record = find.byKey(
        const Key('shortcut-record-workspace-quick-switch-global'),
      );
      await tester.ensureVisible(record);
      await tester.tap(record);
      await tester.pumpAndSettle();
      await chord(tester, LogicalKeyboardKey.keyC);
      expect(find.textContaining('与以下操作冲突'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('shortcut-save')))
            .onPressed,
        isNull,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
      await tester.pump();
      expect(find.textContaining('字符键须搭配修饰键'), findsOneWidget);
      await chord(tester, LogicalKeyboardKey.keyY);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await waitFor(tester, () => repo.appearance.value.shortcuts.isNotEmpty);
      expect(
        repo.appearance.value.shortcuts,
        contains('workspace-quick-switch-global'),
      );
      final reopened = Repository(repo.directory, repo.key);
      await tester.runAsync(reopened.load);
      expect(
        reopened.appearance.value.shortcuts,
        repo.appearance.value.shortcuts,
      );
      await chord(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const Key('quick-switch-search')), findsNothing);
      await chord(tester, LogicalKeyboardKey.keyY);
      expect(find.byKey(const Key('quick-switch-search')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      final restore = find.byKey(
        const Key('shortcut-restore-workspace-quick-switch-global'),
      );
      await tester.ensureVisible(restore);
      await tester.tap(restore);
      await waitFor(tester, () => repo.appearance.value.shortcuts.isEmpty);
      await chord(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const Key('quick-switch-search')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'prefix setting persists and restore all resets it in a narrow light window',
    (tester) async {
      final repo = await setup(tester);
      await tester.runAsync(
        () => repo.update((draft) {
          draft.appearance.value = draft.appearance.value.copyWith(
            themeMode: AppearanceThemeMode.light,
          );
        }),
      );
      await shortcuts(tester);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      final toggle = find.byKey(const Key('shortcuts-prefix'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await waitFor(tester, () => repo.appearance.value.shortcutPrefixMode);
      final reopened = Repository(repo.directory, repo.key);
      await tester.runAsync(reopened.load);
      expect(reopened.appearance.value.shortcutPrefixMode, isTrue);
      final search = find.byKey(const Key('shortcuts-search'));
      await tester.ensureVisible(search);
      await tester.tap(search);
      await tester.pumpAndSettle();
      await chord(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const Key('quick-switch-search')), findsNothing);
      await chord(tester, LogicalKeyboardKey.keyB, shift: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcuts-search')), findsOneWidget);
      await chord(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const Key('quick-switch-search')), findsNothing);
      await chord(tester, LogicalKeyboardKey.keyB, shift: false);
      await chord(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const Key('quick-switch-search')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      final restore = find.byKey(const Key('shortcuts-restore-all'));
      await tester.ensureVisible(restore);
      await tester.tap(restore);
      await waitFor(tester, () => !repo.appearance.value.shortcutPrefixMode);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'terminal rebindings dispatch clipboard and search while preserving shell input',
    (tester) async {
      final session = (await openPanes(
        tester,
        appearanceSettings: const AppearanceSettings(
          shortcuts: {
            'terminal-paste': {
              'chords': ['Ctrl', 'Shift', 'Y'],
            },
            'terminal-search': {
              'chords': ['Ctrl', 'Shift', 'G'],
            },
            'terminal-search-next': {
              'chords': ['F3'],
            },
          },
        ),
      )).single;
      final sent = <String>[];
      session.setWriterForTesting(
        (bytes, _) async => sent.add(utf8.decode(bytes)),
      );
      session.terminal.onOutput = sent.add;
      var reads = 0;
      clipboard((call) async {
        if (call.method == 'Clipboard.getData') {
          reads++;
          return {'text': 'fixture'};
        }
        return null;
      });
      await chord(tester, LogicalKeyboardKey.keyC, shift: false);
      expect(sent, contains('\x03'));
      await chord(tester, LogicalKeyboardKey.keyV);
      expect(reads, 0);
      await chord(tester, LogicalKeyboardKey.keyY);
      expect(reads, 1);
      expect(sent.join(), contains('fixture'));
      session.terminal.write('needle needle');
      await chord(tester, LogicalKeyboardKey.keyF);
      expect(find.byKey(const Key('terminal-search-input')), findsNothing);
      await chord(tester, LogicalKeyboardKey.keyG);
      await tester.enterText(
        find.byKey(const Key('terminal-search-input')),
        'needle',
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f3);
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'terminal prefix gates actions and cancellation preserves Ctrl+C',
    (tester) async {
      final session = (await openPanes(
        tester,
        appearanceSettings: const AppearanceSettings(shortcutPrefixMode: true),
      )).single;
      final sent = <String>[];
      session.terminal.onOutput = sent.add;
      await chord(tester, LogicalKeyboardKey.keyF);
      expect(find.byKey(const Key('terminal-search-input')), findsNothing);
      await chord(tester, LogicalKeyboardKey.keyB, shift: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await chord(tester, LogicalKeyboardKey.keyC, shift: false);
      expect(sent, contains('\x03'));
      await chord(tester, LogicalKeyboardKey.keyB, shift: false);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2100)),
      );
      await chord(tester, LogicalKeyboardKey.keyF);
      expect(find.byKey(const Key('terminal-search-input')), findsNothing);
      await chord(tester, LogicalKeyboardKey.keyB, shift: false);
      await chord(tester, LogicalKeyboardKey.keyF);
      expect(find.byKey(const Key('terminal-search-input')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('file filter and clear use custom keys and keep text editing', (
    tester,
  ) async {
    final files = await mount(tester);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.appearance.value = const AppearanceSettings(
      shortcuts: {
        'files-filter': {
          'chords': ['Ctrl', 'G'],
        },
        'files-clear-filter': {
          'chords': ['F4'],
        },
      },
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      localizedTestApp(
        theme: salpTheme(),
        home: Scaffold(
          body: SftpView(session: files, repository: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final filter = find.byKey(const Key('sftp-filter'));
    await tester.enterText(filter, 'alpha');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await chord(tester, LogicalKeyboardKey.keyG, shift: false);
    final input = tester.widget<TextField>(filter);
    expect(input.focusNode!.hasFocus, isTrue);
    await chord(tester, LogicalKeyboardKey.keyA, shift: false);
    expect(
      input.controller!.selection,
      const TextSelection(baseOffset: 0, extentOffset: 5),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(input.controller!.text, 'alpha');
    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await tester.pumpAndSettle();
    expect(input.controller!.text, isEmpty);
    expect(find.text('beta.txt'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'local file rebindings open folders, navigate history and refresh fixtures',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'salp-shortcut-files-',
      );
      final child = Directory('${directory.path}/child')..createSync();
      addTearDown(() => directory.deleteSync(recursive: true));
      final files = await mount(tester);
      await tester.runAsync(() => files.local.open(directory.path));
      files.browser.pane = SftpPane.local;
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        shortcuts: {
          'files-open': {
            'chords': ['F6'],
          },
          'files-parent': {
            'chords': ['F7'],
          },
          'files-back': {
            'chords': ['F8'],
          },
          'files-forward': {
            'chords': ['F9'],
          },
          'files-refresh': {
            'chords': ['F10'],
          },
        },
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        localizedTestApp(
          theme: salpTheme(),
          home: Scaffold(
            body: SftpView(session: files, repository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('sftp-local-entry-${child.path}'));
      await tester.tap(find.descendant(of: row, matching: find.text('child')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(files.local.path, directory.path);
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.f6);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(files.local.path, child.path);
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.f7);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(files.local.path, directory.path);
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.f8);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(files.local.path, child.path);
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.f9);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(files.local.path, directory.path);
      File('${directory.path}/added.txt').writeAsStringSync('fixture');
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.f10);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(find.text('added.txt'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
