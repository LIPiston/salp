import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/dialogs.dart';
import 'package:salp/ui/workbench.dart';

import 'support/localized_app.dart';

Finder field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<Repository> showWorkbench(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repo = Repository(Directory.systemTemp, Uint8List(32));
  await tester.pumpWidget(
    localizedTestApp(home: Workbench(repository: repo)),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> openTargetDialog(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('new-connection-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('new-connection-target')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('explicit target opens one unsaved draft and no session', (
    tester,
  ) async {
    final repo = await showWorkbench(tester);
    await openTargetDialog(tester);
    await tester.enterText(
      find.byKey(const Key('new-connection-target-field')),
      'deploy@example.com:2200',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('new-connection-target-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(HostEditor), findsOneWidget);
    expect(find.byKey(const Key('host-editor-save-connect')), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-editor-name'))).controller!.text,
      'example.com',
    );
    expect(tester.widget<TextField>(field('地址')).controller!.text, 'example.com');
    expect(tester.widget<TextField>(field('用户名')).controller!.text, 'deploy');
    expect(tester.widget<TextField>(field('端口')).controller!.text, '2200');
    expect(repo.hosts, isEmpty);
    final dynamic state = tester.state(find.byType(Workbench));
    expect(state.tabs, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ambiguous target text stays in the dialog and never opens a draft', (
    tester,
  ) async {
    final repo = await showWorkbench(tester);
    await openTargetDialog(tester);
    await tester.enterText(
      find.byKey(const Key('new-connection-target-field')),
      'ssh://example.com',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('new-connection-target-submit')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('new-connection-target-error')),
      findsOneWidget,
    );
    expect(find.byType(HostEditor), findsNothing);
    expect(repo.hosts, isEmpty);
    final dynamic state = tester.state(find.byType(Workbench));
    expect(state.tabs, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('target draft keeps its text across tabs and width changes', (
    tester,
  ) async {
    final repo = await showWorkbench(tester);
    await openTargetDialog(tester);
    await tester.enterText(
      find.byKey(const Key('new-connection-target-field')),
      'deploy@example.com:2200',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('new-connection-target-submit')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('host-editor-name')),
      '尚未保存的主机',
    );

    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-tab')));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-editor-name'))).controller!.text,
      '尚未保存的主机',
    );

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-editor-name'))).controller!.text,
      '尚未保存的主机',
    );
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-editor-name'))).controller!.text,
      '尚未保存的主机',
    );
    expect(repo.hosts, isEmpty);

    await tester.ensureVisible(find.byKey(const Key('host-editor-cancel')));
    await tester.tap(find.byKey(const Key('host-editor-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('保存新主机？'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('host-editor-cancel')));
    await tester.tap(find.byKey(const Key('host-editor-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsNothing);
    expect(repo.hosts, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('target draft requires an explicit user before saving', (
    tester,
  ) async {
    final repo = await showWorkbench(tester);
    await openTargetDialog(tester);
    await tester.enterText(
      find.byKey(const Key('new-connection-target-field')),
      'example.com',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('new-connection-target-submit')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field('用户名')).controller!.text,
      isEmpty,
    );
    await tester.ensureVisible(find.byKey(const Key('host-editor-save')));
    await tester.tap(find.byKey(const Key('host-editor-save')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field('用户名')).decoration!.errorText, '请输入登录用户名');
    expect(repo.hosts, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
