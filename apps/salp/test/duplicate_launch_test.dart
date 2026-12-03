import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/desktop_tray.dart';
import 'package:salp/core/duplicate_launch.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/vault_cipher.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/duplicate_launch_dialog.dart';
import 'package:window_manager/window_manager.dart';

import 'support/localized_app.dart';

Future<void> writeVault(
  Directory directory,
  Uint8List key,
  Map<String, dynamic> data,
) async {
  final bytes = VaultCipher().seal(
    Uint8List.fromList(utf8.encode(jsonEncode(data))),
    key,
  );
  await File('${directory.path}/vault.salp').writeAsBytes(bytes, flush: true);
}

Future<void> openGeneralSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.tap(find.byKey(const Key('settings-open-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings-section-general')));
  await tester.pumpAndSettle();
}

/// A window fake for exercising the tray orchestration without native code.
class FakeTrayWindow implements TrayWindow {
  FakeTrayWindow({this.visible = false});

  bool visible;
  int showCalls = 0;
  int hideCalls = 0;
  int focusCalls = 0;
  bool closed = false;
  final listeners = <int, FutureOr<void> Function(WindowEvent)>{};
  int _nextListenerId = 1;

  @override
  bool get isVisible => visible;

  @override
  void show() {
    visible = true;
    showCalls++;
  }

  @override
  void hide() {
    visible = false;
    hideCalls++;
  }

  @override
  void focus() => focusCalls++;

  @override
  ListenerId addListener(FutureOr<void> Function(WindowEvent) callback) {
    final id = _nextListenerId++;
    listeners[id] = callback;
    return id;
  }

  @override
  bool removeListener(ListenerId listenerId) =>
      listeners.remove(listenerId) != null;

  @override
  void close() => closed = true;
}

DesktopTrayRuntime runtimeWith(Repository repository, FakeTrayWindow window) {
  final runtime = DesktopTrayRuntime.withWindow(repository, window);
  addTearDown(runtime.dispose);
  return runtime;
}

Future<Directory> createTrayTestDirectory() async {
  final directory = await Directory.systemTemp.createTemp('salp-dup-runtime-');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

void main() {
  test(
    'duplicate launch preference defaults off with no remembered action',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-dup-');
      final key = Uint8List(32);
      try {
        final repository = Repository(directory, key);
        expect(repository.duplicateLaunchRemember, isFalse);
        expect(repository.duplicateLaunchChoice, isNull);

        await writeVault(directory, key, {
          'hosts': <Object>[],
          'credentials': <String, Object>{},
          'knownHosts': <String, String>{},
        });
        await repository.load();
        expect(
          repository.duplicateLaunchRemember,
          isFalse,
          reason: 'a vault without the field must keep prompting',
        );
        expect(repository.duplicateLaunchChoice, isNull);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'duplicate launch choice persists locally and never enters sync entries',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-dup-');
      final key = Uint8List(32);
      try {
        final repository = Repository(directory, key)..snippets['keep'] = 'ok';
        final syncBefore = jsonEncode(repository.syncEntries());
        await repository.update((draft) {
          draft.duplicateLaunchRemember = true;
          draft.duplicateLaunchChoice = DuplicateLaunchChoice.open;
        });

        expect(repository.duplicateLaunchRemember, isTrue);
        expect(repository.duplicateLaunchChoice, DuplicateLaunchChoice.open);
        expect(jsonEncode(repository.syncEntries()), syncBefore);

        final reopened = Repository(directory, key);
        await reopened.load();
        expect(reopened.duplicateLaunchRemember, isTrue);
        expect(reopened.duplicateLaunchChoice, DuplicateLaunchChoice.open);
        expect(jsonEncode(reopened.syncEntries()), syncBefore);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('a remembered action is cleared when remembering is disabled', () async {
    final directory = await Directory.systemTemp.createTemp('salp-dup-');
    final key = Uint8List(32);
    try {
      final repository = Repository(directory, key);
      await repository.update((draft) {
        draft.duplicateLaunchRemember = true;
        draft.duplicateLaunchChoice = DuplicateLaunchChoice.close;
      });
      await repository.update((draft) {
        draft.duplicateLaunchRemember = false;
        draft.duplicateLaunchChoice = null;
      });

      final reopened = Repository(directory, key);
      await reopened.load();
      expect(reopened.duplicateLaunchRemember, isFalse);
      expect(reopened.duplicateLaunchChoice, isNull);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('duplicate launch decisions follow visibility and the saved choice', () {
    expect(
      decideDuplicateLaunch(
        windowVisible: true,
        rememberEnabled: false,
        remembered: null,
      ),
      DuplicateLaunchDecision.focusExisting,
    );
    expect(
      decideDuplicateLaunch(
        windowVisible: true,
        rememberEnabled: true,
        remembered: DuplicateLaunchChoice.close,
      ),
      DuplicateLaunchDecision.focusExisting,
      reason: 'a visible window must never reopen the prompt',
    );
    expect(
      decideDuplicateLaunch(
        windowVisible: false,
        rememberEnabled: false,
        remembered: null,
      ),
      DuplicateLaunchDecision.showDialog,
    );
    expect(
      decideDuplicateLaunch(
        windowVisible: false,
        rememberEnabled: false,
        remembered: DuplicateLaunchChoice.close,
      ),
      DuplicateLaunchDecision.showDialog,
      reason: 'a stale choice must not act while remembering is off',
    );
    expect(
      decideDuplicateLaunch(
        windowVisible: false,
        rememberEnabled: true,
        remembered: null,
      ),
      DuplicateLaunchDecision.showDialog,
      reason: 'remembering without a choice still prompts',
    );
    expect(
      decideDuplicateLaunch(
        windowVisible: false,
        rememberEnabled: true,
        remembered: DuplicateLaunchChoice.close,
      ),
      DuplicateLaunchDecision.hideExisting,
    );
    expect(
      decideDuplicateLaunch(
        windowVisible: false,
        rememberEnabled: true,
        remembered: DuplicateLaunchChoice.open,
      ),
      DuplicateLaunchDecision.showExisting,
    );
  });

  test('unknown stored duplicate launch choices are ignored', () {
    expect(
      duplicateLaunchChoiceFromStorage('open'),
      DuplicateLaunchChoice.open,
    );
    expect(
      duplicateLaunchChoiceFromStorage('close'),
      DuplicateLaunchChoice.close,
    );
    expect(duplicateLaunchChoiceFromStorage(null), isNull);
    expect(duplicateLaunchChoiceFromStorage('future-value'), isNull);
  });

  testWidgets('duplicate launch dialog defaults unchecked and returns open', (
    tester,
  ) async {
    DuplicateLaunchDialogResult? result;
    await tester.pumpWidget(
      localizedTestApp(
        home: Builder(
          builder: (context) => FilledButton(
            key: const Key('open-duplicate-dialog'),
            onPressed: () async {
              result = await showDuplicateLaunchDialog(context);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-duplicate-dialog')));
    await tester.pumpAndSettle();
    expect(find.text('salp 已在运行'), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const Key('duplicate-launch-remember')),
          )
          .value,
      isFalse,
    );

    await tester.tap(find.byKey(const Key('duplicate-launch-remember')));
    await tester.pump();
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const Key('duplicate-launch-remember')),
          )
          .value,
      isTrue,
    );
    await tester.tap(find.byKey(const Key('duplicate-launch-open')));
    await tester.pumpAndSettle();

    expect(result?.choice, DuplicateLaunchChoice.open);
    expect(result?.remember, isTrue);
  });

  testWidgets('duplicate launch dialog closes and hides without remembering', (
    tester,
  ) async {
    DuplicateLaunchDialogResult? result;
    await tester.pumpWidget(
      localizedTestApp(
        home: Builder(
          builder: (context) => FilledButton(
            key: const Key('open-duplicate-dialog'),
            onPressed: () async {
              result = await showDuplicateLaunchDialog(context);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-duplicate-dialog')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('duplicate-launch-close')));
    await tester.pumpAndSettle();

    expect(result?.choice, DuplicateLaunchChoice.close);
    expect(result?.remember, isFalse);
  });

  testWidgets(
    'settings duplicate launch switch clears the remembered action when off',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'salp-dup-settings-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repository = Repository(directory, Uint8List(32));
      await tester.runAsync(
        () => repository.update((draft) {
          draft.duplicateLaunchRemember = true;
          draft.duplicateLaunchChoice = DuplicateLaunchChoice.open;
        }),
      );

      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openGeneralSettings(tester);

      final toggle = find.byKey(
        const Key('settings-duplicate-launch-remember'),
      );
      expect(toggle, findsOneWidget);
      expect(tester.widget<Switch>(toggle).value, isTrue);

      await tester.runAsync(() async {
        await tester.tap(toggle);
        for (var i = 0; i < 200 && repository.duplicateLaunchRemember; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();

      expect(repository.duplicateLaunchRemember, isFalse);
      expect(repository.duplicateLaunchChoice, isNull);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('locked repository persists the duplicate launch preference', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    repository.locked = true;

    await repository.setDuplicateLaunchPreference(
      true,
      DuplicateLaunchChoice.close,
    );

    expect(repository.duplicateLaunchRemember, isTrue);
    expect(repository.duplicateLaunchChoice, DuplicateLaunchChoice.close);

    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.duplicateLaunchRemember, isTrue);
    expect(reopened.duplicateLaunchChoice, DuplicateLaunchChoice.close);
  });

  test('locked repository still rejects ordinary updates', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    repository.locked = true;

    await expectLater(
      repository.update((draft) => draft.closeToTray = true),
      throwsStateError,
    );

    expect(repository.closeToTray, isFalse);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.closeToTray, isFalse);
  });

  test(
    'the duplicate launch preference still respects the epoch guard',
    () async {
      final directory = await createTrayTestDirectory();
      final repository = Repository(directory, Uint8List(32));

      // Capture the epoch for both writes, then change it before the queued
      // transactions run. Both must be rejected even though one skips the lock.
      final ordinary = repository.update((draft) => draft.closeToTray = true);
      final preference = repository.setDuplicateLaunchPreference(
        true,
        DuplicateLaunchChoice.open,
      );
      final ordinaryResult = ordinary.then<Object?>(
        (_) => null,
        onError: (Object error) => error,
      );
      final preferenceResult = preference.then<Object?>(
        (_) => null,
        onError: (Object error) => error,
      );
      repository.epoch = 1;

      expect(await ordinaryResult, isA<StateError>());
      expect(await preferenceResult, isA<StateError>());
      expect(repository.duplicateLaunchRemember, isFalse);
      expect(repository.duplicateLaunchChoice, isNull);
    },
  );

  test('duplicate launch focuses a visible window without prompting', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow(visible: true);
    final runtime = runtimeWith(repository, window);
    var prompts = 0;
    runtime.showDuplicateLaunchPrompt = () async {
      prompts++;
      return null;
    };

    await runtime.handleDuplicateLaunch();

    expect(prompts, 0);
    expect(window.focusCalls, 1);
    expect(window.isVisible, isTrue);
  });

  test('a hidden window holds the prompt until the handler is ready', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    expect(runtime.showDuplicateLaunchPrompt, isNull);

    await runtime.handleDuplicateLaunch();

    expect(window.showCalls, 0);
    expect(window.isVisible, isFalse);

    var prompts = 0;
    runtime.showDuplicateLaunchPrompt = () async {
      prompts++;
      return const DuplicateLaunchDialogResult(
        choice: DuplicateLaunchChoice.open,
        remember: false,
      );
    };
    // Installing the handler flushes the held event asynchronously.
    for (var i = 0; i < 50 && !window.isVisible; i++) {
      await Future<void>.delayed(Duration.zero);
    }

    expect(prompts, 1);
    expect(window.isVisible, isTrue);
  });

  test('choosing open shows the hidden window', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    runtime.showDuplicateLaunchPrompt = () async =>
        const DuplicateLaunchDialogResult(
          choice: DuplicateLaunchChoice.open,
          remember: false,
        );

    await runtime.handleDuplicateLaunch();

    expect(window.isVisible, isTrue);
    expect(window.showCalls, greaterThan(0));
  });

  test('choosing close hides the window again', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    runtime.showDuplicateLaunchPrompt = () async =>
        const DuplicateLaunchDialogResult(
          choice: DuplicateLaunchChoice.close,
          remember: false,
        );

    await runtime.handleDuplicateLaunch();

    expect(window.isVisible, isFalse);
    expect(window.hideCalls, greaterThan(0));
  });

  test('dismissing the prompt hides a window that was hidden before', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    var prompts = 0;
    runtime.showDuplicateLaunchPrompt = () async {
      prompts++;
      return null;
    };

    await runtime.handleDuplicateLaunch();

    expect(prompts, 1);
    expect(window.isVisible, isFalse);
    expect(window.hideCalls, greaterThan(0));
    expect(repository.duplicateLaunchRemember, isFalse);
    expect(repository.duplicateLaunchChoice, isNull);

    // Dismissing must not leave the handler stuck for a later launch.
    runtime.showDuplicateLaunchPrompt = () async {
      prompts++;
      return const DuplicateLaunchDialogResult(
        choice: DuplicateLaunchChoice.open,
        remember: false,
      );
    };
    await runtime.handleDuplicateLaunch();

    expect(prompts, 2);
    expect(window.isVisible, isTrue);
  });

  test('a visible window stays visible after a dismissed prompt', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow(visible: true);
    final runtime = runtimeWith(repository, window);
    var prompts = 0;
    runtime.showDuplicateLaunchPrompt = () async {
      prompts++;
      return null;
    };

    await runtime.handleDuplicateLaunch();

    // A visible window takes the focusExisting branch and never prompts.
    expect(prompts, 0);
    expect(window.isVisible, isTrue);
    expect(window.hideCalls, 0);
  });

  test('remembering the dialog choice persists it locally', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    runtime.showDuplicateLaunchPrompt = () async =>
        const DuplicateLaunchDialogResult(
          choice: DuplicateLaunchChoice.open,
          remember: true,
        );

    await runtime.handleDuplicateLaunch();

    expect(repository.duplicateLaunchRemember, isTrue);
    expect(repository.duplicateLaunchChoice, DuplicateLaunchChoice.open);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.duplicateLaunchRemember, isTrue);
    expect(reopened.duplicateLaunchChoice, DuplicateLaunchChoice.open);
  });

  test('a failed save still applies the chosen window action', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    // A directory at the pending path makes the vault flush fail.
    Directory('${directory.path}/vault.pending').createSync();
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    runtime.showDuplicateLaunchPrompt = () async =>
        const DuplicateLaunchDialogResult(
          choice: DuplicateLaunchChoice.close,
          remember: true,
        );

    await runtime.handleDuplicateLaunch();

    expect(repository.duplicateLaunchRemember, isFalse);
    expect(window.isVisible, isFalse);
    expect(window.hideCalls, greaterThan(0));
  });

  test('a repeated launch is ignored while one is being handled', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    final prompt = Completer<DuplicateLaunchDialogResult?>();
    var prompts = 0;
    runtime.showDuplicateLaunchPrompt = () {
      prompts++;
      return prompt.future;
    };

    final first = runtime.handleDuplicateLaunch();
    await runtime.handleDuplicateLaunch();
    expect(prompts, 1);

    prompt.complete(
      const DuplicateLaunchDialogResult(
        choice: DuplicateLaunchChoice.open,
        remember: false,
      ),
    );
    await first;
    expect(window.isVisible, isTrue);
  });

  test('remembering a choice saves while the vault is locked', () async {
    final directory = await createTrayTestDirectory();
    final repository = Repository(directory, Uint8List(32));
    repository.locked = true;
    final window = FakeTrayWindow();
    final runtime = runtimeWith(repository, window);
    runtime.showDuplicateLaunchPrompt = () async =>
        const DuplicateLaunchDialogResult(
          choice: DuplicateLaunchChoice.close,
          remember: true,
        );

    await runtime.handleDuplicateLaunch();

    expect(repository.duplicateLaunchRemember, isTrue);
    expect(repository.duplicateLaunchChoice, DuplicateLaunchChoice.close);
    final reopened = Repository(directory, Uint8List(32));
    await reopened.load();
    expect(reopened.duplicateLaunchRemember, isTrue);
    expect(reopened.duplicateLaunchChoice, DuplicateLaunchChoice.close);
  });
}
