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
      if (mounted) setState(() => error = '无法读取系统字体，请重试');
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
      if (mounted) setState(() => error = '字体无法加载，已保留原选择');
    } finally {
      if (mounted) setState(() => loadingFont = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.terminal ? '选择终端字体' : '选择界面字体'),
    content: SizedBox(
      width: 520,
      height: 480,
      child: Column(
        children: [
          TextField(
            key: const Key('font-search'),
            decoration: const InputDecoration(
              labelText: '搜索系统字体',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => query = value.toLowerCase()),
          ),
          if (widget.terminal)
            SwitchListTile(
              title: const Text('显示全部字体'),
              subtitle: const Text('默认只列出已确认的等宽字体'),
              value: all,
              onChanged: (value) => setState(() => all = value),
            ),
          if (loadingFont) const Text('正在加载字体…'),
          if (error != null) Text(error!),
          Expanded(
            child: ListView(
              children: [
                ListTile(
                  title: const Text('系统默认'),
                  onTap: () => Navigator.pop(context, ''),
                ),
                if (choices == null && error == null)
                  const ListTile(title: Text('正在读取系统字体…')),
                if (widget.current != null &&
                    choices != null &&
                    !choices!.any((c) => c.family == widget.current))
                  ListTile(
                    title: Text('${widget.current} · 当前不可用'),
                    subtitle: const Text('使用系统字体回退'),
                  ),
                for (final choice in choices ?? <FontChoice>[])
                  if ((!widget.terminal || all || choice.monospace) &&
                      choice.family.toLowerCase().contains(query))
                    ListTile(
                      title: Text(choice.family),
                      subtitle: Text(
                        choice.monospace
                            ? '等宽 · Aa 中文 0123456789'
                            : 'Aa 中文 0123456789',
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
      TextButton(onPressed: refresh, child: const Text('刷新列表')),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
    ],
  );
}
