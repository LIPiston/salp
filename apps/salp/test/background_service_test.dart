import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:salp/core/background_service.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/background_settings.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'settings_workspace_test.dart' show setup;
import 'support/localized_app.dart';

class DeferredImagePicker extends FilePickerPlatform {
  final result = Completer<PlatformFile?>();
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) => result.future;
}

final class SelectedImage extends PlatformFile {
  SelectedImage(this.bytes);
  final Uint8List bytes;
  @override
  Uri get uri => Uri.file('/fixture/background.png');
  @override
  String get name => 'background.png';
  @override
  int lengthSync() => bytes.length;
  @override
  Future<int> length() async => bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
  @override
  Never get xFile => throw UnimplementedError();
}

void main() {
  setUp(() => HttpOverrides.global = null);
  testWidgets('clearing a background invalidates an open local image picker', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('salp-image-picker-');
    final repo = Repository(dir, Uint8List(32));
    final picker = (await tester.runAsync(() async => DeferredImagePicker()))!;
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = picker;
    addTearDown(() {
      FilePickerPlatform.instance = previous;
      dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BackgroundSettingsPanel(repository: repo),
          ),
        ),
      ),
    );
    final choose = tester
        .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '选择本机图片'))
        .onPressed!;
    final clear = tester
        .widget<TextButton>(find.widgetWithText(TextButton, '移除背景'))
        .onPressed!;
    await tester.runAsync(() async {
      final pending = (choose as dynamic)() as Future<void>;
      await (clear as dynamic)();
      picker.result.complete(
        SelectedImage(
          base64.decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
        ),
      );
      await pending;
    });
    await tester.pumpAndSettle();
    expect(repo.appearance.value.background.enabled, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'URL cache is atomic, bounded and invalidated by clear and lock',
    (tester) async {
      await tester.runAsync(() async {
        final dir = Directory.systemTemp.createTempSync('salp-bg-');
        final repo = Repository(dir, Uint8List(32));
        final service = BackgroundService(repo);
        final png = base64.decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        );
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final waiting = <HttpResponse>[];
        server.listen((request) {
          if (request.uri.path == '/slow') {
            waiting.add(request.response);
            return;
          }
          if (request.uri.path == '/large') {
            request.response.contentLength = BackgroundService.maxBytes + 1;
            request.response.add(Uint8List(BackgroundService.maxBytes + 1));
          } else {
            request.response.add(
              request.uri.path == '/html'
                  ? utf8.encode('<html>no</html>')
                  : png,
            );
          }
          unawaited(
            request.response.close().catchError((Object _) => request.response),
          );
        });
        final base = 'http://127.0.0.1:${server.port}';
        try {
          await service.fromUrl('$base/ok');
          final original = repo.appearance.value.background;
          expect(service.file(original.file!).readAsBytesSync(), png);
          await expectLater(
            service.fromUrl('$base/html'),
            throwsFormatException,
          );
          await expectLater(
            service.fromUrl('$base/large'),
            throwsFormatException,
          );
          expect(repo.appearance.value.background, original);
          final loaded = Repository(dir, Uint8List(32));
          await loaded.load();
          expect(loaded.appearance.value.background, original);
          final pending = service.fromUrl('$base/slow');
          final failed = expectLater(pending, throwsA(anything));
          while (waiting.isEmpty) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
          await service.clear();
          await failed;
          expect(repo.appearance.value.background.enabled, isFalse);
          expect(service.file(original.file!).existsSync(), isFalse);
          final stale = service.fromUrl('$base/slow');
          final staleFailed = expectLater(stale, throwsA(anything));
          while (waiting.length < 2) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
          repo.locked = true;
          repo.epoch++;
          waiting.last.add(png);
          await waiting.last.close();
          await staleFailed;
          expect(repo.appearance.value.background.enabled, isFalse);
        } finally {
          service.invalidate();
          await server.close(force: true);
          dir.deleteSync(recursive: true);
        }
      });
    },
  );
  testWidgets(
    'appearance offers a local file and an explicit online URL action',
    (tester) async {
      await setup(tester);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('background-url')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('background-url')));
      expect(find.text('选择本机图片'), findsOneWidget);
      expect(find.text('应用在线图片'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
