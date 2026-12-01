import 'support/localized_app.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/ui/dialogs.dart';

void desktopSurface(WidgetTester tester) {
  // The native acceptance window is 1280x900; the default 800x600 test
  // surface would otherwise constrain these dialogs differently.
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'two-step text dialogs return both values through the route exit animation',
    (tester) async {
      desktopSurface(tester);
      final values = <String?>[];
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async {
                  // Mirrors the settings master-password flow: the second
                  // dialog opens while the first route is still animating out.
                  final password = await textDialog(
                    context,
                    '设置主密码（至少 8 字符）',
                    secret: true,
                  );
                  if (password == null) return;
                  values.add(password);
                  final confirmation = await textDialog(
                    context,
                    '再次输入主密码',
                    secret: true,
                  );
                  values.add(confirmation);
                },
                child: const Text('开始'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('开始'));
      await tester.pumpAndSettle();
      expect(find.text('设置主密码（至少 8 字符）'), findsOneWidget);
      final firstField = tester.widget<TextField>(find.byType(TextField));
      expect(firstField.obscureText, true);
      await tester.enterText(find.byType(TextField), 'first-secret');
      await tester.tap(find.widgetWithText(FilledButton, '确定'));
      // Advance the first route's exit animation; its TextField is still
      // mounted, so a controller disposed in showDialog's finally is used
      // after disposal here.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        tester.takeException(),
        isNull,
        reason: 'closing the first dialog used a disposed controller',
      );
      expect(find.text('再次输入主密码'), findsOneWidget);
      // Let the first route finish unmounting before touching the second.
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final secondField = tester.widget<TextField>(find.byType(TextField));
      expect(secondField.obscureText, true);
      await tester.enterText(find.byType(TextField), 'second-secret');
      await tester.tap(find.widgetWithText(FilledButton, '确定'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(values, ['first-secret', 'second-secret']);
      expect(find.text('再次输入主密码'), findsNothing);
    },
  );

  testWidgets(
    'keyboard-interactive dialog returns echo and secret prompts through the route exit animation',
    (tester) async {
      desktopSurface(tester);
      List<String>? result;
      final request = SSHUserInfoRequest('服务器认证', '请完成两项验证', [
        SSHUserInfoPrompt('用户名', true),
        SSHUserInfoPrompt('密码', false),
      ]);
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async {
                  result = await authDialog(context, request);
                },
                child: const Text('认证'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('认证'));
      await tester.pumpAndSettle();
      expect(find.text('服务器认证'), findsOneWidget);
      expect(find.text('请完成两项验证'), findsOneWidget);
      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(fields, hasLength(2));
      expect(fields[0].obscureText, false);
      expect(fields[1].obscureText, true);
      await tester.enterText(find.byType(TextField).at(0), 'alice');
      await tester.enterText(find.byType(TextField).at(1), 's3cret');
      await tester.tap(find.widgetWithText(FilledButton, '继续'));
      // The dialog route keeps both TextFields mounted during its exit
      // animation; disposing their controllers in showDialog's finally throws.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        tester.takeException(),
        isNull,
        reason: 'closing the auth dialog used a disposed controller',
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(result, ['alice', 's3cret']);
    },
  );
}
