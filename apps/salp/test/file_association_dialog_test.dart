import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/file_associations_dialog.dart';

import 'key_library_ui_test.dart' show pumpCommitted;

void main() {
  for (final width in [1280.0, 390.0]) {
    testWidgets(
      'configure, cancel, restore and remove associations at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        late Directory directory;
        late Repository repo;
        await tester.runAsync(() async {
          directory = await Directory.systemTemp.createTemp(
            'salp-association-ui-',
          );
          repo = Repository(directory, Uint8List(32));
        });
        addTearDown(() => directory.deleteSync(recursive: true));
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: salpLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: salpTheme(brightness: Brightness.light),
            home: Scaffold(body: FileAssociationsDialog(repository: repo)),
          ),
        );
        await tester.tap(find.byKey(const Key('association-add')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('association-extension')),
          'TXT',
        );
        await tester.enterText(
          find.byKey(const Key('association-executable')),
          '/opt/Editor One',
        );
        await tester.enterText(
          find.byKey(const Key('association-arguments')),
          '--new-window\n{file}',
        );
        await tester.tap(find.byKey(const Key('association-save')));
        await pumpCommitted(tester, () => repo.fileAssociations.isNotEmpty);
        await tester.pumpAndSettle();
        expect(find.text('.txt'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('association-edit-.txt')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('association-executable')),
          '/opt/changed',
        );
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(repo.fileAssociations.single.executable, '/opt/Editor One');
        await tester.tap(find.byKey(const ValueKey('association-edit-.txt')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('association-executable')),
          '/opt/retry',
        );
        await tester.runAsync(
          () => Directory('${directory.path}/vault.pending').create(),
        );
        await tester.tap(find.byKey(const Key('association-save')));
        await pumpCommitted(
          tester,
          () => find.textContaining('输入和原配置').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('association-executable')),
              )
              .controller!
              .text,
          '/opt/retry',
        );
        expect(repo.fileAssociations.single.executable, '/opt/Editor One');
        await tester.runAsync(
          () => Directory('${directory.path}/vault.pending').delete(),
        );
        await tester.tap(find.byKey(const Key('association-save')));
        await pumpCommitted(
          tester,
          () => repo.fileAssociations.single.executable == '/opt/retry',
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final reopened = Repository(directory, repo.key);
          await reopened.load();
          expect(reopened.fileAssociations.single.executable, '/opt/retry');
        });
        await tester.tap(find.byKey(const ValueKey('association-delete-.txt')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '确认'));
        await pumpCommitted(tester, () => repo.fileAssociations.isEmpty);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
