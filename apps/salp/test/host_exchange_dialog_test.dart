import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/platform_files.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/host_exchange.dart';
import 'package:salp/ui/app_theme.dart';

import 'host_exchange_test.dart' show fixture;
import 'support/localized_app.dart';

final class _ChosenFile extends PlatformFile {
  _ChosenFile(this.file);
  final File file;
  @override
  Uri get uri => file.uri;
  @override
  String get name => file.uri.pathSegments.last;
  @override
  int? lengthSync() => file.lengthSync();
  @override
  Future<int?> length() => file.length();
  @override
  Future<Uint8List> readAsBytes() => file.readAsBytes();
  @override
  Stream<Uint8List> readAsByteStream() =>
      file.openRead().map(Uint8List.fromList);
  @override
  Never get xFile => throw UnimplementedError();
}

class _SelectedImport extends FilePickerPlatform {
  _SelectedImport(this.directory);
  final Directory directory;
  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => directory.uri;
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
  }) async => _ChosenFile(File('${directory.path}/config'));
}

void main() {
  testWidgets('local file preview is inert and stale apply fails', (
    tester,
  ) async {
    final dir = (await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('salp-exchange-file-');
      await File('${dir.path}/config').writeAsString(jsonEncode(fixture()));
      return dir;
    }))!;
    addTearDown(() => dir.delete(recursive: true));
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _SelectedImport(dir);
    addTearDown(() => FilePickerPlatform.instance = previous);
    final repo = Repository(dir, Uint8List(32));
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showHostExchange(context, repo),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('打开 JSON 文件'));
      for (
        var i = 0;
        i < 100 &&
            tester
                    .widget<FilledButton>(
                      find.byKey(const Key('host-exchange-apply')),
                    )
                    .onPressed ==
                null;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    final apply = find.byKey(const Key('host-exchange-apply'));
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
    expect(repo.hosts, isEmpty);
    repo.locked = true;
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host-exchange-error')), findsOneWidget);
    expect(repo.hosts, isEmpty);
    expect(repo.hostGroups, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'preview, edit invalidation and apply at $width $brightness',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final dir = (await tester.runAsync(
            () => Directory.systemTemp.createTemp('salp-exchange-ui-'),
          ))!;
          addTearDown(() => dir.delete(recursive: true));
          final repo = Repository(dir, Uint8List(32));
          await tester.pumpWidget(
            localizedTestApp(
              locale: width == 390 ? const Locale('zh') : const Locale('en'),
              theme: salpTheme(brightness: brightness),
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showHostExchange(context, repo),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          final apply = find.byKey(const Key('host-exchange-apply'));
          final input = find.byKey(const Key('host-exchange-input'));
          final preview = find.byKey(const Key('host-exchange-preview'));
          expect(tester.widget<FilledButton>(apply).onPressed, isNull);
          await tester.tap(preview);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('host-exchange-error')), findsOneWidget);
          final data = fixture();
          data['hosts'][1]['name'] = List.filled(40, 'Very long 主机 ').join();
          await tester.enterText(input, jsonEncode(data));
          await tester.tap(preview);
          await tester.pumpAndSettle();
          expect(repo.hosts, isEmpty);
          expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
          expect(tester.takeException(), isNull);
          await tester.enterText(input, '{}');
          await tester.pump();
          expect(tester.widget<FilledButton>(apply).onPressed, isNull);
          await tester.enterText(input, jsonEncode(fixture()));
          await tester.ensureVisible(preview);
          await tester.tap(preview);
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            await tester.tap(apply);
            for (var i = 0; i < 300 && repo.hosts.isEmpty; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
              await tester.pump();
            }
          });
          await tester.pumpAndSettle();
          expect(repo.hosts, hasLength(2));
          expect(repo.credentials, isEmpty);
          expect(find.byKey(const Key('host-exchange-status')), findsOneWidget);
          expect(tester.widget<FilledButton>(apply).onPressed, isNull);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'export writes safe local JSON through platform file integration',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-exchange-export-'),
      ))!;
      addTearDown(() => dir.delete(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      Uint8List? saved;
      PlatformFiles.saveFileOverrideForTesting =
          ({required fileName, required bytes, required mimeType}) async {
            expect(fileName, 'salp-hosts.json');
            expect(mimeType, 'application/json');
            saved = bytes;
            return Uri.file('${dir.path}/salp-hosts.json');
          };
      addTearDown(() => PlatformFiles.saveFileOverrideForTesting = null);
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showHostExchange(context, repo),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('host-exchange-export')));
      await tester.pumpAndSettle();
      final json = jsonDecode(utf8.decode(saved!));
      expect(json['format'], 'salp-hosts');
      expect(json['hosts'], isEmpty);
      expect(find.byKey(const Key('host-exchange-status')), findsOneWidget);
    },
  );
}
