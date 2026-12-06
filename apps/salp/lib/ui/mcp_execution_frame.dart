import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/mcp_execution.dart';
import 'app_theme.dart';

/// Frames MCP-driven command and output outside the terminal grid.
///
/// The terminal mirror used to draw its own box from box-drawing characters.
/// Those characters live in terminal cells, so a pane with few columns wrapped
/// the border away and the command with its output lost the boundary that told
/// a person an agent was driving the session. This widget owns the frame
/// instead: it is laid out by Flutter, so it survives any pane width, and the
/// agent name is measured against the space actually left, so it never covers
/// the command or the output.
class McpExecutionFrame extends StatelessWidget {
  const McpExecutionFrame({
    super.key,
    required this.session,
    required this.child,
  });

  final TerminalSession session;
  final Widget child;

  /// The record shown as the pane's current MCP activity, if any.
  ///
  /// A running command wins over a finished one, and a human typing in the
  /// terminal ends the interactive record, so the frame only describes work
  /// an agent started.
  static McpExecutionRecord? current(McpExecutionLog log) {
    if (log.records.isEmpty) return null;
    for (final record in log.records.reversed) {
      if (!record.finished) return record;
    }
    return log.records.last;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session.executions,
    builder: (context, _) {
      final record = current(session.executions);
      // A locked session hides terminal output; a frame around hidden text
      // would describe content the pane is not showing.
      if (record == null || session.input.locked) return child;
      return Column(
        children: [
          _FrameBar(record: record),
          Expanded(child: child),
        ],
      );
    },
  );
}

/// The bordered strip above the terminal. It never scrolls the terminal and
/// never paints over terminal cells: it sits in its own row.
class _FrameBar extends StatelessWidget {
  const _FrameBar({required this.record});

  final McpExecutionRecord record;

  /// Width the command keeps even when the pane is very narrow, so the name
  /// gives way before the content does.
  static const _minimumCommandWidth = 96.0;
  static const _iconWidth = 16.0 + SalpTokens.space2;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final labelStyle = text.labelMedium?.copyWith(color: colors.primary);
    final commandStyle = text.bodySmall?.copyWith(
      fontFamily: SalpTokens.monoFontFamily,
      color: colors.onSurface,
    );
    return Container(
      key: const Key('mcp-execution-frame'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant),
          left: BorderSide(color: colors.primary, width: 2),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: SalpTokens.space3,
        vertical: SalpTokens.space2,
      ),
      child: ListenableBuilder(
        listenable: record,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final command = displayText(record.command).trim();
            final agent = record.agentLabel;
            final identity = record.header;
            // Space the label may use: the pane minus the icon and the room
            // the command always keeps.
            final available =
                constraints.maxWidth - _iconWidth - _minimumCommandWidth;
            final label = _fits(identity, labelStyle, available)
                ? identity
                : agent;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.smart_toy_outlined,
                      size: _iconWidth - SalpTokens.space2,
                      color: colors.primary,
                    ),
                    const SizedBox(width: SalpTokens.space2),
                    // Flexible, not Expanded: the label takes its own width
                    // and the command takes the rest, so neither can push the
                    // other out of the row.
                    Flexible(
                      child: Text(
                        label,
                        key: const Key('mcp-execution-agent'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle,
                      ),
                    ),
                    const SizedBox(width: SalpTokens.space2),
                    Expanded(
                      child: Text(
                        command.isEmpty ? '—' : command,
                        key: const Key('mcp-execution-command'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: commandStyle,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: SalpTokens.space1),
                Text(
                  record.resultLabel,
                  key: const Key('mcp-execution-result'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Whether [value] can be shown in full inside [width] at [style].
  static bool _fits(String value, TextStyle? style, double width) {
    if (width <= 0) return false;
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final fits = painter.width <= width;
    painter.dispose();
    return fits;
  }
}
