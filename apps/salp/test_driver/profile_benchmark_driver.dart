import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() async {
  await integrationDriver(
    responseDataCallback: (data) async {
      if (data == null) return;
      final root = Platform.environment['SALP_UI_EVIDENCE'];
      if (root == null) return;
      final raw = Platform.environment['SALP_BENCH_LABEL'] ?? 'unlabeled';
      final label = raw.replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');
      final file = File('$root/driver_response_$label.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(data),
        flush: true,
      );
      // ignore: avoid_print
      print('FRAME_DRIVER_RESPONSE ${file.path}');
    },
  );
}
