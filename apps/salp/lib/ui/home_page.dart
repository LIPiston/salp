import 'package:material_ui/material_ui.dart';

class HomeEntry {
  const HomeEntry({
    required this.title,
    required this.subtitle,
    required this.onOpen,
    this.onRemove,
    this.active = false,
  });
  final String title, subtitle;
  final VoidCallback onOpen;
  final VoidCallback? onRemove;
  final bool active;
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onHosts,
    this.entries = const [],
    this.onClear,
  });
  final VoidCallback onHosts;
  final List<HomeEntry> entries;
  final VoidCallback? onClear;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String query = '';
  @override
  Widget build(BuildContext context) => ListView(
    key: const Key('home-page'),
    padding: const EdgeInsets.all(24),
    children: [
      Text('近期连接', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text('返回正在使用的会话，或重新连接最近访问的主机。'),
      const SizedBox(height: 24),
      if (widget.entries.isNotEmpty) ...[
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: '搜索近期连接',
          ),
          onChanged: (value) => setState(() => query = value.toLowerCase()),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: widget.onClear,
            child: const Text('清空历史'),
          ),
        ),
        for (final entry in widget.entries.where(
          (e) => '${e.title} ${e.subtitle}'.toLowerCase().contains(query),
        ))
          Card(
            child: ListTile(
              leading: Icon(entry.active ? Icons.terminal : Icons.history),
              title: Text(entry.title),
              subtitle: Text(entry.subtitle),
              onTap: entry.onOpen,
              trailing: entry.onRemove == null
                  ? const Icon(Icons.arrow_forward)
                  : IconButton(
                      tooltip: '移除记录',
                      onPressed: entry.onRemove,
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
      ] else
        const Text('暂无近期连接'),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: widget.onHosts,
          icon: const Icon(Icons.dns_outlined),
          label: const Text('前往主机'),
        ),
      ),
    ],
  );
}
