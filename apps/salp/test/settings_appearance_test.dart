import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

Future<void> useSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.localesTestValue = const [
    Locale('zh'),
    Locale('en'),
  ];
  addTearDown(() {
    tester.platformDispatcher.localesTestValue = const [
      Locale('zh'),
      Locale('en'),
    ];
  });
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('settings-open-button')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('settings-panel')), findsOneWidget);
}

Future<void> openSection(WidgetTester tester, String section) async {
  if (find.byTooltip('返回设置分类').evaluate().isNotEmpty) {
    await tester.tap(find.byTooltip('返回设置分类'));
    await tester.pumpAndSettle();
  }
  final selector = find.byWidgetPredicate(
    (w) =>
        w is DropdownButtonFormField &&
        w.key.toString().contains('settings-category-'),
  );
  if (selector.evaluate().isNotEmpty) {
    await tester.tap(selector);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(Key('settings-section-$section')).last);
  await tester.pumpAndSettle();
}

// Pause only the write boundary; the real encrypted commit still runs.
class DelayedAppearanceRepository extends Repository {
  DelayedAppearanceRepository(super.directory, super.key);
  final resumeWrite = Completer<void>();

  @override
  Future<void> update(
    void Function(Repository) change, {
    int? authority,
    void Function()? authorize,
  }) async {
    await resumeWrite.future;
    await super.update(change, authority: authority, authorize: authorize);
  }
}

void main() {
  for (final size in [
    const Size(390, 844),
    const Size(640, 800),
    const Size(800, 600),
    const Size(1440, 900),
  ]) {
    testWidgets('all categories fit enlarged text at $size', (tester) async {
      await useSurface(tester, size);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(uiFontSize: 18);
      await tester.pumpWidget(SalpRepositoryApp(repository: repo));
      await tester.pumpAndSettle();
      await openSettings(tester);
      for (final section in [
        'appearance',
        'terminal',
        'security',
        'sync',
        'general',
      ]) {
        await openSection(tester, section);
        expect(
          find.byKey(const Key('settings-close')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: '$size $section');
      }
      await openSection(tester, 'security');
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
      expect(
        tester
            .widget<DropdownButtonFormField<int>>(
              find.byType(DropdownButtonFormField<int>),
            )
            .onChanged,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('failed size save does not erase an unrelated font draft', (
    tester,
  ) async {
    await useSurface(tester, const Size(1440, 900));
    final directory = Directory.systemTemp.createTempSync(
      'salp-unrelated-draft-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final repo = Repository(directory, Uint8List(32));
    Directory('${directory.path}/vault.salp').createSync();
    await tester.pumpWidget(SalpRepositoryApp(repository: repo));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await tester.enterText(
      find.byKey(const Key('ui-font-family')),
      'Keep my draft',
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('ui-font-size-increase')));
      for (
        var i = 0;
        i < 200 && find.textContaining('未保存').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('未保存'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('ui-font-family')))
          .controller!
          .text,
      'Keep my draft',
    );
    expect(repo.appearance.value.uiFontSize, 14);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'failed save preserves text entered while the write was pending',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final directory = Directory.systemTemp.createTempSync(
        'salp-font-pending-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repository = (await tester.runAsync(
        () async => DelayedAppearanceRepository(directory, Uint8List(32)),
      ))!;
      Directory('${directory.path}/vault.salp').createSync();
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await openSection(tester, 'appearance');
      final field = find.byKey(const Key('ui-font-family'));
      await tester.enterText(field, 'Submitted Font');
      await tester.runAsync(
        () => tester.tap(find.byKey(const Key('ui-font-family-apply'))),
      );
      await tester.pump();
      expect(find.text('正在保存…'), findsOneWidget);
      await tester.enterText(field, 'New Draft');
      await tester.runAsync(() async {
        repository.resumeWrite.complete();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('未保存'), findsOneWidget);
      expect(repository.appearance.value, const AppearanceSettings());
      expect(tester.widget<TextField>(field).controller!.text, 'New Draft');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('reset clears fonts but keeps language and status hints', (
    tester,
  ) async {
    await useSurface(tester, const Size(1440, 900));
    final directory = Directory.systemTemp.createTempSync('salp-reset-keep-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    repository.appearance.value = const AppearanceSettings(
      language: 'zh',
      showStatusBarHints: true,
      uiFontFamily: 'Saved Sans',
      terminalFontFamily: 'Saved Mono',
    );
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openSection(tester, 'appearance');
    await tester.ensureVisible(find.byKey(const Key('appearance-reset')));
    await tester.tap(find.byKey(const Key('appearance-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.pump();
      if (repository.appearance.value.uiFontFamily == null &&
          repository.appearance.value.terminalFontFamily == null) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
    expect(repository.appearance.value.uiFontFamily, isNull);
    expect(repository.appearance.value.terminalFontFamily, isNull);
    expect(repository.appearance.value.language, 'zh');
    expect(repository.appearance.value.showStatusBarHints, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed reset restores both committed font fields', (
    tester,
  ) async {
    await useSurface(tester, const Size(1440, 900));
    final directory = Directory.systemTemp.createTempSync(
      'salp-reset-failure-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final repository = (await tester.runAsync(
      () async => Repository(directory, Uint8List(32)),
    ))!;
    repository.appearance.value = const AppearanceSettings(
      uiFontFamily: 'Saved Sans',
      terminalFontFamily: 'Saved Mono',
    );
    Directory('${directory.path}/vault.salp').createSync();
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openSection(tester, 'appearance');
    await tester.ensureVisible(find.byKey(const Key('appearance-reset')));
    await tester.tap(find.byKey(const Key('appearance-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    // The dialog result resumes in the widget test's fake clock. Let each
    // real filesystem continuation finish, pumping between the IO steps.
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.pump();
      if (find.textContaining('未保存').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('未保存'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('ui-font-family')))
          .controller!
          .text,
      'Saved Sans',
    );
    await openSection(tester, 'terminal');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('terminal-font-family')))
          .controller!
          .text,
      'Saved Mono',
    );
    await tester.pumpWidget(const SizedBox());
  });

  for (final section in ['appearance', 'terminal']) {
    testWidgets('$section font input rolls back when saving fails', (
      tester,
    ) async {
      await useSurface(tester, const Size(1440, 900));
      final directory = Directory.systemTemp.createTempSync(
        'salp-font-failure-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final repository = (await tester.runAsync(
        () async => Repository(directory, Uint8List(32)),
      ))!;
      repository.appearance.value = const AppearanceSettings(
        uiFontFamily: 'Saved Sans',
        terminalFontFamily: 'Saved Mono',
      );
      Directory('${directory.path}/vault.salp').createSync();
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await openSection(tester, section);
      final prefix = section == 'appearance' ? 'ui' : 'terminal';
      final field = find.byKey(Key('$prefix-font-family'));
      await tester.enterText(field, 'Unsaved Font');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(Key('$prefix-font-family-apply')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('未保存'), findsOneWidget);
      expect(
        tester.widget<TextField>(field).controller!.text,
        section == 'appearance' ? 'Saved Sans' : 'Saved Mono',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'desktop settings is bounded and appearance changes apply and persist',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-appearance-settings-'),
      ))!;
      addTearDown(
        () => tester.runAsync(() => directory.delete(recursive: true)),
      );
      final repository = (await tester.runAsync(
        () async => Repository(directory, Uint8List(32)),
      ))!;
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      final workbenchState = tester.state(find.byType(Workbench));

      await openSettings(tester);
      expect(
        tester.getSize(find.byKey(const Key('settings-panel'))),
        isA<Size>()
            .having((s) => s.width, 'width', greaterThan(300))
            .having((s) => s.height, 'height', greaterThan(300)),
      );
      await openSection(tester, 'appearance');
      expect(find.text('石墨青绿'), findsOneWidget);
      expect(find.text('Termius 蓝灰'), findsOneWidget);
      expect(find.text('深岩天青'), findsOneWidget);
      expect(find.text('暗夜琥珀'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('appearance-preset-slateAzure')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(repository.appearance.value.preset, AppearancePreset.slateAzure);
      expect(
        Theme.of(tester.element(find.byType(Workbench))).colorScheme.primary,
        const Color(0xffa8c7fa),
      );
      expect(
        identical(tester.state(find.byType(Workbench)), workbenchState),
        true,
      );

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('ui-font-size-increase')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(repository.appearance.value.uiFontSize, 15);

      await openSection(tester, 'terminal');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('terminal-font-size-increase')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(repository.appearance.value.terminalFontSize, 15);

      await tester.tap(find.byKey(const Key('settings-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-panel')), findsNothing);

      await openSettings(tester);
      await openSection(tester, 'appearance');
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('appearance-preset-slateAzure')),
            )
            .selected,
        isTrue,
      );
      expect(find.byKey(const Key('ui-font-size-value')), findsOneWidget);
      expect(find.text('15'), findsWidgets);
      await openSection(tester, 'terminal');
      expect(find.byKey(const Key('terminal-font-size-value')), findsOneWidget);
      expect(find.text('15'), findsWidgets);
      await tester.tap(find.byKey(const Key('settings-close')));
      await tester.pumpAndSettle();

      final reopened = Repository(directory, Uint8List(32));
      await tester.runAsync(reopened.load);
      expect(reopened.appearance.value, repository.appearance.value);
      expect(reopened.appearance.value.preset, AppearancePreset.slateAzure);
      expect(reopened.appearance.value.uiFontSize, 15);
      expect(reopened.appearance.value.terminalFontSize, 15);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('status bar hints default off and persist across reopen', (
    tester,
  ) async {
    await useSurface(tester, const Size(1440, 900));
    final directory = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-status-hints-'),
    ))!;
    addTearDown(() => tester.runAsync(() => directory.delete(recursive: true)));
    final repository = (await tester.runAsync(
      () async => Repository(directory, Uint8List(32)),
    ))!;
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openSection(tester, 'appearance');
    final toggle = find.byKey(const Key('status-bar-hints'));
    await tester.ensureVisible(toggle);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    await tester.runAsync(() async {
      await tester.tap(toggle);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(repository.appearance.value.showStatusBarHints, isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);

    final reopened = Repository(directory, Uint8List(32));
    await tester.runAsync(reopened.load);
    expect(reopened.appearance.value.showStatusBarHints, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings fits an 800x600 desktop window without overflow', (
    tester,
  ) async {
    await useSurface(tester, const Size(800, 600));
    final repository = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();
    await openSettings(tester);
    expect(
      tester.getSize(find.byKey(const Key('settings-panel'))),
      isA<Size>()
          .having((s) => s.width, 'width', greaterThan(300))
          .having((s) => s.height, 'height', greaterThan(300)),
    );
    expect(find.byKey(const Key('settings-content')), findsOneWidget);
    await openSection(tester, 'security');
    await tester.ensureVisible(find.text('敏感操作再认证'));
    expect(find.text('敏感操作再认证'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'settings becomes full screen on compact windows with grouped controls',
    (tester) async {
      await useSurface(tester, const Size(390, 844));
      final repository = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      expect(
        tester.getSize(find.byKey(const Key('settings-panel'))),
        isA<Size>()
            .having((s) => s.width, 'width', greaterThan(300))
            .having((s) => s.height, 'height', greaterThan(300)),
      );
      await openSection(tester, 'appearance');
      expect(find.byKey(const Key('settings-content')), findsOneWidget);
      expect(find.text('深岩天青'), findsOneWidget);
      await openSection(tester, 'security');
      expect(find.text('设置主密码'), findsOneWidget);
      await openSection(tester, 'sync');
      expect(find.text('WebDAV 加密同步'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'appearance UI font fallback is disclosed without claiming install',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-appearance-font-'),
      ))!;
      addTearDown(
        () => tester.runAsync(() => directory.delete(recursive: true)),
      );
      final repository = (await tester.runAsync(
        () async => Repository(directory, Uint8List(32)),
      ))!;
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await openSection(tester, 'appearance');
      await tester.enterText(
        find.byKey(const Key('ui-font-family')),
        'Missing Fixture Sans',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('ui-font-family-apply')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(repository.appearance.value.uiFontFamily, 'Missing Fixture Sans');
      expect(find.textContaining('无法确认'), findsOneWidget);
      expect(find.textContaining('回退'), findsOneWidget);
      expect(find.textContaining('已安装'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'appearance write failure rolls back the draft and publishes nothing',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salp-appearance-rollback-'),
      ))!;
      addTearDown(
        () => tester.runAsync(() => directory.delete(recursive: true)),
      );
      final repository = (await tester.runAsync(
        () async => Repository(directory, Uint8List(32)),
      ))!;
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await openSection(tester, 'appearance');
      await tester.runAsync(
        () => Directory('${directory.path}/vault.salp').create(),
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('appearance-preset-slateAzure')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(repository.appearance.value, const AppearanceSettings());
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('appearance-preset-slateAzure')),
            )
            .selected,
        isFalse,
      );
      expect(find.textContaining('未保存'), findsOneWidget);
      expect(File('${directory.path}/vault.pending').existsSync(), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'appearance dialog rejects a save after lock epoch change without notifying',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final repository = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await openSection(tester, 'appearance');
      var notifications = 0;
      repository.appearance.addListener(() => notifications++);
      repository.epoch++;
      await tester.tap(find.byKey(const Key('appearance-preset-slateAzure')));
      await tester.pumpAndSettle();
      expect(repository.appearance.value, const AppearanceSettings());
      expect(notifications, 0);
      expect(find.textContaining('未保存'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('language choice applies immediately and persists', (
    tester,
  ) async {
    await useSurface(tester, const Size(1440, 900));
    final directory = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('salp-language-'),
    ))!;
    addTearDown(() => tester.runAsync(() => directory.delete(recursive: true)));
    final repository = (await tester.runAsync(() async {
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(language: 'en');
      return repo;
    }))!;
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await openSection(tester, 'appearance');
    expect(find.text('Graphite teal'), findsOneWidget);
    final selector = find.byKey(const Key('settings-language'));
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('中文').last));
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.pump();
      if (repository.appearance.value.language == 'zh') break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
    expect(repository.appearance.value.language, 'zh');
    expect(find.text('石墨青绿'), findsOneWidget);
    final reopened = Repository(directory, Uint8List(32));
    await tester.runAsync(reopened.load);
    expect(reopened.appearance.value.language, 'zh');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'font and terminal previews include bilingual samples and a bash prompt',
    (tester) async {
      await useSurface(tester, const Size(1440, 900));
      final repository = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(SalpRepositoryApp(repository: repository));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await openSection(tester, 'appearance');

      expect(find.byKey(const Key('ui-font-preview')), findsOneWidget);
      expect(
        find.textContaining('The quick brown fox jumps over the lazy dog'),
        findsOneWidget,
      );
      expect(find.textContaining('我可以吞下玻璃而不伤身体'), findsOneWidget);

      await openSection(tester, 'terminal');
      final terminal = tester
          .widget<TerminalView>(find.byKey(const Key('terminal-font-preview')))
          .terminal;
      final text = terminal.buffer.getText();
      expect(text, contains('bash'));
      expect(text, contains('echo'));
      expect(text, contains('The quick brown fox jumps over the lazy dog'));
      expect(text, contains('我可以吞下玻璃而不伤身体'));
      expect(text, contains('OK'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
