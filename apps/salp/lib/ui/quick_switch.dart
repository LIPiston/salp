import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/host_search.dart';
import '../l10n/localization.dart';

class QuickSwitchItem {
  const QuickSwitchItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onActivate,
    this.keywords = '',
  });
  final String title, subtitle, keywords;
  final IconData icon;
  final VoidCallback onActivate;
}

class QuickSwitchDialog extends StatefulWidget {
  const QuickSwitchDialog({super.key, required this.items});
  final List<QuickSwitchItem> items;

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
      math.max(76, MediaQuery.textScalerOf(context).scale(16) * 3 + 24);

  void _move(int delta) {
    final results = _results;
    if (results.isEmpty) return;
    setState(() => _selected = (_selected + delta) % results.length);
    if (_scroll.hasClients) {
      final top = _selected * _rowHeight;
      final bottom = top + _rowHeight;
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
        height: math.min(600, MediaQuery.sizeOf(context).height * .78),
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
                        l10n.auxQuickSwitchTitle,
                        style: theme.textTheme.titleLarge,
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
                    hintText: l10n.auxQuickSwitchSearch,
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: results.isEmpty
                    ? Center(child: Text(l10n.auxQuickSwitchNoMatches))
                    : ListView.builder(
                        controller: _scroll,
                        itemCount: results.length,
                        itemExtent: _rowHeight,
                        itemBuilder: (context, index) {
                          final item = results[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: ListTile(
                              key: Key('quick-switch-result-$index'),
                              selected: index == _selected,
                              selectedTileColor:
                                  theme.colorScheme.secondaryContainer,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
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
                              onTap: () => Navigator.of(context).pop(item),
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
