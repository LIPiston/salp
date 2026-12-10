import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';

import 'settings_workspace_test.dart' show setup;

final class _HistoryFile extends PlatformFile {
  _HistoryFile(this.file);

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

final class _HistoryPicker extends FilePickerPlatform {
  _HistoryPicker(this.file);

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
  }) async => _HistoryFile(file);
}

Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
  await tester.runAsync(() async {
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (!condition() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

Future<void> tapSetting(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  testWidgets(
    'terminal settings import local history and persist preferences',
    (tester) async {
      final historyDirectory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-shell-history-'),
      );
      final historyFile = File('${historyDirectory!.path}/.bash_history');
      await tester.runAsync(
        () => historyFile.writeAsString(
          'echo imported\n: 1700000000:0;git status\n',
        ),
      );
      final previousPicker = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _HistoryPicker(historyFile);
      addTearDown(() async {
        FilePickerPlatform.instance = previousPicker;
        await tester.runAsync(() => historyDirectory.delete(recursive: true));
      });

      final repo = await setup(tester);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-terminal')));
      await tester.pumpAndSettle();

      await tapSetting(tester, const Key('terminal-import-history'));
      await waitFor(tester, () => repo.appearance.value.importShellHistory);
      final revisionBeforeImport = repo.revision.value;
      await tester.ensureVisible(
        find.byKey(const Key('terminal-import-history-button')),
      );
      expect(
        find.byKey(const Key('terminal-import-history-button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('terminal-import-history-button')));
      await waitFor(
        tester,
        () =>
            repo.appearance.value.shellHistory.isNotEmpty &&
            repo.revision.value > revisionBeforeImport,
      );
      expect(repo.appearance.value.shellHistory, [
        'git status',
        'echo imported',
      ]);
      expect(
        repo.appearance.value.autocompleteMode,
        TerminalAutocomplete.shellHistory,
      );
      expect(find.byKey(const Key('terminal-history-count')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('terminal switches persist their Termius-like behavior choices', (
    tester,
  ) async {
    final repo = await setup(tester);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-terminal')));
    await tester.pumpAndSettle();

    await tapSetting(tester, const Key('terminal-autoreconnect'));
    await waitFor(tester, () => repo.appearance.value.autoReconnect);
    await tapSetting(tester, const Key('terminal-copy-on-select'));
    await waitFor(tester, () => repo.appearance.value.copyOnSelect);
    await tapSetting(tester, const Key('terminal-right-click-paste'));
    await waitFor(tester, () => repo.appearance.value.rightClickPaste);
    await tapSetting(tester, const Key('terminal-bell-sound'));
    await waitFor(tester, () => repo.appearance.value.bellSound);
    await tapSetting(tester, const Key('terminal-bright-bold'));
    await waitFor(tester, () => repo.appearance.value.brightBold);

    expect(repo.appearance.value.autoReconnect, isTrue);
    expect(repo.appearance.value.copyOnSelect, isTrue);
    expect(repo.appearance.value.rightClickPaste, isTrue);
    expect(repo.appearance.value.bellSound, isTrue);
    expect(repo.appearance.value.brightBold, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
