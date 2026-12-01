import 'package:material_ui/material_ui.dart';

import '../l10n/localization.dart';

/// The same form can be hosted by a local page stack or a legacy dialog.
class FormSurface extends StatelessWidget {
  const FormSurface({
    super.key,
    this.embedded = false,
    required this.title,
    required this.content,
    this.actions = const [],
    this.insetPadding,
    this.onBack,
    this.backLabel,
  });
  final bool embedded;
  final Widget title, content;
  final List<Widget> actions;
  final EdgeInsets? insetPadding;
  final VoidCallback? onBack;
  final String? backLabel;
  @override
  Widget build(BuildContext context) {
    if (!embedded) {
      return AlertDialog(
        title: title,
        content: content,
        actions: actions,
        insetPadding:
            insetPadding ??
            const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      );
    }
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          SizedBox(
            height: 56,
            child: Row(
              children: [
                IconButton(
                  tooltip: backLabel ?? context.l10n.auxCommonBack,
                  onPressed: onBack ?? () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back),
                ),
                Expanded(
                  child: DefaultTextStyle(
                    style: Theme.of(context).textTheme.titleLarge!,
                    child: title,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(padding: const EdgeInsets.all(24), child: content),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: actions,
            ),
          ),
        ],
      ),
    );
  }
}
