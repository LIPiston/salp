import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
// The vendored terminal's render object exposes getOffset/cellSize.
// ignore: implementation_imports
import 'package:xterm/src/ui/render.dart' show RenderTerminal;
import 'package:xterm/xterm.dart';

import '../core/connection.dart';
import '../core/mcp_execution.dart';
import 'app_theme.dart';

/// The pixel rectangle one execution region occupies inside the terminal grid.
///
/// All four edges come from the vendored `RenderTerminal.getOffset`, so the
/// frame follows padding, scroll offset and reflow without this file owning a
/// scroll formula of its own.
@immutable
class McpFrameGeometry {
  const McpFrameGeometry({
    required this.frame,
    required this.header,
    required this.bodyTop,
  });

  /// The outer frame: the reserved header rows plus the command/output body.
  final Rect frame;

  /// The blank rows reserved above the command. The header text is painted
  /// inside this rectangle, never on the border.
  final Rect header;

  /// Top edge of the first command row. The header must never cross it.
  final double bodyTop;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is McpFrameGeometry &&
          other.frame == frame &&
          other.header == header &&
          other.bodyTop == bodyTop;

  @override
  int get hashCode => Object.hash(frame, header, bodyTop);
}

/// Resolves [McpFrameGeometry] from buffer rows and a cell-to-pixel mapper.
///
/// [cellTopLeft] must return the top-left pixel of the cell at
/// `(column, row)` in the painter's coordinate space, i.e. the vendored
/// `RenderTerminal.getOffset` translated by the terminal's origin.
///
/// Returns null for an inverted, degenerate or out-of-order region so a stale
/// anchor pair never paints a frame over unrelated text.
McpFrameGeometry? resolveMcpFrameGeometry({
  required Offset Function(int column, int row) cellTopLeft,
  required int viewWidth,
  required int headerRow,
  required int headerRows,
  required int startRow,
  required int endRow,
  required int endColumn,
}) {
  if (viewWidth < 1 || headerRows < 1) return null;
  if (headerRow < 0 || startRow < headerRow + headerRows) return null;
  if (endRow < startRow) return null;

  final left = cellTopLeft(0, headerRow).dx;
  final top = cellTopLeft(0, headerRow).dy;
  // The frame spans the whole terminal viewport, not the written columns.
  final right = cellTopLeft(viewWidth, headerRow).dx;
  final headerBottom = cellTopLeft(0, headerRow + headerRows).dy;
  final bodyTop = cellTopLeft(0, startRow).dy;
  // `end` is the cell just past the last written cell: at column 0 it already
  // sits on the row below the body, so that row is not part of the frame.
  final bottom = cellTopLeft(0, endColumn == 0 ? endRow : endRow + 1).dy;

  if (right <= left) return null;
  if (headerBottom <= top) return null;
  // The first command row must start at or below the reserved header rows,
  // otherwise the title would cover real output.
  if (bodyTop < headerBottom - 0.01) return null;
  if (bottom <= bodyTop) return null;

  return McpFrameGeometry(
    frame: Rect.fromLTRB(left, top, right, bottom),
    header: Rect.fromLTRB(left, top, right, headerBottom),
    bodyTop: bodyTop,
  );
}

/// How the header text is laid out inside the reserved rows.
enum McpHeaderLayout {
  /// `agent · HH:mm:ss · #sequence` on a single row, vertically centred in
  /// the two reserved rows. Only the agent may be ellipsized.
  singleRow,

  /// Agent on the first reserved row, `HH:mm:ss · #sequence` on the second.
  /// The time and the sequence are never dropped or ellipsized.
  twoRows,
}

/// The header text pieces for one execution, resolved once per paint.
@immutable
class McpHeaderText {
  const McpHeaderText({
    required this.agent,
    required this.time,
    required this.sequence,
  });

  final String agent;
  final String time;
  final String sequence;

  /// Builds the header from a record: the agent name, the local start time as
  /// `HH:mm:ss` and the `#sequence` ordinal. The record's UUID `id` is never
  /// shown.
  factory McpHeaderText.of(McpExecutionRecord record) {
    final started = record.startedAt.toLocal();
    final hh = started.hour.toString().padLeft(2, '0');
    final mm = started.minute.toString().padLeft(2, '0');
    final ss = started.second.toString().padLeft(2, '0');
    return McpHeaderText(
      agent: record.agentLabel,
      time: '$hh:$mm:$ss',
      sequence: '#${record.sequence}',
    );
  }

  String get meta => '$time · $sequence';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is McpHeaderText &&
          other.agent == agent &&
          other.time == time &&
          other.sequence == sequence;

  @override
  int get hashCode => Object.hash(agent, time, sequence);
}

/// Draws MCP execution frames over the terminal body without touching it.
///
/// The overlay never writes a border or a title into terminal cells, never
/// intercepts pointer events and never takes a row from the pane's column: it
/// is a [CustomPaint] foreground over the very same [TerminalView], so
/// selection, copy, focus and scrolling keep working unchanged. The existing
/// session toolbar and the top [McpExecutionFrame] stay exactly as they are;
/// this only adds the in-body frame that grows and scrolls with the output.
class McpExecutionOverlay extends StatefulWidget {
  const McpExecutionOverlay({
    super.key,
    required this.session,
    required this.terminalKey,
    required this.scrollController,
    required this.child,
  });

  final TerminalSession session;
  final GlobalKey<TerminalViewState> terminalKey;
  final ScrollController scrollController;
  final Widget child;

  @override
  State<McpExecutionOverlay> createState() => _McpExecutionOverlayState();
}

class _McpExecutionOverlayState extends State<McpExecutionOverlay> {
  final _paintKey = GlobalKey();
  final _signal = _RepaintSignal();
  final _records = <McpExecutionRecord>{};

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_changed);
    widget.session.executions.addListener(_changed);
    widget.session.terminal.addListener(_changed);
    widget.scrollController.addListener(_changed);
    _syncRecords();
  }

  @override
  void didUpdateWidget(McpExecutionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      oldWidget.session.removeListener(_changed);
      oldWidget.session.executions.removeListener(_changed);
      oldWidget.session.terminal.removeListener(_changed);
      widget.session.addListener(_changed);
      widget.session.executions.addListener(_changed);
      widget.session.terminal.addListener(_changed);
    }
    if (!identical(oldWidget.scrollController, widget.scrollController)) {
      oldWidget.scrollController.removeListener(_changed);
      widget.scrollController.addListener(_changed);
    }
    _syncRecords();
  }

  @override
  void dispose() {
    widget.session.removeListener(_changed);
    widget.session.executions.removeListener(_changed);
    widget.session.terminal.removeListener(_changed);
    widget.scrollController.removeListener(_changed);
    for (final record in _records) {
      record.removeListener(_changed);
    }
    _records.clear();
    _signal.dispose();
    super.dispose();
  }

  /// Keeps exactly one listener on every live record.
  ///
  /// The log evicts records, so the subscription set is diffed against the
  /// current list instead of growing forever.
  void _syncRecords() {
    final live = widget.session.executions.records;
    for (final record in _records.toList()) {
      if (!live.contains(record)) {
        record.removeListener(_changed);
        _records.remove(record);
      }
    }
    for (final record in live) {
      if (_records.add(record)) record.addListener(_changed);
    }
  }

  void _changed() {
    _syncRecords();
    // Reflow and resize happen during layout, after the notification that
    // caused them, so a second pass after the frame picks up the new geometry.
    _signal.ping(afterFrame: true);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, _) => CustomPaint(
      key: _paintKey,
      foregroundPainter: _McpExecutionOverlayPainter(
        session: widget.session,
        terminalKey: widget.terminalKey,
        paintKey: _paintKey,
        repaint: _signal,
        colors: Theme.of(context).colorScheme,
        text: Theme.of(context).textTheme,
      ),
      // The child keeps every pointer, focus and scroll behaviour it had.
      child: widget.child,
    ),
  );
}

/// Coalesces repaint requests and survives the build/layout phases.
///
/// `markNeedsPaint` is legal during layout but not while painting, so a
/// notification that arrives in the middle of a frame is deferred to the end
/// of that frame. Requests that arrive outside a frame repaint immediately,
/// which keeps scrolling in step with the terminal.
class _RepaintSignal extends ChangeNotifier {
  bool _queued = false;
  bool _disposed = false;

  void ping({bool afterFrame = false}) {
    if (_disposed) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    final inFrame =
        phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (inFrame) {
      _schedule();
      return;
    }
    notifyListeners();
    if (afterFrame) _schedule();
  }

  void _schedule() {
    if (_queued || _disposed) return;
    _queued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      // The overlay can be gone by the time this frame closes.
      if (_disposed) return;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _McpExecutionOverlayPainter extends CustomPainter {
  _McpExecutionOverlayPainter({
    required this.session,
    required this.terminalKey,
    required this.paintKey,
    required this.colors,
    required this.text,
    required super.repaint,
  });

  final TerminalSession session;
  final GlobalKey<TerminalViewState> terminalKey;
  final GlobalKey paintKey;
  final ColorScheme colors;
  final TextTheme text;

  /// Left spine width, matching the top frame bar's accent edge.
  static const _spineWidth = 2.0;

  /// Horizontal room the header text keeps from the frame edges.
  static const _inset = SalpTokens.space2;

  @override
  bool shouldRepaint(covariant _McpExecutionOverlayPainter oldDelegate) => true;

  @override
  bool hitTest(Offset position) => false;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // A locked session hides terminal output; a frame around hidden text
    // would describe content the pane is not showing.
    if (session.input.locked) return;
    final terminal = session.terminal;
    // A full-screen program owns every cell; a frame from the main buffer
    // would be drawn over unrelated content.
    if (terminal.isUsingAltBuffer) return;
    final mainBuffer = terminal.mainBuffer;
    final records = session.executions.records;
    if (records.isEmpty) return;

    final render = terminalKey.currentState?.renderTerminal;
    final origin = _originOf(render);
    if (render == null || origin == null) return;

    final cell = render.cellSize;
    if (cell.width <= 0 || cell.height <= 0) return;

    // Clip to the terminal grid so a scrolled frame never bleeds into the
    // pane padding or over the search bar.
    final grid = Rect.fromLTWH(
      origin.dx,
      origin.dy,
      render.size.width,
      render.size.height,
    );
    canvas.save();
    canvas.clipRect(grid, doAntiAlias: false);
    for (final record in records) {
      final region = record.region;
      if (region == null || !region.drawable) continue;
      // The region must still describe this terminal's main screen.
      if (!identical(region.buffer, mainBuffer)) continue;
      final geometry = _geometryOf(region, render, origin, terminal.viewWidth);
      if (geometry == null) continue;
      // Only frames that reach the viewport are worth painting.
      if (!geometry.frame.overlaps(grid)) continue;
      _paintFrame(canvas, geometry, McpHeaderText.of(record));
    }
    canvas.restore();
  }

  /// The terminal grid's origin in this painter's coordinate space.
  Offset? _originOf(RenderTerminal? render) {
    if (render == null || !render.attached || !render.hasSize) return null;
    final ancestor = paintKey.currentContext?.findRenderObject();
    if (ancestor is! RenderBox || !ancestor.attached || !ancestor.hasSize) {
      return null;
    }
    return render.localToGlobal(Offset.zero, ancestor: ancestor);
  }

  McpFrameGeometry? _geometryOf(
    McpExecutionRegion region,
    RenderTerminal render,
    Offset origin,
    int viewWidth,
  ) {
    final header = region.header;
    final start = region.start;
    final end = region.end;
    if (!header.attached || !start.attached || !end.attached) return null;
    try {
      final headerOffset = header.offset;
      final startOffset = start.offset;
      final endOffset = end.offset;
      return resolveMcpFrameGeometry(
        cellTopLeft: (column, row) =>
            render.getOffset(CellOffset(column, row)) + origin,
        viewWidth: viewWidth,
        headerRow: headerOffset.y,
        headerRows: region.headerRows,
        startRow: startOffset.y,
        endRow: endOffset.y,
        endColumn: endOffset.x,
      );
    } on Object {
      // A detached anchor or a render object that is not laid out yet.
      return null;
    }
  }

  void _paintFrame(
    Canvas canvas,
    McpFrameGeometry geometry,
    McpHeaderText header,
  ) {
    final frame = geometry.frame;
    final fill = Paint()
      ..style = PaintingStyle.fill
      ..color = colors.primary.withValues(alpha: 0.10);
    // The reserved rows are blank by contract, so a tint can never cover text.
    canvas.drawRect(geometry.header, fill);

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = colors.primary.withValues(alpha: 0.55);
    canvas.drawRect(frame.deflate(0.5), border);

    final spine = Paint()
      ..style = PaintingStyle.fill
      ..color = colors.primary;
    canvas.drawRect(
      Rect.fromLTRB(
        frame.left,
        frame.top,
        frame.left + _spineWidth,
        frame.bottom,
      ),
      spine,
    );

    final divider = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = colors.outlineVariant.withValues(alpha: 0.75);
    canvas.drawLine(
      Offset(frame.left, geometry.bodyTop),
      Offset(frame.right, geometry.bodyTop),
      divider,
    );

    _paintHeader(canvas, geometry, header);
  }

  void _paintHeader(
    Canvas canvas,
    McpFrameGeometry geometry,
    McpHeaderText header,
  ) {
    final area = geometry.header;
    final left = area.left + _inset;
    final right = area.right - _inset;
    final available = right - left;
    if (available <= 0) return;

    final agentStyle = text.labelMedium?.copyWith(
      color: colors.primary,
      fontWeight: FontWeight.w600,
    );
    final metaStyle = text.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontFamily: SalpTokens.monoFontFamily,
    );

    final agentWidth = _measure(header.agent, agentStyle);
    final metaWidth = _measure(header.meta, metaStyle);
    final rowHeight = area.height / 2;

    canvas.save();
    // Never let a long agent name spill past the reserved rows or the frame.
    canvas.clipRect(area, doAntiAlias: false);
    if (available >= 580 && metaWidth + SalpTokens.space2 < available) {
      // Wide pane: one row, centred in the two reserved rows.
      final y = area.top + (area.height - agentStyle.heightOf()) / 2;
      final agentRoom = available - SalpTokens.space2 - metaWidth;
      final shownAgent = agentWidth.clamp(0.0, agentRoom);
      final groupWidth = shownAgent + SalpTokens.space2 + metaWidth;
      final groupLeft = left + (available - groupWidth) / 2;
      _draw(canvas, header.agent, agentStyle, Offset(groupLeft, y), shownAgent);
      _draw(
        canvas,
        header.meta,
        metaStyle,
        Offset(groupLeft + shownAgent + SalpTokens.space2, y),
        metaWidth,
        ellipsis: false,
      );
    } else {
      // Narrow pane: agent on the first reserved row, time and sequence on the
      // second. Neither the time nor the sequence is ever ellipsized.
      _draw(
        canvas,
        header.agent,
        agentStyle,
        Offset(left, area.top + (rowHeight - agentStyle.heightOf()) / 2),
        available,
      );
      _draw(
        canvas,
        header.meta,
        metaStyle,
        Offset(
          left,
          area.top + rowHeight + (rowHeight - metaStyle.heightOf()) / 2,
        ),
        available,
        ellipsis: false,
      );
    }
    canvas.restore();
  }

  static double _measure(String value, TextStyle? style) {
    if (style == null) return 0;
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  static void _draw(
    Canvas canvas,
    String value,
    TextStyle? style,
    Offset origin,
    double maxWidth, {
    bool ellipsis = true,
  }) {
    if (style == null || value.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      maxLines: 1,
      ellipsis: ellipsis ? '…' : null,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout(maxWidth: ellipsis && maxWidth > 0 ? maxWidth : double.infinity);
    painter.paint(canvas, origin);
    painter.dispose();
  }
}

extension on TextStyle? {
  /// Height of one line at this style, or 0 when the style is absent.
  double heightOf() {
    final style = this;
    if (style == null) return 0;
    final painter = TextPainter(
      text: TextSpan(text: '0', style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return height;
  }
}
