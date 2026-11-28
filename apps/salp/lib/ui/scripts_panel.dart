import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../core/repository.dart';

class ScriptTarget {
  const ScriptTarget({required this.label, required this.session});
  final String label;
  final TerminalSession session;
}

/// Data-backed script management. Scripts are plain repository snippets:
/// nothing runs automatically, and insertion happens only into an explicitly
/// selected, currently connected terminal.
class ScriptsPanel extends StatefulWidget {
  const ScriptsPanel({
    super.key,
    required this.repository,
    required this.targets,
    this.initialSelection,
    this.onSelectionChanged,
  });
  final Repository repository;
  final List<ScriptTarget> targets;
  final String? initialSelection;
  final ValueChanged<String?>? onSelectionChanged;
  @override
  State<ScriptsPanel> createState() => _ScriptsPanelState();
}

class _ScriptsPanelState extends State<ScriptsPanel> {
  final name = TextEditingController();
  final body = TextEditingController();
  String query = '';
  String? selected;
  TerminalSession? targetSession;
  bool busy = false;
  String message = '';

  @override
  void initState() {
    super.initState();
    _select(widget.initialSelection, notify: false);
  }

  @override
  void didUpdateWidget(ScriptsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSelection != oldWidget.initialSelection &&
        widget.initialSelection != selected) {
      _select(widget.initialSelection, notify: false);
    }
    final current = targetSession;
    if (current != null &&
        !widget.targets.any((target) => identical(target.session, current))) {
      targetSession = null;
    }
  }

  @override
  void dispose() {
    name.dispose();
    body.dispose();
    super.dispose();
  }

  void _select(String? key, {bool notify = true}) {
    selected = key;
    if (key != null && widget.repository.snippets.containsKey(key)) {
      name.text = key;
      body.text = widget.repository.snippets[key]!;
    }
    if (notify) widget.onSelectionChanged?.call(key);
  }

  Future<void> save({bool remove = false}) async {
    if (busy) return;
    final repo = widget.repository;
    final content = body.text;
    final authority = repo.epoch;
    final String key;
    if (remove) {
      final selectedKey = selected;
      if (selectedKey == null || !repo.snippets.containsKey(selectedKey)) {
        setState(() => message = '请选择要删除的脚本');
        return;
      }
      key = selectedKey;
    } else {
      key = name.text.trim();
      if (key.isEmpty || content.length > 65536) {
        setState(() => message = '请输入名称；脚本不能超过 64 KiB');
        return;
      }
    }
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await repo.update((draft) {
        if (remove) {
          draft.snippets.remove(key);
        } else {
          draft.snippets[key] = content;
        }
      }, authority: authority);
      if (!mounted) return;
      setState(() {
        selected = remove ? null : key;
        message = remove ? '已删除脚本' : '已保存脚本';
        if (remove) {
          name.clear();
          body.clear();
        }
      });
      widget.onSelectionChanged?.call(selected);
    } catch (_) {
      if (mounted) setState(() => message = '操作未完成，请检查内容或重新打开脚本管理');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void insert() {
    final target = targetSession;
    if (target == null ||
        !widget.targets.any((item) => identical(item.session, target))) {
      setState(() => message = '请选择已连接的终端会话');
      return;
    }
    if (!target.connected || target.input.locked) {
      setState(() => message = '所选会话未连接或正在锁定');
      return;
    }
    target.terminal.paste(body.text);
    setState(() => message = '已粘贴当前预览内容，不会自动追加回车');
  }

  void clearForm() {
    setState(() {
      name.clear();
      body.clear();
      selected = null;
      targetSession = null;
      message = '';
    });
    widget.onSelectionChanged?.call(null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries =
        widget.repository.snippets.entries
            .where(
              (entry) => entry.key.toLowerCase().contains(query.toLowerCase()),
            )
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));

    Widget card({required Key key, required Widget child}) => Card(
      key: key,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );

    final editor = card(
      key: const Key('script-editor-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.article_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Text('脚本内容', style: theme.textTheme.titleLarge),
              const Spacer(),
              if (selected != null)
                Text(
                  '已选 · $selected',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: const InputDecoration(
              labelText: '搜索脚本',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '还没有匹配的脚本。',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in entries)
                  ActionChip(
                    label: Text(entry.key),
                    backgroundColor: selected == entry.key
                        ? colors.primaryContainer
                        : null,
                    labelStyle: selected == entry.key
                        ? theme.textTheme.labelLarge?.copyWith(
                            color: colors.onPrimaryContainer,
                          )
                        : null,
                    onPressed: busy
                        ? null
                        : () => setState(() => _select(entry.key)),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('script-name'),
            controller: name,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: '分组 / 名称',
              hintText: '维护 / 查看磁盘',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('script-body'),
            controller: body,
            enabled: !busy,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(labelText: '脚本预览（发送前在此编辑）'),
          ),
          const SizedBox(height: 8),
          Text(
            '粘贴只发送当前预览内容；如含换行，远端可能立即执行。不会自动追加回车。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : save,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('保存脚本'),
              ),
              TextButton.icon(
                onPressed: busy || selected == null
                    ? null
                    : () => save(remove: true),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('删除脚本'),
              ),
              FilledButton.icon(
                onPressed: busy ? null : insert,
                icon: const Icon(Icons.content_paste, size: 18),
                label: const Text('粘贴到所选会话'),
              ),
              TextButton.icon(
                onPressed: busy ? null : clearForm,
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: const Text('清空表单'),
              ),
            ],
          ),
        ],
      ),
    );

    final target = card(
      key: const Key('script-target-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.terminal_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Text('粘贴目标', style: theme.textTheme.titleLarge),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '必须显式选择一个已连接终端；不会广播到其他会话。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<TerminalSession>(
            // The FormField keeps its own value. Re-key on the selected session
            // so removing that target recreates the field with a null value
            // instead of leaving a value that is no longer in items.
            key: ValueKey(targetSession),
            initialValue: targetSession,
            decoration: const InputDecoration(labelText: '粘贴目标（已连接的终端）'),
            items: [
              for (final target in widget.targets)
                DropdownMenuItem(
                  value: target.session,
                  child: Text(
                    '${target.label}'
                    '${target.session.connected ? '' : '（未连接）'}',
                  ),
                ),
            ],
            onChanged: busy
                ? null
                : (value) => setState(() => targetSession = value),
          ),
          const SizedBox(height: 12),
          if (targetSession == null)
            Text(
              '尚未选择粘贴目标。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.secondaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.terminal,
                    size: 20,
                    color: colors.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      targetSession!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.errorContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.error.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '危险边界：内容含换行时，远端仍可能立即执行。粘贴只发送当前预览，不会自动追加回车。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('脚本管理', style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 4),
                        Text(
                          '基于现有 snippets；保存与粘贴都需要明确操作，不会自动执行。',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${entries.length} 个脚本',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: editor),
                    const SizedBox(width: 20),
                    SizedBox(width: 320, child: target),
                  ],
                )
              else ...[
                editor,
                const SizedBox(height: 16),
                target,
              ],
            ],
          ),
        );
      },
    );
  }
}
