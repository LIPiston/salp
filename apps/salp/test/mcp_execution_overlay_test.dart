import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/mcp_execution.dart';
import 'package:salp/core/mcp_identity.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/mcp_execution_overlay.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'daily_ssh_ux_test.dart' show setup;
import 'workspace_navigation.dart' show openLocal;

const _agent = McpClientIdentity(
  'a',
  'p',
  version: '1',
  agentName: 'starxn-agent-name',
);

bool Function(String) _writer(Terminal terminal) => (text) {
  terminal.write(text);
  return true;
};

/// A record with a reserved region plus a command and one output line.
McpExecutionRecord _executed(
  McpExecutionLog log,
  Terminal terminal,
  String command, {
  String output = 'hello\r\n',
  McpClientIdentity client = _agent,
}) {
  final record = log.begin(command, client);
  record.reserveRegion(terminal.mainBuffer, _writer(terminal));
  terminal.write('\$ $command\r\n$output');
  record.extendRegion();
  return record;
}

Offset _cell(int column, int row) => Offset(column * 10.0, row * 20.0);

void main() {
  group('frame geometry', () {
    test('spans the viewport width and ends at the row after the body', () {
      final geometry = resolveMcpFrameGeometry(
        cellTopLeft: _cell,
        viewWidth: 20,
        headerRow: 4,
        headerRows: 2,
        startRow: 6,
        endRow: 8,
        endColumn: 5,
      )!;
      // Full terminal viewport width: column 0 to column viewWidth.
      expect(geometry.frame.left, 0);
      expect(geometry.frame.right, 200);
      expect(geometry.frame.top, 80, reason: 'header row 4');
      expect(geometry.header.bottom, 120, reason: 'two reserved rows');
      expect(geometry.bodyTop, 120, reason: 'first command row');
      // end at column 5 means the body owns row 8, so the bottom is row 9's top.
      expect(geometry.frame.bottom, 180);
    });

    test('end at column 0 already sits below the body', () {
      final geometry = resolveMcpFrameGeometry(
        cellTopLeft: _cell,
        viewWidth: 20,
        headerRow: 4,
        headerRows: 2,
        startRow: 6,
        endRow: 9,
        endColumn: 0,
      )!;
      expect(geometry.frame.bottom, 180, reason: 'row 9 top, not row 10 top');
      expect(geometry.bodyTop, 120);
    });

    test('bodyTop never crosses into the reserved header rows', () {
      final geometry = resolveMcpFrameGeometry(
        cellTopLeft: _cell,
        viewWidth: 20,
        headerRow: 4,
        headerRows: 2,
        startRow: 6,
        endRow: 6,
        endColumn: 4,
      )!;
      expect(geometry.bodyTop, greaterThanOrEqualTo(geometry.header.bottom));
      expect(geometry.frame.bottom, greaterThan(geometry.bodyTop));
    });

    test('rejects inverted, degenerate and out-of-order regions', () {
      // start above the reserved rows.
      expect(
        resolveMcpFrameGeometry(
          cellTopLeft: _cell,
          viewWidth: 20,
          headerRow: 4,
          headerRows: 2,
          startRow: 5,
          endRow: 8,
          endColumn: 1,
        ),
        isNull,
      );
      // end before start.
      expect(
        resolveMcpFrameGeometry(
          cellTopLeft: _cell,
          viewWidth: 20,
          headerRow: 4,
          headerRows: 2,
          startRow: 6,
          endRow: 5,
          endColumn: 1,
        ),
        isNull,
      );
      // end on the start row but before it.
      expect(
        resolveMcpFrameGeometry(
          cellTopLeft: _cell,
          viewWidth: 20,
          headerRow: 4,
          headerRows: 2,
          startRow: 6,
          endRow: 6,
          endColumn: 0,
        ),
        isNull,
        reason: 'a zero-height body is a ghost frame',
      );
      // header above the buffer.
      expect(
        resolveMcpFrameGeometry(
          cellTopLeft: _cell,
          viewWidth: 20,
          headerRow: -1,
          headerRows: 2,
          startRow: 1,
          endRow: 2,
          endColumn: 1,
        ),
        isNull,
      );
      // no columns.
      expect(
        resolveMcpFrameGeometry(
          cellTopLeft: _cell,
          viewWidth: 0,
          headerRow: 0,
          headerRows: 2,
          startRow: 2,
          endRow: 3,
          endColumn: 1,
        ),
        isNull,
      );
      // degenerate rows.
      expect(
        resolveMcpFrameGeometry(
          cellTopLeft: _cell,
          viewWidth: 20,
          headerRow: 0,
          headerRows: 0,
          startRow: 0,
          endRow: 1,
          endColumn: 1,
        ),
        isNull,
      );
    });

    test('scroll and padding offsets come from the cell mapper', () {
      // The mapper is the vendored getOffset translated by the grid origin:
      // scroll moves every edge together and never changes the size.
      Offset scrolled(int column, int row) =>
          _cell(column, row) + const Offset(12, -40);
      final geometry = resolveMcpFrameGeometry(
        cellTopLeft: scrolled,
        viewWidth: 20,
        headerRow: 4,
        headerRows: 2,
        startRow: 6,
        endRow: 8,
        endColumn: 5,
      )!;
      expect(geometry.frame.left, 12);
      expect(geometry.frame.top, 40);
      expect(geometry.frame.width, 200);
      expect(geometry.frame.height, 100);
    });
  });

  group('header text', () {
    test('is agent, local HH:mm:ss and #sequence, never the UUID', () {
      final log = McpExecutionLog();
      final record = log.begin('true', _agent);
      final header = McpHeaderText.of(record);
      final started = record.startedAt.toLocal();
      expect(header.agent, 'starxn-agent-name');
      expect(header.sequence, '#1');
      expect(
        header.time,
        '${started.hour.toString().padLeft(2, '0')}:'
        '${started.minute.toString().padLeft(2, '0')}:'
        '${started.second.toString().padLeft(2, '0')}',
      );
      expect(header.time, matches(RegExp(r'^\d{2}:\d{2}:\d{2}$')));
      expect(header.meta, '${header.time} · #1');
      expect(
        [header.agent, header.time, header.meta].join(' '),
        isNot(contains(record.id)),
      );
    });

    test('sequence follows the log order', () {
      final log = McpExecutionLog();
      log.begin('one', _agent);
      final second = log.begin('two', _agent);
      expect(McpHeaderText.of(second).sequence, '#2');
    });
  });

  group('region filtering', () {
    test('an empty record is not drawable', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = log.begin('true', _agent);
      expect(record.region, isNull);
      record.reserveRegion(terminal.mainBuffer, _writer(terminal));
      expect(record.region!.valid, isTrue);
      expect(record.region!.hasBody, isFalse);
      expect(record.region!.drawable, isFalse);
    });

    test('a real execution is drawable and writes no frame characters', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = _executed(log, terminal, 'echo hi');
      expect(record.region!.drawable, isTrue);
      final text = terminal.buffer.getText();
      expect(text, contains('\$ echo hi'));
      for (final border in ['╭', '│', '╰', '─']) {
        expect(text, isNot(contains(border)), reason: 'leaked $border');
      }
      expect(text, isNot(contains('starxn-agent-name')));
    });

    test('ED and a detached anchor stop being drawable', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = _executed(log, terminal, 'echo hi');
      expect(record.region!.drawable, isTrue);
      terminal.write('\x1b[2J');
      expect(record.region!.drawable, isFalse);

      final second = Terminal();
      final other = _executed(log, second, 'echo again');
      expect(other.region!.drawable, isTrue);
      other.invalidateRegion();
      expect(other.region, isNull);
    });
  });

  group('overlay widget', () {
    testWidgets('no records and an empty reserved region draw no pixels', (
      tester,
    ) async {
      final harness = await _mount(tester, const Size(390, 844));
      expect(_recordPaint(tester).invocations, isEmpty);
      final record = harness.session.executions.begin('true', _agent);
      record.reserveRegion(
        harness.session.terminal.mainBuffer,
        _writer(harness.session.terminal),
      );
      await tester.pumpAndSettle();
      expect(_recordPaint(tester).paragraphs, isEmpty);
      expect(_borders(_recordPaint(tester)), isEmpty);
    });

    testWidgets('wide header is centred and separates the first command row', (
      tester,
    ) async {
      final harness = await _mount(tester, const Size(1440, 900));
      final record = _executed(
        harness.session.executions,
        harness.session.terminal,
        'echo one',
      );
      await tester.pumpAndSettle();
      final canvas = _recordPaint(tester);
      expect(canvas.paragraphs, hasLength(2));
      final agent = canvas.paragraphs[0].bounds;
      final meta = canvas.paragraphs[1].bounds;
      final render = harness.terminalKey.currentState!.renderTerminal;
      final left = render.getOffset(record.region!.header.offset).dx + 12;
      final right =
          render
              .getOffset(
                CellOffset(
                  harness.session.terminal.viewWidth,
                  record.region!.header.offset.y,
                ),
              )
              .dx +
          12;
      expect((agent.left + meta.right) / 2, closeTo((left + right) / 2, 1));
      final bodyTop = render.getOffset(record.region!.start.offset).dy + 12;
      expect(agent.bottom, lessThan(bodyTop));
      expect(meta.bottom, lessThan(bodyTop));
      expect(
        canvas.invocations.any(
          (call) =>
              call.invocation.memberName == #drawLine &&
              (call.invocation.positionalArguments[0] as Offset).dy == bodyTop,
        ),
        isTrue,
      );
    });

    testWidgets('long agent only ellipsizes itself on a wide pane', (
      tester,
    ) async {
      final harness = await _mount(tester, const Size(1440, 900));
      _executed(
        harness.session.executions,
        harness.session.terminal,
        'true',
        client: McpClientIdentity('a', 'p', agentName: 'hermes-' * 200),
      );
      await tester.pumpAndSettle();
      final canvas = _recordPaint(tester);
      expect(canvas.paragraphs, hasLength(2));
      expect(canvas.paragraphs.first.exceeded, isTrue);
      expect(canvas.paragraphs.last.exceeded, isFalse);
      expect(
        canvas.paragraphs.first.bounds.center.dy,
        closeTo(canvas.paragraphs.last.bounds.center.dy, 1),
      );
    });

    for (final width in [390.0, 224.0]) {
      testWidgets('narrow $width keeps metadata in the second reserved row', (
        tester,
      ) async {
        final harness = await _mount(tester, Size(width, 844));
        if (width == 224) {
          harness.session.terminal.resize(20, 40);
        }
        final record = _executed(
          harness.session.executions,
          harness.session.terminal,
          'echo narrow',
          client: McpClientIdentity('a', 'p', agentName: 'hermes-' * 50),
        );
        // Proves that inherited accessibility scaling never scales this title.
        await tester.pumpWidget(
          harness.build(textScaler: TextScaler.linear(3)),
        );
        await tester.pumpAndSettle();
        final canvas = _recordPaint(tester);
        expect(canvas.paragraphs, hasLength(2));
        final agent = canvas.paragraphs.first;
        final meta = canvas.paragraphs.last;
        expect(agent.exceeded, isTrue);
        expect(meta.exceeded, isFalse);
        final render = harness.terminalKey.currentState!.renderTerminal;
        final top = render.getOffset(record.region!.header.offset).dy + 12;
        final bodyTop = render.getOffset(record.region!.start.offset).dy + 12;
        final right =
            render
                .getOffset(
                  CellOffset(
                    harness.session.terminal.viewWidth,
                    record.region!.header.offset.y,
                  ),
                )
                .dx +
            12;
        expect(agent.bounds.top, greaterThanOrEqualTo(top));
        expect(agent.bounds.bottom, lessThanOrEqualTo(meta.bounds.top));
        expect(meta.bounds.right, lessThan(right));
        expect(meta.bounds.bottom, lessThanOrEqualTo(bodyTop));
        expect(meta.bounds.height, lessThanOrEqualTo(render.cellSize.height));
        if (width == 224) expect(harness.session.terminal.viewWidth, 20);
      });
    }

    testWidgets(
      'two frames paint, grow on output, and stop at each end anchor',
      (tester) async {
        final harness = await _mount(tester, const Size(1440, 900));
        final log = harness.session.executions;
        final terminal = harness.session.terminal;
        final first = _executed(log, terminal, 'echo one');
        first.finish(exitCode: 0);
        final running = _executed(log, terminal, 'echo two', output: 'two');
        await tester.pumpAndSettle();
        final before = _borders(_recordPaint(tester));
        expect(before, hasLength(2));
        expect(
          _recordPaint(tester).paragraphs,
          hasLength(4),
          reason: 'no result footer',
        );
        terminal.write('\r\nmore\r\n');
        running.extendRegion();
        await tester.pumpAndSettle();
        final after = _borders(_recordPaint(tester));
        expect(after.first, before.first);
        expect(after.last.top, before.last.top);
        expect(after.last.bottom, greaterThan(before.last.bottom));
        final render = harness.terminalKey.currentState!.renderTerminal;
        expect(
          after.last.bottom,
          closeTo(
            render.getOffset(running.region!.end.offset).dy + 12 - 0.5,
            0.01,
          ),
        );
        running.finish(exitCode: 7);
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), after);
        terminal.write('human output\r\n');
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), after);
        expect(terminal.buffer.getText(), isNot(contains('starxn-agent-name')));
      },
    );

    testWidgets(
      'future blank ED0 preserves old frames and an active frame can grow',
      (tester) async {
        final harness = await _mount(tester, const Size(1440, 900));
        final terminal = harness.session.terminal;
        final log = harness.session.executions;
        final history = _executed(
          log,
          terminal,
          'old',
          output: 'ED0_HISTORY\r\n',
        )..finish(exitCode: 0);
        final active = _executed(
          log,
          terminal,
          'active',
          output: 'ED0_ACTIVE\r\n',
        );
        final region = active.region!;
        final headerRow = region.header.offset.y;
        final startRow = region.start.offset.y;
        final endRow = region.end.offset.y;
        await tester.pumpAndSettle();
        final before = _borders(_recordPaint(tester));
        expect(before, hasLength(2));
        expect(region.end.offset.x, 0);

        // CUP is one-based. Erase a blank row strictly after the exclusive end.
        terminal.write('\x1b[${endRow + 2};1H\x1b[0J');
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED0_HISTORY'));
        expect(terminal.buffer.getText(), contains('ED0_ACTIVE'));
        expect(history.region!.drawable, isTrue);
        expect(region.drawable, isTrue);
        expect(_borders(_recordPaint(tester)), before);

        terminal.write('ED0_CONTINUED\r\n');
        active.extendRegion();
        await tester.pumpAndSettle();
        expect(active.finished, isFalse);
        expect(region.header.offset.y, headerRow);
        expect(region.start.offset.y, startRow);
        expect(region.end.offset.y, greaterThan(endRow));
        expect(region.drawable, isTrue);
        expect(terminal.buffer.getText(), contains('ED0_CONTINUED'));
        final after = _borders(_recordPaint(tester));
        expect(after, hasLength(2));
        expect(after.first, before.first);
        expect(after.last.top, before.last.top);
        expect(after.last.bottom, greaterThan(before.last.bottom));
      },
    );

    testWidgets(
      'ED0 at a partial-line exclusive end preserves the painted body',
      (tester) async {
        final harness = await _mount(tester, const Size(1440, 900));
        final terminal = harness.session.terminal;
        final record = _executed(
          harness.session.executions,
          terminal,
          'tail',
          output: 'ED0_TAIL',
        );
        final region = record.region!;
        final end = region.end.offset;
        expect(end.x, 8);
        terminal.write('OUTSIDE_TAIL');
        await tester.pumpAndSettle();
        final before = _borders(_recordPaint(tester));
        expect(before, hasLength(1));
        expect(terminal.buffer.getText(), contains('ED0_TAILOUTSIDE_TAIL'));

        terminal.write('\x1b[${end.y + 1};${end.x + 1}H\x1b[0J');
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED0_TAIL'));
        expect(terminal.buffer.getText(), isNot(contains('OUTSIDE_TAIL')));
        expect(region.drawable, isTrue);
        expect(_borders(_recordPaint(tester)), before);

        // Erasing the final body cell is an intersection, one column earlier.
        terminal.write('\x1b[${end.y + 1};${end.x}H\x1b[0J');
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED0_TAI'));
        expect(terminal.buffer.getText(), isNot(contains('ED0_TAIL')));
        expect(region.valid, isFalse);
        expect(region.drawable, isFalse);
        expect(_borders(_recordPaint(tester)), isEmpty);
        terminal.write('L');
        record.extendRegion();
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED0_TAIL'));
        expect(region.drawable, isFalse);
        expect(_borders(_recordPaint(tester)), isEmpty);
      },
    );

    testWidgets(
      'ED0 at end column zero excludes the next row from the old frame',
      (tester) async {
        final harness = await _mount(tester, const Size(390, 844));
        final terminal = harness.session.terminal;
        final record = _executed(
          harness.session.executions,
          terminal,
          'boundary',
          output: 'ED0_BOUNDARY\r\n',
        )..finish(exitCode: 0);
        final region = record.region!;
        final endRow = region.end.offset.y;
        expect(region.end.offset.x, 0);
        terminal.write('OUTSIDE_NEXT_ROW');
        await tester.pumpAndSettle();
        final before = _borders(_recordPaint(tester));
        expect(before, hasLength(1));
        expect(terminal.buffer.getText(), contains('OUTSIDE_NEXT_ROW'));

        terminal.write('\x1b[${endRow + 1};1H\x1b[0J');
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), isNot(contains('OUTSIDE_NEXT_ROW')));
        expect(terminal.buffer.getText(), contains('ED0_BOUNDARY'));
        expect(region.drawable, isTrue);
        expect(_borders(_recordPaint(tester)), before);

        // One row earlier really erases the final body row and must invalidate.
        terminal.write('\x1b[$endRow;1H\x1b[0J');
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), isNot(contains('ED0_BOUNDARY')));
        expect(region.valid, isFalse);
        expect(region.drawable, isFalse);
        expect(_borders(_recordPaint(tester)), isEmpty);

        terminal.write('ED0_BOUNDARY\r\n');
        record.extendRegion();
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED0_BOUNDARY'));
        expect(region.valid, isFalse, reason: 'rewriting cannot revive a frame');
        expect(region.drawable, isFalse);
        expect(_borders(_recordPaint(tester)), isEmpty);
      },
    );

    testWidgets(
      'intersecting ED0 removes only its frame and stays invalid after output',
      (tester) async {
        final harness = await _mount(tester, const Size(1440, 900));
        final terminal = harness.session.terminal;
        final log = harness.session.executions;
        final history = _executed(
          log,
          terminal,
          'keep',
          output: 'ED0_KEEP\r\n',
        )..finish(exitCode: 0);
        final victim = _executed(
          log,
          terminal,
          'erase',
          output: 'ED0_ERASE\r\n',
        );
        final region = victim.region!;
        await tester.pumpAndSettle();
        final before = _borders(_recordPaint(tester));
        expect(before, hasLength(2));
        expect(terminal.buffer.getText(), contains('ED0_ERASE'));

        terminal.write('\x1b[${region.start.offset.y + 1};1H\x1b[0J');
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED0_KEEP'));
        expect(terminal.buffer.getText(), isNot(contains('ED0_ERASE')));
        expect(history.region!.drawable, isTrue);
        expect(region.valid, isFalse);
        expect(region.drawable, isFalse);
        expect(_borders(_recordPaint(tester)), [before.first]);

        terminal.write('ED0_REPLACEMENT\r\n');
        victim.extendRegion();
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED0_REPLACEMENT'));
        expect(region.valid, isFalse);
        expect(region.drawable, isFalse);
        expect(_borders(_recordPaint(tester)), [before.first]);
      },
    );

    testWidgets(
      'intersecting ED1 removes its frame while a later frame remains',
      (tester) async {
        final harness = await _mount(tester, const Size(390, 844));
        final terminal = harness.session.terminal;
        final log = harness.session.executions;
        final victim = _executed(
          log,
          terminal,
          'erase',
          output: 'ED1_ERASE\r\n',
        )..finish(exitCode: 0);
        final region = victim.region!;
        final lastBodyRow = region.end.offset.y - 1;
        final later = _executed(
          log,
          terminal,
          'keep',
          output: 'ED1_LATER\r\n',
        )..finish(exitCode: 0);
        await tester.pumpAndSettle();
        final before = _borders(_recordPaint(tester));
        expect(before, hasLength(2));
        expect(terminal.buffer.getText(), contains('ED1_ERASE'));
        expect(terminal.buffer.getText(), contains('ED1_LATER'));

        terminal.write(
          '\x1b[${lastBodyRow + 1};${terminal.viewWidth}H\x1b[1J',
        );
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), isNot(contains('ED1_ERASE')));
        expect(terminal.buffer.getText(), contains('ED1_LATER'));
        expect(region.valid, isFalse);
        expect(region.drawable, isFalse);
        expect(later.region!.drawable, isTrue);
        expect(_borders(_recordPaint(tester)), [before.last]);

        terminal.write('\x1b[${lastBodyRow + 1};1HED1_ERASE\r\n');
        victim.extendRegion();
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED1_ERASE'));
        expect(region.valid, isFalse);
        expect(region.drawable, isFalse);
        expect(later.region!.drawable, isTrue);
        expect(_borders(_recordPaint(tester)), [before.last]);
      },
    );

    testWidgets(
      'ED1 keeps untouched scrollback drawable and paints it when revealed',
      (tester) async {
        final harness = await _mount(tester, const Size(1440, 900));
        final terminal = harness.session.terminal;
        final log = harness.session.executions;
        final history = _executed(
          log,
          terminal,
          'history',
          output: 'ED1_SCROLLBACK\r\n',
        )..finish(exitCode: 0);
        for (var row = 0; row < terminal.viewHeight + 8; row++) {
          terminal.write('padding $row\r\n');
        }
        final victim = _executed(
          log,
          terminal,
          'erase',
          output: 'ED1_VIEWPORT\r\n',
        )..finish(exitCode: 0);
        final later = _executed(
          log,
          terminal,
          'later',
          output: 'ED1_FUTURE\r\n',
        )..finish(exitCode: 0);
        final buffer = terminal.mainBuffer;
        expect(history.region!.end.offset.y, lessThan(buffer.scrollBack));
        final lastBodyRow = victim.region!.end.offset.y - 1;
        final screenRow = lastBodyRow - buffer.scrollBack + 1;
        expect(screenRow, inInclusiveRange(1, terminal.viewHeight));
        await tester.pumpAndSettle();
        harness.scroll.jumpTo(harness.scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final before = _borders(_recordPaint(tester));
        expect(before, hasLength(2), reason: 'history starts offscreen');
        expect(terminal.buffer.getText(), contains('ED1_VIEWPORT'));

        terminal.write('\x1b[$screenRow;${terminal.viewWidth}H\x1b[1J');
        await tester.pumpAndSettle();
        expect(terminal.buffer.getText(), contains('ED1_SCROLLBACK'));
        expect(terminal.buffer.getText(), isNot(contains('ED1_VIEWPORT')));
        expect(terminal.buffer.getText(), contains('ED1_FUTURE'));
        expect(history.region!.drawable, isTrue);
        expect(victim.region!.drawable, isFalse);
        expect(later.region!.drawable, isTrue);
        expect(_borders(_recordPaint(tester)), [before.last]);

        harness.scroll.jumpTo(0);
        await tester.pumpAndSettle();
        final revealed = _borders(_recordPaint(tester));
        expect(revealed, hasLength(1));
        expect(
          revealed.single.top,
          closeTo(
            harness.terminalKey.currentState!.renderTerminal
                    .getOffset(history.region!.header.offset)
                    .dy +
                12.5,
            0.01,
          ),
        );
        expect(victim.region!.drawable, isFalse);
      },
    );

    testWidgets(
      'scroll clips offscreen frames and resize reflows the painted bounds',
      (tester) async {
        final harness = await _mount(tester, const Size(1440, 900));
        final terminal = harness.session.terminal;
        final record = _executed(
          harness.session.executions,
          terminal,
          'echo ${'x' * 120}',
          output: '${'y' * 120}\r\n',
        );
        await tester.pumpAndSettle();
        final wide = _borders(_recordPaint(tester)).single;
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        final narrow = _borders(_recordPaint(tester)).single;
        expect(narrow.width, lessThan(wide.width));
        expect(narrow.height, greaterThan(wide.height));
        for (var i = 0; i < 100; i++) {
          terminal.write('history $i\r\n');
        }
        await tester.pumpAndSettle();
        expect(
          _borders(_recordPaint(tester)),
          isEmpty,
          reason: 'outside viewport',
        );
        harness.scroll.jumpTo(0);
        await tester.pumpAndSettle();
        final revealed = _borders(_recordPaint(tester)).single;
        harness.scroll.jumpTo(
          harness.terminalKey.currentState!.renderTerminal.cellSize.height,
        );
        await tester.pumpAndSettle();
        final scrolled = _recordPaint(tester);
        expect(_borders(scrolled).single.top, lessThan(revealed.top));
        final clip =
            scrolled.invocations
                    .firstWhere(
                      (call) => call.invocation.memberName == #clipRect,
                    )
                    .invocation
                    .positionalArguments
                    .first
                as Rect;
        expect(clip.top, 12);
        expect(record.region!.drawable, isTrue);
      },
    );

    testWidgets(
      'alt, locked, invalid, detached and foreign buffers paint nothing',
      (tester) async {
        final harness = await _mount(tester, const Size(390, 844));
        final terminal = harness.session.terminal;
        final record = _executed(
          harness.session.executions,
          terminal,
          'echo hi',
        );
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), hasLength(1));
        terminal.write('\x1b[?1049h');
        await tester.pumpAndSettle();
        expect(_recordPaint(tester).paragraphs, isEmpty);
        terminal.write('\x1b[?1049l');
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), hasLength(1));
        harness.session.setLocked(true);
        await tester.pumpAndSettle();
        expect(_recordPaint(tester).paragraphs, isEmpty);
        harness.session.setLocked(false);
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), hasLength(1));
        record.region!.header.dispose();
        terminal.write('tick');
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), isEmpty);
        terminal.write('\r\n');
        _executed(harness.session.executions, terminal, 'true');
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), hasLength(1));
        terminal.write('\x1b[2J');
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), isEmpty);
        _executed(harness.session.executions, Terminal(), 'foreign');
        await tester.pumpAndSettle();
        expect(_borders(_recordPaint(tester)), isEmpty);
      },
    );

    testWidgets(
      'listeners follow log eviction, widget replacement and disposal',
      (tester) async {
        final harness = await _mount(tester, const Size(390, 844));
        final record = _TrackedRecord();
        harness.session.executions.records.add(record);
        final first = harness.session.executions.begin('trigger', _agent);
        await tester.pumpAndSettle();
        expect(record.listenerCount, 1);
        for (var i = 0; i < 3; i++) {
          first.markSent();
        }
        expect(record.listenerCount, 1, reason: 'no duplicate subscriptions');
        record.finish(exitCode: 0);
        for (var i = 0; i < 101; i++) {
          harness.session.executions.begin('evict', _agent).finish(exitCode: 0);
        }
        await tester.pumpAndSettle();
        expect(harness.session.executions.records, isNot(contains(record)));
        expect(record.listenerCount, 0);
        final other = _Harness();
        await tester.pumpWidget(other.build());
        await tester.pumpAndSettle();
        expect(harness.session.listening, isFalse);
        expect(harness.scroll.listening, isFalse);
        expect(other.session.listening, isTrue);
        await tester.pumpWidget(const SizedBox());
        expect(other.session.listening, isFalse);
        expect(other.scroll.listening, isFalse);
        record.markSent();
        other.session.setLocked(true);
        expect(tester.takeException(), isNull);
        other.scroll.dispose();
        other.focus.dispose();
        other.controller.dispose();
        await other.session.close();
        other.session.dispose();
        record.dispose();
      },
    );

    testWidgets(
      'foreground stays pointer transparent for focus and selection',
      (tester) async {
        final harness = await _mount(tester, const Size(390, 844));
        final record = _executed(
          harness.session.executions,
          harness.session.terminal,
          'echo copy',
        );
        await tester.pumpAndSettle();
        final paint = tester
            .widgetList<CustomPaint>(
              find.descendant(
                of: find.byType(McpExecutionOverlay),
                matching: find.byType(CustomPaint),
              ),
            )
            .firstWhere((paint) => paint.foregroundPainter != null);
        expect(paint.foregroundPainter!.hitTest(Offset.zero), isFalse);
        final render = harness.terminalKey.currentState!.renderTerminal;
        final location = render.localToGlobal(
          render.getOffset(record.region!.start.offset) + const Offset(4, 4),
        );
        await tester.tapAt(location);
        await tester.pump(const Duration(milliseconds: 350));
        expect(harness.focus.hasFocus, isTrue);
        render.selectCharacters(
          render.getOffset(record.region!.start.offset),
          render.getOffset(CellOffset(11, record.region!.start.offset.y)),
        );
        final selected = harness.session.terminal.buffer.getText(
          harness.controller.selection!,
        );
        expect(selected, contains('echo copy'));
        expect(selected, isNot(contains('starxn-agent-name')));
      },
    );

    testWidgets('paints nothing without a record and adds no row', (
      tester,
    ) async {
      await setup(tester);
      await openLocal(tester);
      await tester.pumpAndSettle();

      final overlay = find.byType(McpExecutionOverlay);
      expect(overlay, findsOneWidget);
      // The original toolbar and the original top frame are untouched.
      expect(find.byKey(const Key('session-toolbar')), findsOneWidget);
      expect(find.byKey(const Key('mcp-execution-frame')), findsNothing);

      final terminalBox = tester.getRect(find.byType(TerminalView));
      expect(terminalBox.height, greaterThan(100));
      // The overlay wraps the terminal: same box, no extra row.
      expect(tester.getRect(overlay), terminalBox);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'keeps the toolbar, the top frame and the new overlay at once',
      (tester) async {
        await setup(tester);
        await openLocal(tester);
        final dynamic state = tester.state(find.byType(Workbench));
        final dynamic session = state.tabs.first.terminal;
        session.executions.begin('true', _agent);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('session-toolbar')), findsOneWidget);
        expect(find.byKey(const Key('mcp-execution-frame')), findsOneWidget);
        expect(find.byKey(const Key('mcp-execution-agent')), findsOneWidget);
        expect(find.byType(McpExecutionOverlay), findsOneWidget);
        // The top Column is not compressed: the frame sits above the terminal.
        final frameBox = tester.getRect(
          find.byKey(const Key('mcp-execution-frame')),
        );
        final terminalBox = tester.getRect(find.byType(TerminalView));
        expect(frameBox.bottom, lessThanOrEqualTo(terminalBox.top + 0.5));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('draws a frame for a running and a finished execution', (
      tester,
    ) async {
      await setup(tester);
      await openLocal(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      final dynamic session = state.tabs.first.terminal;
      final Terminal terminal = session.terminal;
      final log = session.executions;

      final finished = _executed(log, terminal, 'echo one');
      finished.finish(exitCode: 0);
      final running = _executed(log, terminal, 'echo two', output: 'two\r\n');
      await tester.pumpAndSettle();

      expect(find.byType(McpExecutionOverlay), findsOneWidget);
      expect(finished.region!.drawable, isTrue);
      expect(running.region!.drawable, isTrue);
      expect(running.finished, isFalse);
      // Nothing the frame paints reaches the terminal cells.
      final text = terminal.buffer.getText();
      expect(text, contains('\$ echo one'));
      expect(text, contains('\$ echo two'));
      expect(text, isNot(contains('╭')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('20-column pane keeps the region through a resize', (
      tester,
    ) async {
      await setup(tester);
      await openLocal(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      final dynamic session = state.tabs.first.terminal;
      final Terminal terminal = session.terminal;
      final log = session.executions;
      final record = _executed(
        log,
        terminal,
        'printf "%s" ${'x' * 60}',
        output: '${'y' * 60}\r\n',
      );
      await tester.pumpAndSettle();
      expect(record.region!.drawable, isTrue);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(record.region!.drawable, isTrue, reason: 'narrow reflow');
      // The reserved rows are still blank, so the header never covers text.
      final headerRow = record.region!.header.offset.y;
      expect(terminal.mainBuffer.lines[headerRow].getTrimmedLength(), 0);
      expect(terminal.mainBuffer.lines[headerRow + 1].getTrimmedLength(), 0);
      expect(
        record.region!.start.offset.y,
        headerRow + record.region!.headerRows,
      );
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();
      expect(record.region!.drawable, isTrue, reason: 'wide reflow');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('alt screen, locked session and no records paint nothing', (
      tester,
    ) async {
      await setup(tester);
      await openLocal(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      final dynamic session = state.tabs.first.terminal;
      final Terminal terminal = session.terminal;
      final log = session.executions;
      final record = _executed(log, terminal, 'echo hi');
      await tester.pumpAndSettle();
      expect(record.region!.drawable, isTrue);

      terminal.write('\x1b[?1049h');
      await tester.pumpAndSettle();
      expect(terminal.isUsingAltBuffer, isTrue);
      // The main region survives, but the overlay must not paint over alt.
      expect(record.region!.valid, isTrue);
      expect(tester.takeException(), isNull);

      terminal.write('\x1b[?1049l');
      await tester.pumpAndSettle();
      expect(terminal.isUsingAltBuffer, isFalse);

      session.setLocked(true);
      await tester.pumpAndSettle();
      expect(session.input.locked, isTrue);
      expect(tester.takeException(), isNull);

      session.setLocked(false);
      await tester.pumpAndSettle();
      expect(session.input.locked, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a scrolled pane still paints without an exception', (
      tester,
    ) async {
      await setup(tester);
      await openLocal(tester);
      final dynamic state = tester.state(find.byType(Workbench));
      final dynamic session = state.tabs.first.terminal;
      final Terminal terminal = session.terminal;
      final log = session.executions;
      final record = _executed(log, terminal, 'echo hi');
      for (var i = 0; i < 120; i++) {
        terminal.write('line $i\r\n');
      }
      await tester.pumpAndSettle();
      expect(record.region!.drawable, isTrue);

      final view = tester.widget<TerminalView>(find.byType(TerminalView));
      final render = (view.key! as GlobalKey<TerminalViewState>)
          .currentState!
          .renderTerminal;
      final before = render.getOffset(record.region!.header.offset);
      // Scroll up; the frame follows the vendored offset.
      view.scrollController!.jumpTo(0);
      await tester.pumpAndSettle();
      final after = render.getOffset(record.region!.header.offset);
      expect(after.dy, isNot(before.dy));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}

class _ParagraphPaint {
  _ParagraphPaint(ui.Paragraph paragraph, Offset offset)
    : bounds = Rect.fromLTWH(
        offset.dx,
        offset.dy,
        paragraph.longestLine,
        paragraph.height,
      ),
      exceeded = paragraph.didExceedMaxLines;

  final Rect bounds;
  final bool exceeded;
}

class _Canvas extends TestRecordingCanvas {
  final paragraphs = <_ParagraphPaint>[];

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    // Capture metrics before TextPainter disposes its paragraph.
    paragraphs.add(_ParagraphPaint(paragraph, offset));
  }
}

_Canvas _recordPaint(WidgetTester tester) {
  final paint = tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(McpExecutionOverlay),
          matching: find.byType(CustomPaint),
        ),
      )
      .firstWhere((paint) => paint.foregroundPainter != null);
  final canvas = _Canvas();
  paint.foregroundPainter!.paint(
    canvas,
    tester.getSize(find.byType(McpExecutionOverlay)),
  );
  return canvas;
}

class _Harness {
  final session = _TrackedSession();
  final terminalKey = GlobalKey<TerminalViewState>();
  final scroll = _TrackedScroll();
  final focus = FocusNode();
  final controller = TerminalController();

  Widget build({TextScaler textScaler = TextScaler.noScaling}) => MaterialApp(
    theme: salpTheme(),
    home: MediaQuery(
      data: MediaQueryData(textScaler: textScaler),
      child: Scaffold(
        body: McpExecutionOverlay(
          session: session,
          terminalKey: terminalKey,
          scrollController: scroll,
          child: TerminalView(
            session.terminal,
            key: terminalKey,
            scrollController: scroll,
            focusNode: focus,
            controller: controller,
            padding: const EdgeInsets.all(12),
            textStyle: salpTerminalStyle(const AppearanceSettings()),
            textScaler: TextScaler.noScaling,
            theme: salpTerminalTheme(const AppearanceSettings()),
          ),
        ),
      ),
    ),
  );
}

class _TrackedSession extends TerminalSession {
  _TrackedSession() : super('overlay');
  bool get listening => hasListeners;
}

class _TrackedScroll extends ScrollController {
  bool get listening => hasListeners;
}

Future<_Harness> _mount(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final harness = _Harness();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    harness.scroll.dispose();
    harness.focus.dispose();
    harness.controller.dispose();
    await harness.session.close();
    harness.session.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(harness.build());
  await tester.pumpAndSettle();
  return harness;
}

List<Rect> _borders(_Canvas canvas) => canvas.invocations
    .where(
      (call) =>
          call.invocation.memberName == #drawRect &&
          (call.invocation.positionalArguments[1] as Paint).style ==
              PaintingStyle.stroke,
    )
    .map((call) => call.invocation.positionalArguments.first as Rect)
    .toList();

class _TrackedRecord extends McpExecutionRecord {
  _TrackedRecord() : super(0, 'listener', _agent);
  final _listeners = <VoidCallback>{};
  int get listenerCount => _listeners.length;

  @override
  void addListener(VoidCallback listener) {
    _listeners.add(listener);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
    super.removeListener(listener);
  }
}
