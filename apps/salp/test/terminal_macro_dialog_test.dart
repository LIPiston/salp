import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/connection.dart';

import 'package:salp/core/repository.dart';
import 'package:salp/ui/snippets_dialog.dart';
import 'package:salp/ui/terminal_macro.dart';

import 'support/localized_app.dart';

void main() {
  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'local recording captures edits only when armed; preview and cancel send nothing',
    (tester) async {
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      final sent = <int>[];
      final session = TerminalSession('fixture')..connected = true;
      session.setWriterForTesting((bytes, authorize) async {
        authorize();
        sent.addAll(bytes);
      });
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: SnippetsDialog(repository: repo, session: session),
          ),
        ),
      );
      await tap(tester, '终端宏');
      final composer = find.byKey(const ValueKey('macro-composer'));
      await tester.ensureVisible(composer);
      await tester.enterText(composer, 'not recorded');
      await tester.pump();
      expect(find.text('尚未编写宏输入'), findsOneWidget);
      await tap(tester, '开始录制');
      expect(find.text('正在录制本地输入'), findsOneWidget);
      await tester.ensureVisible(composer);
      await tester.enterText(composer, 'abc');
      await tester.enterText(composer, 'ab');
      await tester.enterText(composer, 'ab\n');
      await tester.pump();
      expect(sent, isEmpty);
      expect(find.text('ab'), findsNothing);
      expect(find.text('abc⟨⌫⟩⟨Enter⟩\n'), findsOneWidget);
      await tap(tester, '停止录制');
      await tap(tester, '预览播放…');
      expect(find.text('确认播放终端宏'), findsOneWidget);
      expect(sent, isEmpty);
      await tap(tester, '取消');
      expect(sent, isEmpty);
      await tap(tester, '预览播放…');
      await tap(tester, '发送宏');
      expect(sent, [97, 98, 99, 127, 13]);
      await tester.pumpWidget(const SizedBox());
      await session.close();
    },
  );

  for (final revoke in ['session', 'repository', 'input']) {
    testWidgets('confirmation rechecks $revoke authority', (tester) async {
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.snippets['macro'] = TerminalMacro.encode('echo danger\r');
      final sent = <int>[];
      final session = TerminalSession('fixture')..connected = true;
      session.setWriterForTesting((bytes, authorize) async {
        authorize();
        sent.addAll(bytes);
      });
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: SnippetsDialog(repository: repo, session: session),
          ),
        ),
      );
      await tap(tester, 'macro');
      await tap(tester, '预览播放…');
      if (revoke == 'session') session.input.invalidate();
      if (revoke == 'repository') repo.epoch++;
      if (revoke == 'input') session.input.lock();
      await tap(tester, '发送宏');
      expect(sent, isEmpty);
      expect(find.text('会话不可用，请重新连接后打开片段'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await session.close();
    });
  }

  testWidgets('manual macro saves through the snippet vault and reloads', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-macro-test-');
    final repo = Repository(directory, Uint8List(32));
    final session = TerminalSession('fixture');
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: SnippetsDialog(repository: repo, session: session),
        ),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextField, '分组 / 名称'),
      'local / macro',
    );
    await tap(tester, '终端宏');
    final composer = find.byKey(const ValueKey('macro-composer'));
    await tester.ensureVisible(composer);
    await tester.enterText(composer, 'echo 本地');
    await tap(tester, '追加文本');
    await tap(tester, '回车');
    await tester.runAsync(() async {
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '保存片段'))
          .onPressed!();
      for (var i = 0; i < 100 && repo.snippets.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(TerminalMacro.decode(repo.snippets['local / macro']!), 'echo 本地\r');
    expect(File('${directory.path}/vault.salp').existsSync(), isTrue);
    await tap(tester, '清空宏');
    final chip = find.widgetWithText(ActionChip, 'local / macro');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('echo 本地⟨Enter⟩\n'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await session.close();
    directory.deleteSync(recursive: true);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'narrow $brightness local macro controls and long preview remain accessible',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = Repository(Directory.systemTemp, Uint8List(32));
        repo.snippets['long macro name ${'x' * 80}'] = TerminalMacro.encode(
          'echo ${'长' * 200}\r',
        );
        final session = TerminalSession('fixture');
        await tester.pumpWidget(
          localizedTestApp(
            locale: const Locale('en'),
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: SnippetsDialog(repository: repo, session: session),
            ),
          ),
        );
        await tap(tester, 'long macro name ${'x' * 80}');
        expect(find.text('echo ${'长' * 200}⟨Enter⟩\n'), findsOneWidget);
        await tap(tester, 'Clear macro');
        expect(find.text('No input composed yet'), findsOneWidget);
        await tap(tester, 'Start recording');
        await tap(tester, 'Stop recording');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await session.close();
      },
    );
  }
}
