import 'dart:typed_data';

import 'package:salp/core/system_fonts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'settings_workspace_test.dart' show setup;

Uint8List fontFixture({int weight = 400, bool italic = false}) {
  final bytes = Uint8List(512), data = ByteData(512);
  data.setUint16(4, 3);
  void table(int row, String tag, int offset) {
    for (var i = 0; i < 4; i++) {
      data.setUint8(12 + row * 16 + i, tag.codeUnitAt(i));
    }
    data.setUint32(12 + row * 16 + 8, offset);
  }

  table(0, 'name', 100);
  table(1, 'post', 256);
  table(2, 'OS/2', 300);
  data.setUint16(102, 1);
  data.setUint16(104, 18);
  data.setUint16(106, 3);
  data.setUint16(108, 1);
  data.setUint16(110, 0x409);
  data.setUint16(112, 1);
  data.setUint16(114, 14);
  for (var i = 0; i < 7; i++) {
    data.setUint16(118 + i * 2, 'Fixture'.codeUnitAt(i));
  }
  data.setUint32(268, 1);
  data.setUint16(304, weight);
  data.setUint16(362, italic ? 1 : 0);
  bytes.setAll(0, data.buffer.asUint8List());
  return bytes;
}

void main() {
  test(
    'font collections load the selected face instead of the first family',
    () {
      final bytes = Uint8List(1100);
      final data = ByteData.sublistView(bytes);
      bytes.setAll(0, 'ttcf'.codeUnits);
      data.setUint32(4, 0x00010000);
      data.setUint32(8, 2);
      for (var i = 0; i < 2; i++) {
        final start = 32 + 512 * i;
        data.setUint32(12 + 4 * i, start);
        bytes.setAll(start, fontFixture());
        for (var row = 0; row < 3; row++) {
          final at = start + 12 + row * 16 + 8;
          data.setUint32(at, data.getUint32(at) + start);
        }
      }
      for (var i = 0; i < 7; i++) {
        data.setUint16(544 + 118 + i * 2, 'SecondF'.codeUnitAt(i));
      }
      final original = readFontMetadata(bytes, 'fonts.ttc');
      expect(original.map((row) => row['family']), ['Fixture', 'SecondF']);
      expect(original[1]['index'], 1);
      final selected = prepareFontBytes(bytes, 1);
      expect(
        readFontMetadata(selected, 'fonts.ttc').first['family'],
        'SecondF',
      );
      expect(readFontMetadata(bytes, 'fonts.ttc').first['family'], 'Fixture');
      expect(() => prepareFontBytes(bytes, 2), throwsFormatException);
    },
  );

  test('font metadata prefers the regular face over italic and bold', () {
    final regular = readFontMetadata(fontFixture(), 'regular.ttf').single;
    final italic = readFontMetadata(
      fontFixture(italic: true),
      'italic.ttf',
    ).single;
    final bold = readFontMetadata(fontFixture(weight: 700), 'bold.ttf').single;
    expect(regular['family'], 'Fixture');
    expect(regular['mono'], true);
    expect(regular['rank'], 0);
    expect(italic['rank'], greaterThan(regular['rank'] as num));
    expect(bold['rank'], greaterThan(regular['rank'] as num));
  });
  testWidgets('font selection offers the system catalog and default', (
    tester,
  ) async {
    await setup(tester);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('ui-font-select')));
    await tester.tap(find.byKey(const Key('ui-font-select')));
    await tester.pumpAndSettle();
    expect(find.text('系统默认'), findsOneWidget);
    expect(find.byKey(const Key('font-search')), findsOneWidget);
    await tester.tap(find.text('系统默认'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });
}
