import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/media_preview.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/media_preview.dart';

import 'support/localized_app.dart';
import 'support/media_fixture.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [320.0, 1100.0]) {
      testWidgets(
        'empty preview at $width in $brightness, bilingual close and long title',
        (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final locale = width == 320 ? const Locale('zh') : const Locale('en');
          Future<void>? completion;
          await tester.pumpWidget(
            localizedTestApp(
              locale: locale,
              theme: salpTheme(brightness: brightness),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    completion = showMediaPreview(
                      context,
                      '${'long file name 文件 ' * 30}.pdf',
                      Uint8List(0),
                    );
                  },
                  child: const Text('preview'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('preview'));
          await tester.pumpAndSettle();
          expect(
            find.text(width == 320 ? '文件为空。' : 'This file is empty.'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.byIcon(Icons.close));
          await tester.pumpAndSettle();
          await completion;
          expect(find.byType(MediaPreviewDialog), findsNothing);
        },
      );
    }
  }

  testWidgets('native playback supports stop, replay and close', (
    tester,
  ) async {
    final session = _Player();
    await tester.pumpWidget(
      localizedTestApp(
        home: MediaPreviewDialog(
          filename: 'audio.mp3',
          bytes: Uint8List(10),
          session: session,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 1; i <= 2; i++) {
      await tester.tap(find.text('打开预览'));
      await tester.pump();
      expect(session.starts, i);
      await tester.tap(find.text('停止'));
      await tester.pumpAndSettle();
      expect(session.stops, i);
    }
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
  testWidgets('PDF next, previous and missing page keep last valid image', (
    tester,
  ) async {
    final session = _Pdf();
    await tester.runAsync(() async {
      await session.prepare('two.pdf', previewPdfFixture());
      try {
        for (final i in [1, 2]) {
          session.pages[i] = await session.renderPage(i);
        }
      } finally {
        await session.close();
      }
    });
    session.cached = true;
    await tester.pumpWidget(
      localizedTestApp(
        home: MediaPreviewDialog(
          filename: 'two.pdf',
          bytes: previewPdfFixture(),
          session: session,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('第 1 页'), findsOneWidget);
    await tester.tap(find.byTooltip('下一页'));
    await tester.pumpAndSettle();
    expect(find.text('第 2 页'), findsOneWidget);
    await tester.tap(find.byTooltip('下一页'));
    await tester.pumpAndSettle();
    expect(find.text('第 2 页'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.textContaining('无法预览'), findsOneWidget);
    await tester.tap(find.byTooltip('上一页'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 页'), findsOneWidget);
    expect(find.textContaining('无法预览'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(session.close);
  }, skip: !File('/usr/bin/pdftoppm').existsSync());
}

class _Player extends MediaPreviewSession {
  int starts = 0, stops = 0;
  Completer<void>? active;
  @override
  bool get nativePreview => true;
  @override
  Future<void> prepare(String filename, Uint8List bytes) async {}
  @override
  Future<void> play() {
    starts++;
    active = Completer<void>();
    return active!.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    active!.complete();
  }
}

class _Pdf extends MediaPreviewSession {
  _Pdf() : super(platform: 'linux');
  final pages = <int, Uint8List>{};
  bool cached = false;
  @override
  Future<void> prepare(String filename, Uint8List bytes) async {
    if (!cached) await super.prepare(filename, bytes);
  }

  @override
  Future<Uint8List> renderPage(int page) async {
    if (!cached) return super.renderPage(page);
    if (pages.containsKey(page)) return pages[page]!;
    throw const MediaPreviewException(MediaPreviewFailure.failed);
  }
}
