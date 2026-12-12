import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/file_association.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_browser_state.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/sftp_view.dart';

import 'key_library_ui_test.dart' show pumpCommitted;

void main() {
  testWidgets(
    'Open uses the local association, failure keeps the file and text preview works',
    (tester) async {
      tester.view.physicalSize = const Size(800, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Directory dir;
      late Repository repo;
      late File source;
      late File output;
      late File script;
      late LocalBrowser local;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('salp-associated-open-');
        repo = Repository(dir, Uint8List(32));
        source = await File.fromUri(dir.uri.resolve('report ; safe.TXT'))
            .writeAsString('exact text preview');
        output = File('${dir.path}/received.json');
        script = await File('${dir.path}/capture.py').writeAsString(
          // Keep the staged file empty past open()'s launcher check, then
          // publish the result only after its contents have been closed.
          'import json,os,sys,time\n'
          'with open(sys.argv[1]+".pending","w") as captured:\n'
          '    time.sleep(2)\n    captured.write(json.dumps(sys.argv[2:]))\n'
          'os.replace(sys.argv[1]+".pending",sys.argv[1])\n',
        );
        await repo.saveFileAssociation(
          FileAssociation(
            extension: 'txt',
            executable: Platform.isWindows ? 'python' : 'python3',
            arguments: [script.path, output.path],
          ),
          repo.epoch,
        );
        local = LocalBrowser(initialDirectory: dir.path);
        await local.open(dir.path);
      });
      addTearDown(() => dir.deleteSync(recursive: true));
      final files = SftpSession(
        Host(id: 'association', name: 'Association', address: 'example.test'),
        local: local,
      );
      files.browser.pane = SftpPane.local;
      addTearDown(files.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SftpView(session: files, repository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('sftp-local-entry-${source.path}'));
      Future<void> action(String label) async {
        await tester.runAsync(
          () => tester.tap(
            find.descendant(
              of: row,
              matching: find.byType(PopupMenuButton<String>),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() => tester.tap(find.text(label)));
        await tester.pumpAndSettle();
      }

      await action('打开');
      await pumpCommitted(tester, output.existsSync);
      expect(jsonDecode(output.readAsStringSync()), [source.path]);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => repo.saveFileAssociation(
          FileAssociation(extension: 'txt', executable: '/missing/editor'),
          repo.epoch,
        ),
      );
      await action('打开');
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('无法打开应用'), findsOneWidget);
      expect(source.readAsStringSync(), 'exact text preview');
      await action('文本预览');
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('exact text preview'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
