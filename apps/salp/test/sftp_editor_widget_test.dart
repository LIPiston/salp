import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/sftp_browser_state.dart';
import 'package:salp/core/sftp_editor.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/sftp_editor_dialog.dart';
import 'package:salp/ui/sftp_view.dart';

import 'support/sftp_editor_memory.dart';

class _EditorSession extends SftpSession {
  _EditorSession(this.memory)
    : super(
        Host(id: 'editor', name: 'Editor', address: 'fixture.invalid'),
        local: LocalBrowser()..initialized = true,
      ) {
    connecting = false;
    directoryReady = true;
    browser.pane = SftpPane.remote;
    entries = [
      SftpName(
        filename: 'code.dart',
        longname: '',
        attr: memory.remote.attributes,
      ),
    ];
  }
  final EditorMemoryClient memory;
  @override
  bool get available => !locked && !closed;
  @override
  SftpEditorFile editorFile(SftpName entry) => memory.editor();
}

void main() {
  Future<_EditorSession> mount(
    WidgetTester tester,
    EditorMemoryClient memory, {
    double width = 1100,
    Brightness brightness = Brightness.dark,
    String locale = 'en',
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _EditorSession(memory);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: salpLocalizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: salpTheme(brightness: brightness),
        home: Scaffold(body: SftpView(session: session)),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('sftp-entry-Y29kZS5kYXJ0'));
    await tester.tap(
      find.descendant(of: row, matching: find.byType(PopupMenuButton<String>)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(locale == 'zh' ? '编辑 / 预览' : 'Edit / preview'));
    await tester.pumpAndSettle();
    expect(find.byType(SftpEditorDialog), findsOneWidget);
    return session;
  }

  final editorText = find.byKey(const ValueKey('sftp-editor-text'));
  final save = find.byKey(const ValueKey('sftp-editor-save'));

  testWidgets(
    'SFTP entry opens editor; syntax, keyboard save and unsaved close work',
    (tester) async {
      final memory = EditorMemoryClient('const value = "old";\r\n');
      await mount(tester, memory);
      final controller =
          tester.widget<TextField>(editorText).controller!
              as SftpCodeController;
      final span = controller.buildTextSpan(
        context: tester.element(editorText),
        style: const TextStyle(),
        withComposing: false,
      );
      expect(span.toPlainText(), controller.text);
      expect(
        span.children!
            .whereType<TextSpan>()
            .where((s) => s.style?.color != null)
            .length,
        greaterThan(1),
      );
      await tester.enterText(editorText, 'const value = "中文";\r\n');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(utf8.decode(memory.remote.bytes), 'const value = "中文";\r\n');
      expect(find.text('Saved to remote'), findsOneWidget);
      await tester.enterText(editorText, 'unsaved');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(
        find.text('Discard your changes and close this file?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(controller.text, 'unsaved');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard changes'));
      await tester.pumpAndSettle();
      expect(find.byType(SftpEditorDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'conflict keeps edits; cancel, reload, checked overwrite and failure are interactive',
    (tester) async {
      final memory = EditorMemoryClient('original');
      await mount(tester, memory, width: 390, brightness: Brightness.light);
      await tester.enterText(editorText, 'mine');
      memory.replace('external');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(editorText).controller!.text, 'mine');
      expect(utf8.decode(memory.remote.bytes), 'external');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(editorText).controller!.text, 'mine');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reload remote'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(editorText).controller!.text, 'external');
      await tester.enterText(editorText, 'my second edit');
      memory.replace('external again');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      memory.replace('changed since prompt');
      await tester.tap(find.text('Overwrite remote'));
      await tester.pumpAndSettle();
      expect(utf8.decode(memory.remote.bytes), 'changed since prompt');
      expect(find.text('Overwrite remote'), findsOneWidget);
      await tester.tap(find.text('Overwrite remote'));
      await tester.pumpAndSettle();
      expect(utf8.decode(memory.remote.bytes), 'my second edit');
      memory.failRename = true;
      await tester.enterText(editorText, 'retained after failure');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.textContaining('Save failed.'), findsOneWidget);
      expect(
        tester.widget<TextField>(editorText).controller!.text,
        'retained after failure',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'narrow Chinese dark editor handles empty, long text and session lock',
    (tester) async {
      final memory = EditorMemoryClient('');
      final session = await mount(tester, memory, width: 360, locale: 'zh');
      expect(find.text('空文件'), findsOneWidget);
      await tester.enterText(
        editorText,
        'const longName = "${'字' * 3000}";\n' * 20,
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      session.setLocked(true);
      await tester.pumpAndSettle();
      expect(editorText, findsNothing);
      expect(save, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'image opens zoomable read-only preview; corrupt and binary files are handled',
    (tester) async {
      final memory = EditorMemoryClient('');
      memory.remote.bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
      );
      await mount(tester, memory, width: 390, brightness: Brightness.light);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(editorText, findsNothing);
      expect(save, findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      memory.remote.bytes = Uint8List.fromList([0, 255, 0]);
      await mount(tester, memory);
      expect(find.textContaining('not a supported UTF-8'), findsOneWidget);
      expect(editorText, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
