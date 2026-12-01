import 'package:material_ui/material_ui.dart';

import '../core/system_fonts.dart';
import '../l10n/localization.dart';

class FontPicker extends StatefulWidget {
  const FontPicker({super.key, required this.terminal, this.current});
  final bool terminal;
  final String? current;
  @override
  State<FontPicker> createState() => _FontPickerState();
}

class _FontPickerState extends State<FontPicker> {
  List<FontChoice>? choices;
  String query = '';
  Object? error;
  bool all = false, loadingFont = false;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    try {
      final result = await SystemFontService.instance.list(
        refresh: choices != null || error != null,
      );
      if (mounted) {
        setState(() {
          choices = result;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = LocalizedException((l10n) => l10n.auxFontReadFailed),
        );
      }
    }
  }

  Future<void> select(FontChoice choice) async {
    setState(() {
      loadingFont = true;
      error = null;
    });
    try {
      await SystemFontService.instance.load(choice);
      if (mounted) Navigator.pop(context, choice.family);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = LocalizedException((l10n) => l10n.auxFontLoadFailed),
        );
      }
    } finally {
      if (mounted) setState(() => loadingFont = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.terminal ? l10n.auxFontTitleTerminal : l10n.auxFontTitleUi,
      ),
      content: SizedBox(
        width: 520,
        height: 480,
        child: Column(
          children: [
            TextField(
              key: const Key('font-search'),
              decoration: InputDecoration(
                labelText: l10n.auxFontSearchLabel,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => query = value.toLowerCase()),
            ),
            if (widget.terminal)
              SwitchListTile(
                title: Text(l10n.auxFontShowAll),
                subtitle: Text(l10n.auxFontShowAllHint),
                value: all,
                onChanged: (value) => setState(() => all = value),
              ),
            if (loadingFont) Text(l10n.auxFontLoading),
            if (error != null) Text('$error'),
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    title: Text(l10n.auxFontSystemDefault),
                    onTap: () => Navigator.pop(context, ''),
                  ),
                  if (choices == null && error == null)
                    ListTile(title: Text(l10n.auxFontReading)),
                  if (widget.current != null &&
                      choices != null &&
                      !choices!.any((c) => c.family == widget.current))
                    ListTile(
                      title: Text(
                        l10n.auxFontCurrentUnavailable(widget.current!),
                      ),
                      subtitle: Text(l10n.auxFontFallback),
                    ),
                  for (final choice in choices ?? <FontChoice>[])
                    if ((!widget.terminal || all || choice.monospace) &&
                        choice.family.toLowerCase().contains(query))
                      ListTile(
                        title: Text(choice.family),
                        subtitle: Text(
                          choice.monospace
                              ? l10n.auxFontMonospaceHint
                              : l10n.auxFontProportionalHint,
                        ),
                        selected: widget.current == choice.family,
                        onTap: loadingFont ? null : () => select(choice),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: refresh, child: Text(l10n.auxFontRefresh)),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
      ],
    );
  }
}
