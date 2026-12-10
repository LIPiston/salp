import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/scripts_panel.dart';

import 'key_library_ui_test.dart' show pumpCommitted;

Widget panel(Repository repo, List<ScriptTarget> targets) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: ScriptsPanel(repository: repo, targets: targets),
  ),
);

void main() {
  Future<Repository> savedPanel(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final directory = Directory.systemTemp.createTempSync('salp-script-save-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    repo.snippets['ops/a'] = 'original script';
    await tester.runAsync(repo.save);
    await tester.pumpWidget(panel(repo, const []));
    await tester.tap(find.byKey(const ValueKey('script-card-ops/a')));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets(
    'rename moves one encrypted script and refreshes the saved baseline',
    (tester) async {
      final repo = await savedPanel(tester);
      await tester.enterText(
        find.byKey(const Key('script-name')),
        'ops/renamed',
      );
      await tester.enterText(
        find.byKey(const Key('script-body')),
        'printf durable_script',
      );
      await tester.tap(find.byKey(const Key('script-save')));
      await pumpCommitted(
        tester,
        () => repo.snippets.containsKey('ops/renamed'),
      );
      expect(repo.snippets, {'ops/renamed': 'printf durable_script'});
      final reopened = Repository(repo.directory, Uint8List(32));
      await tester.runAsync(reopened.load);
      expect(reopened.snippets, repo.snippets);
      expect(
        latin1.decode(
          File('${repo.directory.path}/vault.salp').readAsBytesSync(),
        ),
        isNot(contains('durable_script')),
      );
      expect(
        repo.syncEntries()['snippet:ops/renamed'],
        'printf durable_script',
      );
      await tester.tap(find.byKey(const Key('script-editor-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('script-editor')), findsNothing);
      expect(find.text('放弃未保存的脚本？'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final failure in ['stale', 'write', 'lock', 'utf8']) {
    testWidgets('$failure save preserves the draft and last committed disk', (
      tester,
    ) async {
      final repo = await savedPanel(tester);
      final content = failure == 'utf8'
          ? List.filled(22000, '中').join()
          : 'unsaved change';
      await tester.enterText(find.byKey(const Key('script-body')), content);
      if (failure == 'stale') {
        await tester.runAsync(
          () =>
              repo.update((draft) => draft.snippets['ops/a'] = 'remote change'),
        );
      } else if (failure == 'write') {
        Directory('${repo.directory.path}/vault.pending').createSync();
      } else if (failure == 'lock') {
        repo.locked = true;
        repo.epoch++;
        repo.locked = false;
      }
      await tester.tap(find.byKey(const Key('script-save')));
      await pumpCommitted(
        tester,
        () => find.byKey(const Key('script-message')).evaluate().isNotEmpty,
      );
      final expected = failure == 'stale' ? 'remote change' : 'original script';
      expect(repo.snippets, {'ops/a': expected});
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-body')))
            .controller!
            .text,
        content,
      );
      final reopened = Repository(repo.directory, Uint8List(32));
      await tester.runAsync(reopened.load);
      expect(reopened.snippets, {'ops/a': expected});
      expect(find.text('已保存脚本'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('search and resize keep a new draft until close is confirmed', (
    tester,
  ) async {
    final repo = await savedPanel(tester);
    await tester.tap(find.byKey(const Key('script-editor-close')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('script-search')), 'none');
    await tester.tap(find.byKey(const Key('script-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('script-name')), 'new draft');
    await tester.enterText(
      find.byKey(const Key('script-body')),
      'echo retained',
    );
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('script-name')))
          .controller!
          .text,
      'new draft',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('script-body')))
          .controller!
          .text,
      'echo retained',
    );
    await tester.tap(find.byKey(const Key('script-editor-close')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('script-editor')), findsOneWidget);
    await tester.tap(find.byKey(const Key('script-editor-close')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('script-search')))
          .controller!
          .text,
      'none',
    );
    expect(repo.snippets, {'ops/a': 'original script'});
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('switching scripts asks before discarding an unsaved draft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    repo.snippets.addAll({'ops/a': 'echo a', 'ops/b': 'echo b'});
    await tester.pumpWidget(panel(repo, const []));
    await tester.tap(find.text('ops/a'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('script-body')),
      'unsaved draft',
    );
    await tester.tap(find.text('ops/b'));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的脚本？'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('script-body')))
          .controller!
          .text,
      'unsaved draft',
    );
    expect(repo.snippets['ops/a'], 'echo a');
    await tester.tap(find.text('ops/b'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('script-body')))
          .controller!
          .text,
      'echo b',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('renaming cannot overwrite another saved script', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final directory = Directory.systemTemp.createTempSync(
      'salp-script-collision-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    repo.snippets.addAll({'ops/a': 'echo a', 'ops/b': 'echo b'});
    await tester.pumpWidget(panel(repo, const []));
    await tester.tap(find.text('ops/a'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('script-name')), 'ops/b');
    await tester.ensureVisible(find.text('保存脚本'));
    await tester.tap(find.text('保存脚本'));
    await pumpCommitted(
      tester,
      () =>
          find.text('已保存脚本').evaluate().isNotEmpty ||
          find.text('该名称已存在，请使用其他名称。').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(repo.snippets, {'ops/a': 'echo a', 'ops/b': 'echo b'});
    expect(find.text('该名称已存在，请使用其他名称。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'deleting after renaming the name field removes the selected script only',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-scripts-delete-'),
      ))!;
      addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
      final repo = (await tester.runAsync(
        () async => Repository(dir, Uint8List(32)),
      ))!;
      repo.snippets['ops/a'] = 'echo a';
      repo.snippets['ops/b'] = 'echo b';
      await tester.pumpWidget(panel(repo, const []));
      await tester.tap(find.byKey(const ValueKey('script-card-ops/a')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-name')))
            .controller!
            .text,
        'ops/a',
      );

      // The name field is editable. Deleting must still target the script
      // that is actually selected, not whatever text was typed afterwards.
      await tester.enterText(find.byKey(const Key('script-name')), 'ops/b');
      await tester.tap(find.byKey(const Key('script-delete')));
      await tester.pumpAndSettle();
      expect(find.textContaining('删除 ops/a？'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await pumpCommitted(tester, () => !repo.snippets.containsKey('ops/a'));
      await tester.pumpAndSettle();

      expect(repo.snippets.containsKey('ops/a'), false);
      expect(repo.snippets['ops/b'], 'echo b');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('reordering targets keeps the originally selected session', (
    tester,
  ) async {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    final first = TerminalSession('会话 A')..connected = true;
    final second = TerminalSession('会话 B')..connected = true;
    final pastes = <String>[];
    first.terminal.onOutput = (text) => pastes.add('A:$text');
    second.terminal.onOutput = (text) => pastes.add('B:$text');
    ScriptTarget targetA() => ScriptTarget(label: '会话 A', session: first);
    ScriptTarget targetB() => ScriptTarget(label: '会话 B', session: second);

    await tester.pumpWidget(panel(repo, [targetA(), targetB()]));
    await tester.tap(find.byKey(const Key('script-new')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byType(DropdownButtonFormField<TerminalSession>),
    );
    await tester.tap(
      find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('会话 A').last);
    await tester.pumpAndSettle();

    // A tab close/reorder rebuilds the target list with fresh wrappers but the
    // same session objects. The selection must follow the session, not an index.
    await tester.pumpWidget(panel(repo, [targetB(), targetA()]));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('script-body')), 'uptime');
    await tester.ensureVisible(find.byKey(const Key('script-paste')));
    await tester.tap(find.widgetWithText(FilledButton, '粘贴到所选会话'));
    await tester.pumpAndSettle();

    expect(pastes, ['A:uptime']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'removing the selected target clears it and blocks paste without throwing',
    (tester) async {
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      final first = TerminalSession('会话 A')..connected = true;
      final second = TerminalSession('会话 B')..connected = true;
      final pastes = <String>[];
      first.terminal.onOutput = (text) => pastes.add('A:$text');
      second.terminal.onOutput = (text) => pastes.add('B:$text');
      ScriptTarget targetA() => ScriptTarget(label: '会话 A', session: first);
      ScriptTarget targetB() => ScriptTarget(label: '会话 B', session: second);

      await tester.pumpWidget(panel(repo, [targetA(), targetB()]));
      await tester.tap(find.byKey(const Key('script-new')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<TerminalSession>),
      );
      await tester.tap(
        find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('会话 A').last);
      await tester.pumpAndSettle();

      await tester.pumpWidget(panel(repo, [targetB()]));
      await tester.pumpAndSettle();
      final field = tester.state<FormFieldState<TerminalSession>>(
        find.byType(DropdownButtonFormField<TerminalSession>),
      );
      expect(field.value, isNull);
      await tester.enterText(find.byKey(const Key('script-body')), 'uptime');
      await tester.ensureVisible(find.byKey(const Key('script-paste')));
      await tester.tap(find.widgetWithText(FilledButton, '粘贴到所选会话'));
      await tester.pumpAndSettle();

      expect(find.text('请选择已连接的终端会话'), findsOneWidget);
      expect(pastes, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
