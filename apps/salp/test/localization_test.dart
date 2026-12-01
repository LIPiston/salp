import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/app_language.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

void main() {
  setUp(() {
    LocaleController.synchronize('zh');
  });

  tearDown(() {
    LocaleController.synchronize('zh');
  });

  test('language preference persists and normalizes unknown values', () {
    const settings = AppearanceSettings(language: 'zh');
    final restored = AppearanceSettings.fromJson(settings.toJson());
    expect(restored.language, 'zh');
    expect(
      AppearanceSettings.fromJson(const {'language': 'fr'}).language,
      'system',
    );
    expect(AppLanguage.fromId('zh-Hans'), AppLanguage.zh);
    expect(AppLanguage.fromId('en_US'), AppLanguage.en);
    expect(AppLanguage.fromId(null), AppLanguage.system);
  });

  test('explicit and system resolution choose Chinese or English', () {
    expect(LocaleController.preferredLocale('zh'), const Locale('zh'));
    expect(LocaleController.preferredLocale('en'), const Locale('en'));
    expect(LocaleController.preferredLocale('system'), isNull);
    expect(
      LocaleController.resolveLocale(
        'system',
        platformLocales: const [Locale('fr'), Locale('zh', 'CN')],
      ),
      const Locale('zh'),
    );
    expect(
      LocaleController.resolveLocale(
        'system',
        platformLocales: const [Locale('fr')],
      ),
      const Locale('en'),
    );
    expect(
      LocaleController.resolveLocale(
        'zh',
        platformLocales: const [Locale('en')],
      ),
      const Locale('zh'),
    );
  });

  test('shared delegates use material_ui material localizations', () {
    expect(
      salpLocalizationDelegates,
      contains(GlobalMaterialLocalizations.delegate),
    );
    expect(salpLocalizationDelegates, contains(AppLocalizations.delegate));
  });

  test('appStrings are reused while the resolved language is unchanged', () {
    final zh = LocaleController.synchronize('zh-Hans');
    expect(identical(LocaleController.synchronize('zh'), zh), isTrue);
    final en = LocaleController.synchronize('en');
    expect(identical(en, zh), isFalse);
    expect(en.localeName, 'en');
  });

  test('localized errors interpolate and follow the latest language', () {
    LocaleController.synchronize('zh');

    final pending = LocalizedException(
      (strings) => strings.appTemporaryFilesPending(2),
    );
    expect(pending.toString(), contains('2 个临时文件'));

    final format = LocalizedFormatException(
      (strings) => strings.appTemporaryFilesPending(3),
      source: 'odd',
      offset: 1,
    );
    expect(format, isA<FormatException>());
    expect(format.message, contains('3 个临时文件'));
    expect(format.toString(), startsWith('FormatException: '));

    final state = LocalizedStateError((strings) => strings.appRetry);
    expect(state, isA<StateError>());
    expect(state.message, '重试');
    expect(state.toString(), 'Bad state: 重试');

    LocaleController.synchronize('en');
    expect(pending.toString(), contains('2 temporary files'));
    expect(format.message, contains('3 temporary files'));
    expect(format.toString(), startsWith('FormatException: '));
    expect(state.message, 'Retry');
    expect(state.toString(), 'Bad state: Retry');
  });

  testWidgets('widget translations follow the root locale', (tester) async {
    Widget app(String language) => MaterialApp(
      locale: Locale(language),
      localizationsDelegates: salpLocalizationDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Text(context.l10n.appRetry),
      ),
    );

    await tester.pumpWidget(app('zh'));
    expect(find.text('重试'), findsOneWidget);

    await tester.pumpWidget(app('en'));
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('switching the saved language keeps the workbench alive', (
    tester,
  ) async {
    final repository = Repository(Directory.systemTemp, Uint8List(32));
    repository.appearance.value = const AppearanceSettings(language: 'zh');
    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
      const Locale('zh'),
    );
    expect(
      Localizations.localeOf(
        tester.element(find.byType(Workbench)),
      ).languageCode,
      'zh',
    );
    expect(appStrings.appRetry, '重试');
    final workbench = tester.state<State<Workbench>>(find.byType(Workbench));

    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-panel')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-tab')),
        matching: find.text('设置'),
      ),
      findsOneWidget,
    );

    repository.appearance.value = repository.appearance.value.copyWith(
      language: 'en',
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
      const Locale('en'),
    );
    expect(
      Localizations.localeOf(
        tester.element(find.byType(Workbench)),
      ).languageCode,
      'en',
    );
    expect(appStrings.appRetry, 'Retry');
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-tab')),
        matching: find.text('Settings'),
      ),
      findsOneWidget,
    );
    expect(
      identical(
        workbench,
        tester.state<State<Workbench>>(find.byType(Workbench)),
      ),
      isTrue,
    );
  });

  testWidgets('system language follows platform locale changes', (
    tester,
  ) async {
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
    final repository = Repository(Directory.systemTemp, Uint8List(32));

    await tester.pumpWidget(SalpRepositoryApp(repository: repository));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
      isNull,
    );
    expect(
      Localizations.localeOf(
        tester.element(find.byType(Workbench)),
      ).languageCode,
      'zh',
    );
    expect(appStrings.appRetry, '重试');

    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    await tester.pumpAndSettle();

    expect(
      Localizations.localeOf(
        tester.element(find.byType(Workbench)),
      ).languageCode,
      'en',
    );
    expect(appStrings.appRetry, 'Retry');
  });
}
