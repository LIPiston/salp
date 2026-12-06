import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/mcp_execution.dart';
import 'package:salp/core/mcp_identity.dart';
import 'package:xterm/xterm.dart';

/// A [TerminalSession.writeExecution]-like callback that actually feeds the
/// text into [terminal] and reports success.
bool Function(String) _writer(Terminal terminal) {
  return (String text) {
    terminal.write(text);
    return true;
  };
}

/// Polls [predicate] until it holds, yielding to the event loop between
/// checks. The fake transport delivers bytes asynchronously, so tests wait on
/// the observable state instead of a fixed sleep.
Future<void> _waitFor(bool Function() predicate) async {
  final limit = DateTime.now().add(const Duration(seconds: 2));
  while (!predicate() && DateTime.now().isBefore(limit)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('Buffer.displayEraseGeneration', () {
    test('bumps for ED 2 and clear but not resize, reflow, ED 0 or ED 1', () {
      final terminal = Terminal();
      final buffer = terminal.mainBuffer;
      // Keep the cursor off column 0: the vendored ED1 path indexes
      // `getWidth(-1)` when the cursor sits at the start of a line.
      terminal.write('abc');
      final start = buffer.displayEraseGeneration;

      // ED 0/ED 1 are range erases. The whole-display generation must stay put
      // so only regions intersecting the erased range are invalidated.
      buffer.eraseDisplayFromCursor();
      expect(buffer.displayEraseGeneration, start);
      buffer.eraseDisplayToCursor();
      expect(buffer.displayEraseGeneration, start);

      buffer.eraseDisplay();
      expect(buffer.displayEraseGeneration, start + 1);
      buffer.clear();
      expect(buffer.displayEraseGeneration, start + 2);

      // Resize reflows the same content; it must not invalidate anchors.
      terminal.write('content that reflows '.padRight(200, 'x'));
      terminal.resize(40, terminal.viewHeight);
      terminal.resize(120, terminal.viewHeight);
      expect(buffer.displayEraseGeneration, start + 2);
    });
  });

  group('McpExecutionRegion', () {
    test(
      'reserves two blank rows and keeps header/start fixed while end follows',
      () {
        final terminal = Terminal();
        final buffer = terminal.mainBuffer;
        final log = McpExecutionLog();
        final record = log.begin(
          'echo hi',
          const McpClientIdentity('a', 'p', agentName: 'hermes'),
        );
        expect(record.region, isNull);

        expect(record.reserveRegion(buffer, _writer(terminal)), isTrue);

        final region = record.region!;
        expect(region.buffer, same(buffer));
        expect(region.headerRows, 2);
        expect(region.valid, isTrue);
        // The two header rows are reserved but no body has been written yet, so
        // an overlay must not paint a ghost frame.
        expect(region.hasBody, isFalse);
        expect(region.drawable, isFalse);

        final headerY = region.header.offset.y;
        final startY = region.start.offset.y;
        // Two reserved blank rows sit above the command line.
        expect(startY, headerY + 2);
        expect(buffer.lines[headerY].getTrimmedLength(), 0);
        expect(buffer.lines[headerY + 1].getTrimmedLength(), 0);
        expect(region.start.offset, region.end.offset);

        // The command and one output line extend only the end.
        terminal.write('\$ echo hi\r\nhi\r\n');
        record.extendRegion();

        expect(region.valid, isTrue);
        expect(region.hasBody, isTrue);
        expect(region.drawable, isTrue);
        expect(region.header.offset.y, headerY, reason: 'header never moves');
        expect(region.start.offset.y, startY, reason: 'start never moves');
        expect(region.end.offset.y, greaterThan(startY));
        // The frame header text and border never reach the terminal.
        expect(terminal.buffer.getText(), contains('\$ echo hi'));
        expect(terminal.buffer.getText(), isNot(contains('hermes')));
        expect(terminal.buffer.getText(), isNot(contains('╭')));
      },
    );

    test(
      'mid-prompt cursor aligns to a fresh blank line instead of the prompt',
      () {
        final terminal = Terminal();
        // A real shell prompt with the cursor at its end, mid-line.
        terminal.write(r'user@host:~$ ');
        expect(terminal.mainBuffer.cursorX, greaterThan(0));

        final log = McpExecutionLog();
        final record = log.begin('echo hi', const McpClientIdentity('a', 'p'));
        expect(
          record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
          isTrue,
        );

        final region = record.region!;
        expect(region.valid, isTrue);
        expect(region.hasBody, isFalse);
        final headerY = region.header.offset.y;
        // The prompt row is untouched and is not one of the reserved rows; the
        // header sits on fresh blank rows below it.
        expect(terminal.mainBuffer.lines[0].getTrimmedLength(), greaterThan(0));
        expect(headerY, greaterThan(0));
        expect(terminal.mainBuffer.lines[headerY].getTrimmedLength(), 0);
        expect(terminal.mainBuffer.lines[headerY + 1].getTrimmedLength(), 0);
        expect(region.start.offset.y, headerY + 2);
        expect(region.start.offset.x, 0);

        // The remote echo/output then extends the body through the same region.
        terminal.write('echo hi\r\nhi\r\n');
        record.extendRegion();
        expect(region.hasBody, isTrue);
        expect(region.valid, isTrue);
      },
    );

    test('column-zero cursor on a non-empty line still aligns', () {
      final terminal = Terminal();
      // A redrawn prompt leaves the cursor at column 0 with text behind it.
      terminal.write('stale prompt\r');
      expect(terminal.mainBuffer.cursorX, 0);
      expect(terminal.mainBuffer.lines[0].getTrimmedLength(), greaterThan(0));

      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );

      final region = record.region!;
      expect(region.valid, isTrue);
      // The pre-existing text is preserved and is not the header row.
      expect(
        terminal.mainBuffer.lines[0].getText(),
        startsWith('stale prompt'),
      );
      expect(region.header.offset.y, greaterThan(0));
    });

    test('rejected write creates no region and never grows one', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      final before = terminal.mainBuffer.displayEraseGeneration;

      expect(record.reserveRegion(terminal.mainBuffer, (_) => false), isFalse);
      expect(record.region, isNull);
      // A temporary header anchor is released on failure.
      expect(terminal.mainBuffer.displayEraseGeneration, before);
      expect(terminal.buffer.getText().trim(), isEmpty);

      // A later successful write must not materialise an unseen frame.
      record.extendRegion();
      expect(record.region, isNull);
    });

    test('empty body is not drawable and a rejected write keeps end fixed', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      final region = record.region!;
      expect(region.valid, isTrue);
      expect(region.hasBody, isFalse);
      expect(region.drawable, isFalse, reason: 'title-only box is a ghost');

      final start = region.start.offset;
      final end = region.end.offset;

      // The mirror command write is rejected, so the region never grows.
      final mirror = McpExecutionMirror(
        record: record,
        write: (_) => false,
        columns: 80,
        buffer: terminal.mainBuffer,
      );
      mirror.start();
      expect(region.start.offset, start);
      expect(region.end.offset, end);
      expect(region.hasBody, isFalse);
      expect(region.drawable, isFalse);
    });

    test('does not reserve on the alt buffer', () {
      final terminal = Terminal();
      terminal.write('\x1b[?1049h');
      expect(terminal.isUsingAltBuffer, isTrue);

      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.altBuffer, _writer(terminal)),
        isFalse,
      );
      expect(record.region, isNull);
    });

    test('ED 2 and clear invalidate every region', () {
      for (final erase in ['ed2', 'clear']) {
        final terminal = Terminal();
        terminal.resize(40, 20);
        final log = McpExecutionLog();
        final first = log.begin('true', const McpClientIdentity('a', 'p'));
        expect(
          first.reserveRegion(terminal.mainBuffer, _writer(terminal)),
          isTrue,
        );
        terminal.write('ONE\r\n');
        first.extendRegion();

        final second = log.begin('false', const McpClientIdentity('a', 'p'));
        expect(
          second.reserveRegion(terminal.mainBuffer, _writer(terminal)),
          isTrue,
        );
        terminal.write('TWO\r\n');
        second.extendRegion();
        expect(first.region!.valid, isTrue);
        expect(second.region!.valid, isTrue);

        if (erase == 'clear') {
          terminal.mainBuffer.clear();
        } else {
          terminal.write('\x1b[2J');
        }
        expect(first.region!.valid, isFalse, reason: '$erase must invalidate');
        expect(second.region!.valid, isFalse, reason: '$erase must invalidate');
      }
    });

    test('ED 0 after the exclusive end keeps history and lets the active region grow', () {
      final terminal = Terminal();
      terminal.resize(40, 20);
      final log = McpExecutionLog();

      final history = log.begin('old', const McpClientIdentity('a', 'p'));
      expect(
        history.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('HISTORY_BODY\r\n');
      history.extendRegion();
      history.finish(exitCode: 0);
      final historyRegion = history.region!;
      expect(historyRegion.valid, isTrue);

      final active = log.begin('running', const McpClientIdentity('a', 'p'));
      expect(
        active.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('ACTIVE_BODY\r\n');
      active.extendRegion();
      final activeRegion = active.region!;
      final activeEndY = activeRegion.end.offset.y;
      expect(activeRegion.valid, isTrue);

      // A normal prompt sits on the row at the region's column-zero end and
      // the shell redraws it with ED 0, which starts at that cursor.
      terminal.write('prompt> ');
      terminal.write('\x1b[0J');

      expect(
        historyRegion.valid,
        isTrue,
        reason: 'the history body is above the erased range',
      );
      expect(
        activeRegion.valid,
        isTrue,
        reason: 'ED 0 starts at the exclusive end, not inside the region',
      );
      final text = terminal.buffer.getText();
      expect(text, contains('HISTORY_BODY'));
      expect(text, contains('ACTIVE_BODY'));

      // The surviving active region can keep extending after the redraw.
      terminal.write('more\r\n');
      active.extendRegion();
      expect(activeRegion.valid, isTrue);
      expect(activeRegion.end.offset.y, greaterThan(activeEndY));
    });

    test('ED 0 that reaches a region body invalidates only that region', () {
      final terminal = Terminal();
      terminal.resize(40, 20);
      final log = McpExecutionLog();

      final first = log.begin('first', const McpClientIdentity('a', 'p'));
      expect(
        first.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('FIRST_BODY\r\n');
      first.extendRegion();
      final firstRegion = first.region!;

      final second = log.begin('second', const McpClientIdentity('a', 'p'));
      expect(
        second.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('SECOND_BODY\r\n');
      second.extendRegion();
      final secondRegion = second.region!;
      final secondBodyRow = secondRegion.start.offset.y;
      expect(firstRegion.valid, isTrue);
      expect(secondRegion.valid, isTrue);
      expect(terminal.buffer.getText(), contains('SECOND_BODY'));

      // Put the cursor on the second command row and erase from there down.
      terminal.write('\x1b[${secondBodyRow + 1};1H\x1b[0J');

      expect(secondRegion.valid, isFalse, reason: 'its own body was erased');
      expect(
        firstRegion.valid,
        isTrue,
        reason: 'the first body is above the erased range',
      );
      final text = terminal.buffer.getText();
      expect(text, contains('FIRST_BODY'));
      expect(text, isNot(contains('SECOND_BODY')));
    });

    test('ED 1 above a region leaves the later region untouched', () {
      final terminal = Terminal();
      terminal.resize(40, 20);
      terminal.write('banner line\r\n');
      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('KEPT_BODY\r\n');
      record.extendRegion();
      final region = record.region!;
      expect(region.valid, isTrue);
      expect(region.header.offset.y, greaterThan(0));

      // Erase only up to a point above the region's header row.
      terminal.write('\x1b[1;3H\x1b[1J');

      expect(
        region.valid,
        isTrue,
        reason: 'the erased range ends above the region',
      );
      expect(terminal.buffer.getText(), contains('KEPT_BODY'));
    });

    test('ED 1 that erases a viewport body invalidates it and keeps the region below', () {
      final terminal = Terminal();
      terminal.resize(40, 20);
      final log = McpExecutionLog();

      final upper = log.begin('upper', const McpClientIdentity('a', 'p'));
      expect(
        upper.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('ALPHA_BODY\r\n');
      upper.extendRegion();
      final upperRegion = upper.region!;

      // A blank separator row that belongs to neither region.
      terminal.write('\r\n');

      final lower = log.begin('lower', const McpClientIdentity('a', 'p'));
      expect(
        lower.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('BETA_BODY\r\n');
      lower.extendRegion();
      final lowerRegion = lower.region!;
      final separatorRow = lowerRegion.header.offset.y - 1;
      expect(separatorRow, upperRegion.end.offset.y);
      expect(upperRegion.valid, isTrue);
      expect(lowerRegion.valid, isTrue);

      // Erase the viewport above a point between the two regions.
      terminal.write('\x1b[${separatorRow + 1};2H\x1b[1J');

      expect(
        upperRegion.valid,
        isFalse,
        reason: 'its body was inside the erased viewport range',
      );
      expect(
        lowerRegion.valid,
        isTrue,
        reason: 'it starts below the cursor row',
      );
      final text = terminal.buffer.getText();
      expect(text, isNot(contains('ALPHA_BODY')));
      expect(text, contains('BETA_BODY'));
    });

    test(
      'an erased reserved header invalidates stickily and never revives',
      () {
        final terminal = Terminal();
        terminal.resize(40, 20);
        final log = McpExecutionLog();
        final record = log.begin('true', const McpClientIdentity('a', 'p'));
        expect(
          record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
          isTrue,
        );
        terminal.write('BODY_KEPT\r\n');
        record.extendRegion();
        final region = record.region!;
        final headerY = region.header.offset.y;

        // ED 1 reaches the second reserved header row but stops above the body,
        // so the blank-row check alone would still consider the region valid.
        terminal.write('\x1b[${headerY + 2};2H\x1b[1J');
        expect(region.valid, isFalse, reason: 'the reserved header was erased');

        // Later blank-looking output must not revive the stale frame.
        terminal.write('\r\n\r\n');
        expect(region.valid, isFalse);
      },
    );

    test('ED 0 at the end row is future blank, the last body row is not', () {
      final terminal = Terminal();
      terminal.resize(40, 20);
      final log = McpExecutionLog();
      final record = log.begin('tail', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('BODY\r\n');
      record.extendRegion();
      final region = record.region!;
      final from = region.start.offset.y;
      final endY = region.end.offset.y;
      expect(region.end.offset.x, 0, reason: 'CRLF leaves end at column 0');
      expect(endY, greaterThan(from));

      // The end row holds future blank space, not region content.
      terminal.write('\x1b[${endY + 1};1H\x1b[0J');
      expect(region.valid, isTrue, reason: 'the end row is not region content');
      expect(terminal.buffer.getText(), contains('BODY'));

      // Erasing the last real body row does invalidate it.
      terminal.write('\x1b[$endY;1H\x1b[0J');
      expect(region.valid, isFalse, reason: 'the last body row was erased');
    });

    test('ED 1 in the viewport preserves a region scrolled into history', () {
      final terminal = Terminal(maxLines: 60);
      terminal.resize(30, 6);
      final log = McpExecutionLog();
      final record = log.begin('old', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('SCROLLED_BODY\r\n');
      record.extendRegion();
      final region = record.region!;
      final bodyRow = region.start.offset.y;

      for (var i = 0; i < 20; i++) {
        terminal.write('filler $i\r\n');
      }
      final buffer = terminal.mainBuffer;
      expect(
        bodyRow,
        lessThan(buffer.scrollBack),
        reason: 'the region body is above the viewport',
      );
      expect(region.valid, isTrue);

      // ED 1 erases the viewport only; the scrollback keeps the region.
      terminal.write('\x1b[${buffer.cursorY + 1};2H\x1b[1J');
      expect(region.valid, isTrue, reason: 'scrollback lines were not erased');
      expect(terminal.buffer.getText(), contains('SCROLLED_BODY'));
    });

    test('real content survives a wide-to-narrow-to-wide reflow', () {
      final terminal = Terminal();
      terminal.resize(120, terminal.viewHeight);
      final log = McpExecutionLog();
      final record = log.begin(
        'printf "%s" ${'x' * 160}',
        const McpClientIdentity('a', 'p'),
      );
      final mirror = McpExecutionMirror(
        record: record,
        write: _writer(terminal),
        columns: 120,
        buffer: terminal.mainBuffer,
      );
      mirror.start();
      mirror.append(Uint8List.fromList(utf8.encode('${'y' * 160}\r\n')));
      mirror.finish();

      final region = record.region!;
      expect(region.valid, isTrue);
      expect(region.hasBody, isTrue);
      final wideHeader = region.header.offset.y;
      expect(region.start.offset.y, wideHeader + 2);
      expect(region.start.offset.x, 0);
      expect(region.end.offset.y, greaterThan(region.start.offset.y));

      // Narrow reflow wraps the real command/output lines.
      terminal.resize(40, terminal.viewHeight);
      expect(region.valid, isTrue, reason: 'narrow reflow must not invalidate');
      expect(region.hasBody, isTrue);
      final narrowHeader = region.header.offset.y;
      expect(region.start.offset.y, narrowHeader + 2);
      expect(region.start.offset.x, 0);
      expect(terminal.mainBuffer.lines[narrowHeader].getTrimmedLength(), 0);
      expect(terminal.mainBuffer.lines[narrowHeader + 1].getTrimmedLength(), 0);
      expect(region.end.offset.y, greaterThan(region.start.offset.y));

      // Widening again keeps the same logical region attached.
      terminal.resize(120, terminal.viewHeight);
      expect(region.valid, isTrue);
      expect(region.hasBody, isTrue);
      expect(region.end.offset.y, greaterThan(region.start.offset.y));
      expect(region.header.attached, isTrue);
      expect(region.start.attached, isTrue);
      expect(region.end.attached, isTrue);
    });

    test('overwriting a reserved header row invalidates the region', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      final region = record.region!;
      final y = region.header.offset.y;

      // CUP is 1-based; paint a character on the first reserved row.
      terminal.write('\x1b[${y + 1};1HX');
      expect(region.valid, isFalse, reason: 'header row is no longer blank');
    });

    test('scrollback trimming detaches the header and invalidates', () {
      final terminal = Terminal(maxLines: 24);
      terminal.resize(40, 8);
      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      final region = record.region!;
      expect(region.valid, isTrue);

      for (var i = 0; i < 60; i++) {
        terminal.write('line $i\r\n');
      }
      expect(
        region.valid,
        isFalse,
        reason: 'header scrolled out of the buffer',
      );
    });

    test('record eviction and close dispose the region', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final first = log.begin('first', const McpClientIdentity('a', 'p'));
      expect(
        first.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      first.finish(exitCode: 0);
      for (var i = 0; i < 120; i++) {
        log
            .begin('cmd $i', const McpClientIdentity('a', 'p'))
            .finish(exitCode: 0);
      }
      expect(log.records.contains(first), isFalse);
      expect(first.region, isNull, reason: 'eviction must dispose the region');

      final last = log.records.last;
      expect(
        last.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      log.close();
      expect(last.region, isNull, reason: 'close must dispose the region');
    });

    test('human takeover keeps the historical region without extending it', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = log.beginInteractive(
        'echo hi',
        const McpClientIdentity('a', 'p'),
      );
      expect(
        record.reserveRegion(terminal.mainBuffer, _writer(terminal)),
        isTrue,
      );
      terminal.write('hi\r\n');
      log.extendActiveInteractiveRegion();
      final endY = record.region!.end.offset.y;

      log.endInteractive();
      expect(record.finished, isTrue);
      expect(record.region, isNotNull, reason: 'history is kept');

      // Human output after takeover must not grow the agent frame.
      terminal.write('human\r\n');
      log.extendActiveInteractiveRegion();
      expect(record.region!.end.offset.y, endY);
    });

    test('mirror reserves a region around the command and output', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = log.begin(
        'echo hi',
        const McpClientIdentity('a', 'p', agentName: 'hermes'),
      );
      final mirror = McpExecutionMirror(
        record: record,
        write: _writer(terminal),
        columns: 80,
        buffer: terminal.mainBuffer,
      );
      mirror.start();
      final region = record.region!;
      expect(region.valid, isTrue);
      expect(region.hasBody, isTrue, reason: 'the command is written');
      expect(terminal.buffer.getText(), contains('\$ echo hi'));
      expect(terminal.buffer.getText(), isNot(contains('hermes')));

      mirror.append(Uint8List.fromList(utf8.encode('hi\r\n')));
      mirror.finish();
      expect(region.valid, isTrue);
      expect(region.end.offset.y, greaterThan(region.start.offset.y));
    });

    test('mirror keeps the region valid across a partial UTF-8 rune', () {
      final terminal = Terminal();
      final log = McpExecutionLog();
      final record = log.begin('true', const McpClientIdentity('a', 'p'));
      final mirror = McpExecutionMirror(
        record: record,
        write: _writer(terminal),
        columns: 80,
        buffer: terminal.mainBuffer,
      );
      mirror.start();
      final bytes = utf8.encode('中\r\n');
      mirror.append(Uint8List.fromList(bytes.sublist(0, 2)));
      mirror.append(Uint8List.fromList(bytes.sublist(2)));
      mirror.finish();
      expect(record.region!.valid, isTrue);
      expect(terminal.buffer.getText(), contains('中'));
      expect(terminal.buffer.getText(), isNot(contains('\ufffd')));
    });
  });

  group('interactive session (_output)', () {
    late ServerSocket server;
    late Socket peer;
    late TerminalSession session;

    setUp(() async {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final accepted = Completer<Socket>();
      server.listen(accepted.complete);
      session = TerminalSession(
        'telnet',
        host: Host(
          id: 'one',
          name: 'local',
          address: '127.0.0.1',
          port: server.port,
          protocol: Protocol.telnet,
        ),
      );
      await session.openTelnet();
      peer = await accepted.future;
      // A real prompt with the cursor mid-line.
      peer.add(utf8.encode(r'user@host:~$ '));
      await _waitFor(() => session.terminal.buffer.cursorX > 0);
    });

    tearDown(() async {
      await session.close();
      peer.destroy();
      await server.close();
    });

    test(
      'reserve on a prompt, remote echo/output extends through _output',
      () async {
        expect(session.executionAtLineStart, isFalse);
        final record = session.executions.beginInteractive(
          'echo hi\r',
          const McpClientIdentity('a', 'p'),
        );
        expect(
          record.reserveRegion(
            session.terminal.mainBuffer,
            session.writeExecution,
          ),
          isTrue,
        );
        final region = record.region!;
        expect(region.valid, isTrue);
        expect(region.hasBody, isFalse);
        final headerY = region.header.offset.y;
        expect(
          session.terminal.mainBuffer.lines[headerY].getTrimmedLength(),
          0,
        );

        // Remote echo and output arrive as if typed into the shell.
        peer.add(utf8.encode('echo hi\r\nhi\r\n'));
        await _waitFor(() => region.hasBody);
        expect(region.hasBody, isTrue);
        expect(region.valid, isTrue);
        expect(region.end.offset.y, greaterThan(region.start.offset.y));
        expect(session.terminal.buffer.getText(), contains('echo hi'));
        expect(session.terminal.buffer.getText(), isNot(contains('╭')));
      },
    );

    test('human takeover stops extending the agent region', () async {
      final record = session.executions.beginInteractive(
        'echo hi\r',
        const McpClientIdentity('a', 'p'),
      );
      expect(
        record.reserveRegion(
          session.terminal.mainBuffer,
          session.writeExecution,
        ),
        isTrue,
      );
      peer.add(utf8.encode('echo hi\r\nhi\r\n'));
      await _waitFor(() => record.region!.hasBody);
      final endY = record.region!.end.offset.y;

      // Human input takes the terminal back.
      await session.send('human\r');
      expect(record.finished, isTrue);
      peer.add(utf8.encode('human\r\n\$ '));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(record.region!.end.offset.y, endY);
      expect(record.region!.valid, isTrue, reason: 'history is kept');
    });

    test(
      'locked output does not extend and never reaches the terminal',
      () async {
        final record = session.executions.beginInteractive(
          'secret\r',
          const McpClientIdentity('a', 'p'),
        );
        expect(
          record.reserveRegion(
            session.terminal.mainBuffer,
            session.writeExecution,
          ),
          isTrue,
        );
        peer.add(utf8.encode('secret\r\n'));
        await _waitFor(() => record.region!.hasBody);
        final endY = record.region!.end.offset.y;
        final before = session.terminal.buffer.getText();

        session.setLocked(true);
        peer.add(utf8.encode('hidden-secret\r\n'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(
          record.region!.end.offset.y,
          endY,
          reason: 'locked output never extends',
        );
        expect(
          session.terminal.buffer.getText(),
          before,
          reason: 'locked output stays hidden',
        );
        expect(record.region!.valid, isTrue);
      },
    );

    test(
      'alt-screen output does not extend and the main region stays valid',
      () async {
        final record = session.executions.beginInteractive(
          'vim\r',
          const McpClientIdentity('a', 'p'),
        );
        expect(
          record.reserveRegion(
            session.terminal.mainBuffer,
            session.writeExecution,
          ),
          isTrue,
        );
        peer.add(utf8.encode('vim\r\n'));
        await _waitFor(() => record.region!.hasBody);
        final endY = record.region!.end.offset.y;

        // Enter the alt screen and paint there.
        peer.add(utf8.encode('\x1b[?1049h'));
        await _waitFor(() => session.terminal.isUsingAltBuffer);
        expect(session.terminal.isUsingAltBuffer, isTrue);
        peer.add(utf8.encode('\x1b[2J\x1b[Hfull screen app'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(
          record.region!.end.offset.y,
          endY,
          reason: 'alt output must not extend the main region',
        );
        expect(record.region!.valid, isTrue, reason: 'main region is retained');

        // Return to the main screen and produce more output.
        peer.add(utf8.encode('\x1b[?1049l'));
        await _waitFor(() => !session.terminal.isUsingAltBuffer);
        expect(session.terminal.isUsingAltBuffer, isFalse);
        peer.add(utf8.encode('more\r\n'));
        await _waitFor(() => record.region!.end.offset.y > endY);
        expect(record.region!.end.offset.y, greaterThan(endY));
        expect(record.region!.valid, isTrue);
      },
    );
  });
}
