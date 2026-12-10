import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/key_inventory.dart';

Future<void> setSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

double _linearChannel(double channel) => channel <= 0.04045
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double _relativeLuminance(Color color) =>
    0.2126 * _linearChannel(color.r) +
    0.7152 * _linearChannel(color.g) +
    0.0722 * _linearChannel(color.b);

double _contrastRatio(Color first, Color second) {
  final luminanceA = _relativeLuminance(first);
  final luminanceB = _relativeLuminance(second);
  return (math.max(luminanceA, luminanceB) + 0.05) /
      (math.min(luminanceA, luminanceB) + 0.05);
}

void main() {
  group('salpTheme', () {
    test('exposes MD3E tonal roles, tokens and expressive variants', () {
      final theme = salpTheme();
      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.brightness, Brightness.dark);
      expect(theme.colorScheme.surface, SalpTokens.surface);
      expect(theme.colorScheme.surfaceContainer, SalpTokens.surfaceRaised);
      expect(theme.colorScheme.surfaceContainerHigh, SalpTokens.surfaceHigh);
      expect(theme.colorScheme.primary, SalpTokens.accent);
      expect(theme.colorScheme.primaryContainer, SalpTokens.accentContainer);
      expect(
        theme.colorScheme.onPrimaryContainer,
        SalpTokens.onAccentContainer,
      );
      expect(theme.colorScheme.onSurface, SalpTokens.text);
      expect(theme.scaffoldBackgroundColor, SalpTokens.background);
      expect(
        theme.elevatedButtonTheme.variant,
        StyleVariant.material3Expressive,
      );
      expect(theme.iconButtonTheme.variant, StyleVariant.material3Expressive);
      expect(theme.textTheme.bodyLarge?.fontSize, SalpTokens.bodySize);
      expect(theme.textTheme.bodySmall?.fontSize, SalpTokens.captionSize);
      expect(theme.textTheme.titleLarge?.fontSize, SalpTokens.titleSize);
      final inputBorder = theme.inputDecorationTheme.border;
      expect(inputBorder, isA<OutlineInputBorder>());
      expect(
        (inputBorder as OutlineInputBorder).borderRadius,
        BorderRadius.circular(SalpTokens.radiusControl),
      );
      final dialogShape = theme.dialogTheme.shape;
      expect(dialogShape, isA<RoundedRectangleBorder>());
      expect(
        (dialogShape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(SalpTokens.radiusDialog),
      );
      expect(theme.visualDensity, VisualDensity.compact);
      expect(salpTheme(touch: true).visualDensity, VisualDensity.standard);
      expect(SalpTokens.space4, 16);
      expect(SalpTokens.radiusPanel, 20);
    });

    test('builds the color scheme from the expressive dynamic variant', () {
      final expressive = ColorScheme.fromSeed(
        seedColor: SalpTokens.seed,
        brightness: Brightness.dark,
        dynamicSchemeVariant: DynamicSchemeVariant.expressive,
      );
      final tonalSpot = ColorScheme.fromSeed(
        seedColor: SalpTokens.seed,
        brightness: Brightness.dark,
      );
      final scheme = salpTheme().colorScheme;

      // Roles the salp theme does not override come from the expressive
      // palette, not the default tonal spot one.
      expect(scheme.tertiary, expressive.tertiary);
      expect(scheme.onTertiaryContainer, expressive.onTertiaryContainer);
      expect(expressive.tertiary, isNot(tonalSpot.tertiary));
      expect(
        expressive.onTertiaryContainer,
        isNot(tonalSpot.onTertiaryContainer),
      );

      // Project color overrides keep winning over the generated palette.
      expect(scheme.primary, SalpTokens.accent);
      expect(scheme.onPrimary, SalpTokens.onAccent);
      expect(scheme.primaryContainer, SalpTokens.accentContainer);
      expect(scheme.surface, SalpTokens.surface);
      expect(scheme.surfaceContainer, SalpTokens.surfaceRaised);
      expect(scheme.surfaceContainerHigh, SalpTokens.surfaceHigh);
      expect(scheme.onSurface, SalpTokens.text);
    });
  });

  group('input border contrast', () {
    test('unfocused enabled borders meet WCAG 2.2 non-text contrast', () {
      final theme = salpTheme();
      final inputTheme = theme.inputDecorationTheme;
      final enabledBorder = inputTheme.enabledBorder;
      expect(enabledBorder, isA<OutlineInputBorder>());
      final borderSide = (enabledBorder as OutlineInputBorder).borderSide;
      final fillColor = inputTheme.fillColor;
      expect(fillColor, isNotNull);

      final versusFill = _contrastRatio(borderSide.color, fillColor!);
      expect(
        versusFill,
        greaterThanOrEqualTo(3.0),
        reason:
            'enabled border vs input fill is '
            '${versusFill.toStringAsFixed(2)}:1; WCAG 2.2 SC 1.4.11 '
            'requires at least 3:1',
      );
      final versusScaffold = _contrastRatio(
        borderSide.color,
        theme.scaffoldBackgroundColor,
      );
      expect(
        versusScaffold,
        greaterThanOrEqualTo(3.0),
        reason:
            'enabled border vs surrounding scaffold is '
            '${versusScaffold.toStringAsFixed(2)}:1; WCAG 2.2 SC 1.4.11 '
            'requires at least 3:1',
      );
      expect(
        borderSide.color,
        theme.colorScheme.outline,
        reason: 'Unfocused control boundaries should use the MD3 outline role.',
      );

      final focusedBorder = inputTheme.focusedBorder;
      expect(focusedBorder, isA<OutlineInputBorder>());
      expect(
        (focusedBorder as OutlineInputBorder).borderSide.color,
        theme.colorScheme.primary,
        reason: 'Focus still uses the primary role.',
      );

      expect(theme.colorScheme.onSurface, SalpTokens.text);
      expect(theme.colorScheme.onSurfaceVariant, SalpTokens.textSecondary);
    });
  });

  group('KeyInventory metadata surface', () {
    testWidgets('renders only label, address and auth method, never secrets', (
      tester,
    ) async {
      await setSurface(tester, const Size(1440, 900));
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.hosts.addAll([
        Host(
          id: 'keyed',
          name: 'Key host',
          address: 'key.example',
          username: 'deploy',
          group: '生产环境',
        ),
        Host(
          id: 'agent',
          name: 'Agent host',
          address: 'agent.example',
          username: 'ops',
          group: '生产环境',
        ),
      ]);
      repo.credentials['keyed'] = const Credential(
        privateKey: 'SECRET-PRIVATE-KEY-MATERIAL',
        passphrase: 'SECRET-PASSPHRASE-MATERIAL',
      );
      repo.credentials['agent'] = const Credential(useAgent: true);
      Host? edited;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: salpTheme(),
          home: Scaffold(
            body: KeyInventory(
              repository: repo,
              onEdit: (host) async => edited = host,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('key-library-legacy')));
      await tester.pumpAndSettle();
      expect(find.text('密钥管理'), findsOneWidget);
      expect(find.textContaining('2 台主机'), findsOneWidget);
      expect(find.text('生产环境'), findsWidgets);
      expect(find.text('Key host'), findsOneWidget);
      expect(find.text('Agent host'), findsOneWidget);
      expect(find.textContaining('deploy@key.example:22'), findsOneWidget);
      expect(find.text('SSH Agent'), findsOneWidget);
      expect(find.text('私钥 · 已配置口令'), findsOneWidget);
      expect(find.textContaining('已加密口令'), findsNothing);
      expect(find.textContaining('私钥'), findsWidgets);
      expect(find.textContaining('SECRET-PRIVATE-KEY-MATERIAL'), findsNothing);
      expect(find.textContaining('SECRET-PASSPHRASE-MATERIAL'), findsNothing);
      await tester.tap(find.byTooltip('编辑 Key host'));
      expect(edited?.id, 'keyed');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('long group names stay on one bounded line at compact width', (
      tester,
    ) async {
      await setSurface(tester, const Size(390, 844));
      const group = '生产环境 · 超长分组名称超长分组名称超长分组名称超长分组名称超长分组名称';
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      repo.hosts.add(
        Host(
          id: 'keyed',
          name: 'Key host',
          address: 'key.example',
          username: 'deploy',
          group: group,
        ),
      );
      repo.credentials['keyed'] = const Credential(privateKey: 'SECRET-KEY');
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: salpTheme(),
          home: Scaffold(
            body: KeyInventory(repository: repo, onEdit: (_) async {}),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('key-library-legacy')));
      await tester.pumpAndSettle();
      final header = find.byKey(ValueKey('key-inventory-group-$group'));
      expect(header, findsOneWidget);
      final label = tester.widget<Text>(header);
      expect(label.maxLines, 1);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(find.text('1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('empty inventory explains metadata-only scope', (tester) async {
      await setSurface(tester, const Size(390, 844));
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: salpTheme(),
          home: Scaffold(
            body: KeyInventory(repository: repo, onEdit: (_) async {}),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('key-library-legacy')));
      await tester.pumpAndSettle();
      expect(find.text('密钥管理'), findsOneWidget);
      expect(find.text('还没有密钥认证主机'), findsOneWidget);
      expect(find.textContaining('不显示私钥、口令或指纹'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
