import 'package:material_ui/material_ui.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_ux_test.dart' show setup;
import 'workspace_navigation.dart' show openLocal;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/mcp_identity.dart';
import 'package:salp/l10n/localization.dart';

void main() {
  testWidgets('full-screen terminal programs keep their terminal area', (
    tester,
  ) async {
    await setup(tester);
    await openLocal(tester);
    final dynamic state = tester.state(find.byType(Workbench));
    final dynamic session = state.tabs.first.terminal;
    session.executions
        .begin('done', const McpClientIdentity('a', 'Client'))
        .finish(exitCode: 0);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mcp-execution-records')), findsOneWidget);
    session.terminal.write('\x1b[?1049h');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mcp-execution-records')), findsNothing);
    session.terminal.write('\x1b[?1049l');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mcp-execution-records')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'execution records isolate concurrent incremental UTF-8 and real outcomes',
    () {
      final dynamic session = TerminalSession('visible');
      final dynamic log = session.executions;
      const alpha = McpClientIdentity('a', 'Alpha', version: '1');
      const beta = McpClientIdentity('a', 'Beta', version: '2');
      final dynamic one = log.begin('printf 中文', alpha);
      final dynamic two = log.begin('exit 7', beta);
      final bytes = utf8.encode('中文');
      one.append(Uint8List.fromList(bytes.take(2).toList()));
      two.append(Uint8List.fromList(utf8.encode('error')), stderr: true);
      one.append(Uint8List.fromList(bytes.skip(2).toList()));
      one.finish(exitCode: 0);
      two.finish(exitCode: 7);
      expect(one.stdout, '中文');
      expect(one.stderr, '');
      expect(two.stderr, 'error');
      expect(two.stdout, '');
      expect(one.framed(), contains('Alpha 1'));
      expect(two.framed(), contains('exit 7'));
      expect(session.terminal.buffer.getText(), isNot(contains('Alpha')));
    },
  );
  test('interactive regions stay unknown, are bounded and end at takeover', () {
    final dynamic session = TerminalSession('visible');
    final dynamic log = session.executions;
    final dynamic record = log.beginInteractive(
      'echo hi\n',
      const McpClientIdentity('a', 'Client'),
    );
    log.appendInteractive('hi\n');
    record.markSent();
    expect(
      record.resultLabel,
      contains(appStrings.mcpExecutionInteractiveUnknown),
    );
    log.endInteractive();
    expect(record.finished, isTrue);
    expect(record.exitCode, isNull);
    final dynamic long = log.begin(
      'large',
      const McpClientIdentity('a', 'Client'),
    );
    long.append(Uint8List(300000));
    long.finish();
    expect(long.byteLength, 262144);
    expect(long.truncated, isTrue);
    expect(long.resultLabel, contains(appStrings.mcpExecutionExitUnknown));
  });
}
