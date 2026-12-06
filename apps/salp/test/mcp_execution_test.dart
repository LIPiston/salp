import 'package:material_ui/material_ui.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_ux_test.dart' show setup;
import 'workspace_navigation.dart' show openLocal;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/mcp_execution.dart';
import 'package:salp/core/mcp_identity.dart';
import 'package:salp/l10n/localization.dart';
import 'package:xterm/xterm.dart';

void main() {
  testWidgets(
    'execution records have no separate panel and stay in the terminal',
    (tester) async {
      await setup(tester);
      await openLocal(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      final dynamic session = state.tabs.first.terminal;
      session.executions
          .begin('done', const McpClientIdentity('a', 'Client'))
          .finish(exitCode: 0);
      await tester.pumpAndSettle();
      expect(find.textContaining('MCP 执行记录'), findsNothing);
      expect(find.textContaining('MCP execution records'), findsNothing);
      expect(find.text('复制命令'), findsNothing);
      expect(find.text('Copy command'), findsNothing);
      expect(session.writeExecution('╭─ mirror\r\n'), isTrue);
      await tester.pumpAndSettle();
      expect(session.terminal.buffer.getText(), contains('╭─ mirror'));
      await tester.pumpWidget(const SizedBox());
    },
  );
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
  test('terminal mirror streams command and buffered lines without a frame', () {
    final log = McpExecutionLog();
    final record = log.begin(
      'printf hello',
      const McpClientIdentity('a', 'p', version: '0', agentName: 'starxn'),
    );
    final output = StringBuffer();
    final mirror = McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 80,
    );
    mirror.start();
    mirror.append(Uint8List.fromList(utf8.encode('hel')));
    mirror.append(Uint8List.fromList(utf8.encode('lo\x1b[31m\x07\nwor')));
    record.finish(exitCode: 0);
    mirror.append(Uint8List.fromList(utf8.encode('ld\npartial')));
    mirror.finish();
    final text = output.toString();
    expect(text, startsWith('\$ printf hello\r\n'));
    expect(text, contains('hello\r\n'));
    expect(text, contains('world\r\n'));
    expect(text, contains('partial\r\n'));
    expect(text, isNot(contains('\x1b')));
    expect(text, isNot(contains('\x07')));
    // The frame, the agent name and the result label are drawn by the widget
    // around the terminal, so a narrow pane cannot wrap them away.
    for (final border in ['╭', '│', '╰', '─']) {
      expect(text, isNot(contains(border)), reason: 'leaked $border');
    }
    expect(text, isNot(contains('starxn')));
    expect(text, isNot(contains('exit 0')));
  });
  test('terminal mirror starts a new line when the cursor is mid-line', () {
    final record = McpExecutionRecord(
      2,
      'true',
      const McpClientIdentity('a', 'p'),
    );
    final output = StringBuffer();
    McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 80,
    ).start(atLineStart: false);
    expect(output.toString(), startsWith('\r\n\$ true\r\n'));
  });
  test('terminal mirror reserves two blank rows when given a buffer', () {
    final terminal = Terminal();
    final record = McpExecutionRecord(
      2,
      'true',
      const McpClientIdentity('a', 'p'),
    );
    final mirror = McpExecutionMirror(
      record: record,
      write: (text) {
        terminal.write(text);
        return true;
      },
      columns: 80,
      buffer: terminal.mainBuffer,
    );
    mirror.start();
    final region = record.region!;
    // The two rows above the command are blank; only blank separator lines and
    // the command reach the terminal. The frame header is drawn by the widget.
    expect(region.start.offset.y - region.header.offset.y, 2);
    expect(terminal.buffer.getText(), contains('\$ true'));
    expect(terminal.buffer.getText(), isNot(contains('╭')));
  });
  test('execution header uses the agent name', () {
    const identity = McpClientIdentity(
      'a',
      'p',
      version: '0',
      agentName: 'sta\x1b[31mrx\x07n',
    );
    final record = McpExecutionRecord(6, 'true', identity);
    final output = StringBuffer();
    McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 80,
    ).start();
    expect(record.framed(), contains('╭─ starxn #6 · p 0'));
    // The name lives on the record, which the outer frame reads; the mirror
    // itself writes no header into the terminal.
    expect(record.header, 'starxn #6 · p 0');
    expect(record.agentLabel, 'starxn');
    expect(output.toString(), isNot(contains('starxn')));
  });
  test('execution header falls back to AI without an agent name', () {
    final record = McpExecutionRecord(
      7,
      'true',
      const McpClientIdentity('a', 'p'),
    );
    final output = StringBuffer();
    McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 80,
    ).start();
    expect(record.framed(), contains('╭─ AI #7 · p'));
    expect(record.header, 'AI #7 · p');
    expect(record.agentLabel, 'AI');
    expect(output.toString(), isNot(contains('AI')));
  });
  test('terminal mirror decodes a rune split across append chunks', () {
    final record = McpExecutionRecord(
      8,
      'true',
      const McpClientIdentity('a', 'p'),
    );
    final output = StringBuffer();
    final mirror = McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 80,
    );
    mirror.start();
    final bytes = utf8.encode('中\n');
    mirror.append(Uint8List.fromList(bytes.sublist(0, 2)));
    mirror.append(Uint8List.fromList(bytes.sublist(2)));
    final text = output.toString();
    expect(text, contains('中\r\n'));
    expect(text, isNot(contains('\ufffd')));
  });
  test('terminal mirror keeps CR out of the terminal stream', () {
    final record = McpExecutionRecord(
      9,
      'true',
      const McpClientIdentity('a', 'p'),
    );
    final output = StringBuffer();
    final mirror = McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 80,
    );
    mirror.start();
    mirror.append(Uint8List.fromList(utf8.encode('alpha\r\nbeta\rgamma\n')));
    final text = output.toString();
    expect(text, contains('alpha\r\n'));
    expect(text, contains('beta\r\ngamma\r\n'));
    expect(text, isNot(contains('beta\rgamma')));
    expect(RegExp(r'\r(?!\n)').hasMatch(text), isFalse);
  });
  test('terminal mirror ignores writes rejected by the terminal', () {
    final record = McpExecutionRecord(
      10,
      'true',
      const McpClientIdentity('a', 'p'),
    );
    final mirror = McpExecutionMirror(
      record: record,
      write: (_) => false,
      columns: 80,
    );
    expect(() {
      mirror.start();
      mirror.append(Uint8List.fromList(utf8.encode('one\ntwo')));
      mirror.finish();
    }, returnsNormally);
  });
  test('terminal mirror bounds a newline-free blob and resumes after LF', () {
    final record = McpExecutionRecord(
      11,
      'blob',
      const McpClientIdentity('a', 'p'),
    );
    final output = StringBuffer();
    final mirror = McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 80,
    );
    mirror.start();
    final chunk = Uint8List(64 * 1024)..fillRange(0, 64 * 1024, 0x78);
    for (var index = 0; index < 5; index++) {
      mirror.append(chunk);
    }
    mirror.append(Uint8List.fromList(utf8.encode('\nafter-newline\n')));
    mirror.finish();
    final text = output.toString();
    expect(text, contains('… [truncated]'));
    expect(text, contains('after-newline\r\n'));
    expect(text.length, lessThan(300000));
  });
}
