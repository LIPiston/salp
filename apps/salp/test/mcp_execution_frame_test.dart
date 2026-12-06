import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/mcp_execution.dart';
import 'package:salp/core/mcp_identity.dart';
import 'package:salp/ui/mcp_execution_frame.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_ux_test.dart' show setup;
import 'workspace_navigation.dart' show openLocal;

void main() {
  test('mirror never draws a cell box that a narrow pane could wrap away', () {
    final log = McpExecutionLog();
    final record = log.begin(
      'printf "%s" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      const McpClientIdentity(
        'a',
        'opencode-client-with-a-long-name',
        version: '1.2.3',
        agentName: 'starxn-agent-name',
      ),
    );
    final output = StringBuffer();
    final mirror = McpExecutionMirror(
      record: record,
      write: (text) {
        output.write(text);
        return true;
      },
      columns: 20,
    );
    mirror.start();
    mirror.append(
      Uint8List.fromList(utf8.encode('a very long output line\n')),
    );
    record.finish(exitCode: 0);
    mirror.finish();
    final text = output.toString();
    // No box-drawing characters reach the terminal, at any column count.
    for (final border in ['╭', '│', '╰', '─']) {
      expect(text, isNot(contains(border)), reason: 'leaked $border');
    }
    // The command and its output still reach the terminal.
    expect(text, startsWith('\$ printf "%s" aaaaaa'));
    expect(text, contains('a very long output line'));
    // The frame no longer depends on the header reaching the terminal.
    expect(text, isNot(contains('starxn-agent-name')));
  });

  test('agent label falls back to AI and strips control sequences', () {
    const named = McpClientIdentity(
      'a',
      'p',
      version: '0',
      agentName: 'sta\x1b[31mrx\x07n',
    );
    expect(McpExecutionRecord(1, 'true', named).agentLabel, 'starxn');
    expect(
      McpExecutionRecord(2, 'true', const McpClientIdentity('a', 'p')).agentLabel,
      'AI',
    );
    expect(
      McpExecutionRecord(3, 'true', const McpClientIdentity('a', 'p', agentName: '  '))
          .agentLabel,
      'AI',
    );
  });

  test('current record prefers a running command over a finished one', () {
    final log = McpExecutionLog();
    expect(McpExecutionFrame.current(log), isNull);
    final first = log.begin('one', const McpClientIdentity('a', 'p'));
    first.finish(exitCode: 0);
    expect(McpExecutionFrame.current(log), same(first));
    final second = log.begin('two', const McpClientIdentity('a', 'p'));
    expect(McpExecutionFrame.current(log), same(second));
    second.finish(exitCode: 0);
    expect(McpExecutionFrame.current(log), same(second));
  });

  testWidgets(
    'narrow pane keeps the frame and shows the agent name beside the command',
    (tester) async {
      await setup(tester);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await openLocal(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      final dynamic session = state.tabs.first.terminal;
      session.executions.begin(
        'printf "%s" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        const McpClientIdentity(
          'a',
          'opencode-client-with-a-long-name',
          version: '1.2.3',
          agentName: 'starxn-agent-name',
        ),
      );
      await tester.pumpAndSettle();

      // The frame exists as a Flutter widget, not as terminal cells.
      final frame = find.byKey(const Key('mcp-execution-frame'));
      expect(frame, findsOneWidget);
      expect(find.byKey(const Key('mcp-execution-agent')), findsOneWidget);
      expect(find.byKey(const Key('mcp-execution-command')), findsOneWidget);
      expect(find.byKey(const Key('mcp-execution-result')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // It sits above the terminal, not inside it, and is fully on screen.
      final frameBox = tester.getRect(frame);
      final terminalBox = tester.getRect(find.byType(TerminalView));
      expect(frameBox.width, greaterThan(0));
      expect(frameBox.height, greaterThan(0));
      expect(frameBox.bottom, lessThanOrEqualTo(terminalBox.top + 0.5));
      expect(frameBox.left, greaterThanOrEqualTo(0));
      expect(frameBox.right, lessThanOrEqualTo(390));
      // The terminal keeps its own space; the frame does not cover output.
      expect(terminalBox.height, greaterThan(100));

      // The agent name is readable: it shows the name, not the full identity.
      final agent = tester.widget<Text>(
        find.byKey(const Key('mcp-execution-agent')),
      );
      expect(agent.data, 'starxn-agent-name');
      expect(agent.maxLines, 1);
      expect(agent.overflow, TextOverflow.ellipsis);
      // Nothing overflows at this width.
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('wide pane shows the full identity and keeps one result line', (
    tester,
  ) async {
    await setup(tester);
    await openLocal(tester);
    final dynamic state = tester.state(find.byType(Workbench));
    final dynamic session = state.tabs.first.terminal;
    session.executions.begin(
      'true',
      const McpClientIdentity(
        'a',
        'p',
        version: '1',
        agentName: 'starxn',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mcp-execution-frame')), findsOneWidget);
    final agent = tester.widget<Text>(
      find.byKey(const Key('mcp-execution-agent')),
    );
    expect(agent.data, contains('starxn'));
    expect(agent.data, contains('#1'));
    final result = tester.widget<Text>(
      find.byKey(const Key('mcp-execution-result')),
    );
    expect(result.maxLines, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('frame disappears when there is no MCP record', (tester) async {
    await setup(tester);
    await openLocal(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mcp-execution-frame')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
