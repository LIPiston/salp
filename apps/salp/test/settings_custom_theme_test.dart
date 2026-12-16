import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/custom_theme.dart';
import 'package:salp/core/platform_files.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'settings_appearance_test.dart'
    show useSurface, openSettings, openSection;

final class _ThemeFile extends PlatformFile {
  _ThemeFile(this.file);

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

final class _ThemePicker extends FilePickerPlatform {
  _ThemePicker(this.file);

  final File file;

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
  }) async => _ThemeFile(file);
}

Future<void> click(
  WidgetTester tester,
  String key, {
  bool Function()? until,
}) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.runAsync(() async {
    await tester.tap(finder);
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.pump();
    final done =
        until?.call() ??
        tester
                .widget<OutlinedButton>(find.byKey(const Key('theme-import')))
                .onPressed !=
            null;
    if (done) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [const Size(1440, 900), const Size(390, 844)]) {
    for (final mode in [AppearanceThemeMode.dark, AppearanceThemeMode.light]) {
      testWidgets(
        'custom theme imports, applies, exports and persists at $size $mode',
        (tester) async {
          await useSurface(tester, size);
          final directory = Directory.systemTemp.createTempSync(
            'salp-custom-theme-',
          );
          addTearDown(() => directory.deleteSync(recursive: true));
          final repository = Repository(directory, Uint8List(32));
          final original = AppearanceSettings(
            themeMode: mode,
            language: 'zh',
            uiFontSize: 16,
            terminalFontSize: 19,
            brightBold: true,
          );
          repository.appearance.value = original;
          final base = SalpPalette.exportTheme(
            const AppearanceSettings(preset: AppearancePreset.nord),
          );
          final json = base.toJson();
          json['name'] = '本地主题 Local fixture with a long descriptive name';
          json['dark'] = {...(json['dark']! as Map), 'accent': '#aabbcc'};
          json['light'] = {...(json['light']! as Map), 'accent': '#345678'};
          final custom = CustomTheme.fromJson(json);
          final fixture = File('${directory.path}/theme.json')
            ..writeAsStringSync(jsonEncode(json));
          final previousPicker = FilePickerPlatform.instance;
          FilePickerPlatform.instance = _ThemePicker(fixture);
          addTearDown(() => FilePickerPlatform.instance = previousPicker);
          addTearDown(() => PlatformFiles.saveFileOverrideForTesting = null);
          Uint8List? exported;
          PlatformFiles.saveFileOverrideForTesting =
              ({required fileName, required bytes, required mimeType}) async {
                expect(fileName, 'salp-theme.json');
                expect(mimeType, 'application/json');
                exported = bytes;
                return Uri.file('${directory.path}/export.json');
              };
          await tester.pumpWidget(SalpRepositoryApp(repository: repository));
          await tester.pumpAndSettle();
          await openSettings(tester);
          await openSection(tester, 'appearance');
          await click(tester, 'theme-import');
          expect(
            repository.appearance.value,
            original.copyWith(customTheme: custom),
          );
          expect(find.byKey(const Key('theme-custom-active')), findsOneWidget);
          final brightness = mode == AppearanceThemeMode.dark
              ? Brightness.dark
              : Brightness.light;
          expect(
            Theme.of(tester.element(find.byType(Workbench)))
                .colorScheme
                .primary,
            brightness == Brightness.dark
                ? const Color(0xffaabbcc)
                : const Color(0xff345678),
          );
          await openSection(tester, 'terminal');
          final terminal = tester.widget<TerminalView>(
            find.byKey(const Key('terminal-font-preview')),
          );
          expect(
            terminal.theme.cursor,
            brightness == Brightness.dark
                ? const Color(0xffaabbcc)
                : const Color(0xff345678),
          );
          await openSection(tester, 'appearance');
          await click(tester, 'theme-export');
          expect(
            CustomTheme.fromJson(jsonDecode(utf8.decode(exported!))),
            custom,
          );
          final reopened = Repository(directory, Uint8List(32));
          await tester.runAsync(reopened.load);
          expect(
            reopened.appearance.value,
            original.copyWith(customTheme: custom),
          );
          await click(
            tester,
            'appearance-preset-dracula',
            until: () =>
                repository.appearance.value.preset == AppearancePreset.dracula,
          );
          expect(repository.appearance.value.customTheme, isNull);
          expect(repository.appearance.value.preset, AppearancePreset.dracula);
          expect(repository.appearance.value.uiFontSize, 16);
          expect(find.byKey(const Key('theme-custom-active')), findsNothing);
          for (final preset in [
            AppearancePreset.nord,
            AppearancePreset.catppuccin,
            AppearancePreset.tokyoNight,
            AppearancePreset.gruvbox,
          ]) {
            await click(
              tester,
              'appearance-preset-${preset.name}',
              until: () => repository.appearance.value.preset == preset,
            );
            expect(repository.appearance.value.customTheme, isNull);
            expect(
              Theme.of(tester.element(find.byType(Workbench)))
                  .colorScheme
                  .primary,
              SalpPalette.forPreset(preset, brightness: brightness).accent,
            );
          }

          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    'invalid and oversized JSON and failed writes preserve existing preferences',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final directory = Directory.systemTemp.createTempSync(
        'salp-invalid-theme-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repository = Repository(directory, Uint8List(32));
      final original = const AppearanceSettings(
        preset: AppearancePreset.catppuccin,
      );
      repository.appearance.value = original;
      final fixture = File('${directory.path}/theme.json');
      final previousPicker = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _ThemePicker(fixture);
      addTearDown(() => FilePickerPlatform.instance = previousPicker);
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await openSection(tester, 'appearance');
      for (final invalid in [
        '{',
        '{"format":"salp-theme-v1","preset":"typo"}',
        '{"format":"salp-theme-v1","name":"Broken","dark":{},"light":{}}',
        ' ' * (32 * 1024 + 1),
      ]) {
        fixture.writeAsStringSync(invalid);
        await click(tester, 'theme-import');
        expect(repository.appearance.value, original);
        expect(find.text('无法导入主题 JSON'), findsWidgets);
        ScaffoldMessenger.of(tester.element(find.byType(Workbench)))
            .clearSnackBars();
        await tester.pumpAndSettle();
      }
      fixture.writeAsStringSync(
        jsonEncode(SalpPalette.exportTheme(original).toJson()),
      );
      Directory('${directory.path}/vault.salp').createSync();
      await click(tester, 'theme-import');
      expect(repository.appearance.value, original);
      expect(find.byKey(const Key('theme-custom-active')), findsNothing);
      expect(find.textContaining('未保存'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
