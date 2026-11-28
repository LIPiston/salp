import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';

class McpExecutionView extends StatefulWidget {
  const McpExecutionView({
    super.key,
    required this.session,
    required this.child,
  });
  final TerminalSession session;
  final Widget child;
  @override
  State<McpExecutionView> createState() => _McpExecutionViewState();
}

class _McpExecutionViewState extends State<McpExecutionView> {
  bool expanded = true;
  bool _alternate = false;
  void terminalChanged() {
    final value = widget.session.terminal.isUsingAltBuffer;
    if (mounted && value != _alternate) setState(() => _alternate = value);
  }
  @override
  void initState() { super.initState(); _alternate = widget.session.terminal.isUsingAltBuffer; widget.session.terminal.addListener(terminalChanged); }
  @override
  void didUpdateWidget(McpExecutionView old) {
    super.didUpdateWidget(old);
    if (old.session != widget.session) {
      old.session.terminal.removeListener(terminalChanged);
      widget.session.terminal.addListener(terminalChanged);
      _alternate = widget.session.terminal.isUsingAltBuffer;
    }
  }
  @override
  void dispose() { widget.session.terminal.removeListener(terminalChanged); super.dispose(); }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session.executions,
    builder: (context, _) {
      final log = widget.session.executions;
      if (log.records.isEmpty || widget.session.input.locked) {
        return widget.child;
      }
      final active = log.activeInteractive;
      final alternate = _alternate;
      return LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            SizedBox(
              height: 32,
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => setState(() => expanded = !expanded),
                      child: Text(
                        alternate && active != null
                            ? 'AI · ${active.client.display} · 交互结果未知'
                            : 'MCP 执行记录 · ${log.records.length}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: expanded ? '收起执行记录' : '展开执行记录',
                    onPressed: () => setState(() => expanded = !expanded),
                    icon: Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
            if (expanded && !alternate)
              SizedBox(
                height: (constraints.maxHeight * .4).clamp(0, 300),
                child: ListView.builder(
                  key: const Key('mcp-execution-records'),
                  itemCount: log.records.length,
                  itemBuilder: (context, index) {
                    final record = log.records[index];
                    final columns = (constraints.maxWidth / 8.4).floor().clamp(
                      24,
                      120,
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SelectableText(
                            record.framed(columns: columns),
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final entry in {
                                '复制命令': record.command,
                                '复制输出': record.output,
                                '复制含标注记录': record.framed(columns: columns),
                              }.entries)
                                TextButton(
                                  onPressed: () {
                                    if (!widget.session.input.locked) {
                                      Clipboard.setData(
                                        ClipboardData(text: entry.value),
                                      );
                                    }
                                  },
                                  child: Text(entry.key),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            Expanded(child: widget.child),
          ],
        ),
      );
    },
  );
}
