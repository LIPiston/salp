import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/host_search.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

class QuickSwitchItem {
  const QuickSwitchItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onActivate,
    this.keywords = '',
    this.group = '',
  });
  final String title, subtitle, keywords, group;
  final IconData icon;
  final VoidCallback onActivate;
}

class QuickSwitchDialog extends StatefulWidget {
  const QuickSwitchDialog({
    super.key,
    required this.items,
    this.title,
    this.searchHint,
    this.emptyMessage,
  });
  final List<QuickSwitchItem> items;
  final String? title, searchHint, emptyMessage;

  @override
  State<QuickSwitchDialog> createState() => _QuickSwitchDialogState();
}

class _QuickSwitchDialogState extends State<QuickSwitchDialog> {
  final _scroll = ScrollController();
  String _query = '';
  int _selected = 0;

  List<QuickSwitchItem> get _results => widget.items
      .where(
        (item) => matchesWords(
          '${item.title} ${item.subtitle} ${item.keywords}',
          _query,
        ),
      )
      .toList();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  double get _rowHeight =>
      math.max(60, MediaQuery.textScalerOf(context).scale(16) * 2 + 20);

  bool _startsGroup(List<QuickSwitchItem> results, int index) =>
      results[index].group.isNotEmpty &&
      (index == 0 || results[index - 1].group != results[index].group);

  double _headerHeight(List<QuickSwitchItem> results, int index) =>
      _startsGroup(results, index)
      ? MediaQuery.textScalerOf(context).scale(12) + 16
      : 0;

  void _move(int delta) {
    final results = _results;
    if (results.isEmpty) return;
    setState(() => _selected = (_selected + delta) % results.length);
    if (_scroll.hasClients) {
      var top = 0.0;
      for (var index = 0; index < _selected; index++) {
        top += _rowHeight + _headerHeight(results, index);
      }
      final bottom = top + _headerHeight(results, _selected) + _rowHeight;
      if (top < _scroll.offset) {
        _scroll.jumpTo(top);
      } else if (bottom > _scroll.offset + _scroll.position.viewportDimension) {
        _scroll.jumpTo(
          (bottom - _scroll.position.viewportDimension).clamp(
            0.0,
            _scroll.position.maxScrollExtent,
          ),
        );
      }
    }
  }

  void _activate() {
    final results = _results;
    if (results.isNotEmpty) Navigator.of(context).pop(results[_selected]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final results = _results;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 640,
        height: math.min(560, MediaQuery.sizeOf(context).height * .78),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): _activate,
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(context).pop(),
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title ?? l10n.auxQuickSwitchTitle,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.auxQuickSwitchClose,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  key: const Key('quick-switch-search'),
                  autofocus: true,
                  onChanged: (value) {
                    setState(() {
                      _query = value;
                      _selected = 0;
                    });
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                  },
                  onSubmitted: (_) => _activate(),
                  decoration: InputDecoration(
                    hintText: widget.searchHint ?? l10n.auxQuickSwitchSearch,
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            widget.emptyMessage ?? l10n.auxQuickSwitchNoMatches,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final item = results[index];
                          return SizedBox(
                            height: _rowHeight + _headerHeight(results, index),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_startsGroup(results, index))
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      item.group,
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    child: ListTile(
                                      key: Key('quick-switch-result-$index'),
                                      selected: index == _selected,
                                      dense: true,
                                      selectedTileColor:
                                          theme.colorScheme.secondaryContainer,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          SalpTokens.radiusControl,
                                        ),
                                      ),
                                      leading: Icon(item.icon),
                                      title: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        item.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onTap: () =>
                                          Navigator.of(context).pop(item),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l10n.auxQuickSwitchFooter,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
