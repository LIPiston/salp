import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/workbench.dart';

import 'support/localized_app.dart';

void main() {
  testWidgets('tab strip omits retired controls including after resize', (
    tester,
  ) async {
    final repo = Repository(Directory.systemTemp, Uint8List(32));
    await tester.pumpWidget(
      localizedTestApp(home: Workbench(repository: repo)),
    );
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final w in [1280.0, 720.0, 390.0]) {
      tester.view.physicalSize = Size(w, 800);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-tab')), findsOneWidget);
      for (final key in [
        'fleet-open',
        'workspace-layout-menu',
        'sftp-open-button',
        'new-connection-button',
        'status-bar',
      ]) {
        expect(find.byKey(Key(key)), findsNothing);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });
}
