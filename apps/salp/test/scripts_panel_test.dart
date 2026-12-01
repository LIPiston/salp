import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/scripts_panel.dart';

class _ObservingRepository extends Repository {
  _ObservingRepository(super.directory, super.key);
  Completer<void>? updateDone;

  @override
  Future<void> update(
    void Function(Repository draft) change, {
    int? authority,
    void Function()? authorize,
  }) {
    final done = Completer<void>();
    updateDone = done;
    final result = super.update(
      change,
      authority: authority,
      authorize: authorize,
    );
    result.whenComplete(done.complete);
    return result;
  }
}

Widget panel(Repository repo, List<ScriptTarget> targets) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: ScriptsPanel(repository: repo, targets: targets),
  ),
);

void main() {
  testWidgets(
    'deleting after renaming the name field removes the selected script only',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-scripts-delete-'),
      ))!;
      addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
      final repo = (await tester.runAsync(
        () async => _ObservingRepository(dir, Uint8List(32)),
      ))!;
      repo.snippets['ops/a'] = 'echo a';
      repo.snippets['ops/b'] = 'echo b';
      await tester.pumpWidget(panel(repo, const []));
      await tester.tap(find.widgetWithText(ActionChip, 'ops/a'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-name')))
            .controller!
            .text,
        'ops/a',
      );

      // The name field is editable. Deleting must still target the chip/script
      // that is actually selected, not whatever text was typed afterwards.
      await tester.enterText(find.byKey(const Key('script-name')), 'ops/b');
      final delete = tester.widget<TextButton>(
        find.widgetWithText(TextButton, '删除脚本'),
      );
      // Invoke the real button callback inside runAsync so the repository's
      // write future is created in the real zone; await its completion latch
      // instead of sleeping for an arbitrary duration.
      await tester.runAsync(() async {
        delete.onPressed!();
        await repo.updateDone!.future;
      });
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
      await tester.tap(find.widgetWithText(FilledButton, '粘贴到所选会话'));
      await tester.pumpAndSettle();

      expect(find.text('请选择已连接的终端会话'), findsOneWidget);
      expect(pastes, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
