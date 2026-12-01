import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/host_search.dart';
import '../core/host_target.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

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
    required this.hosts,
    required this.onConnectHost,
    required this.onTarget,
    required this.onLocal,
    required this.onSerial,
    required this.onQuickSwitch,
    this.entries = const [],
    this.onClear,
    this.newConnectionFocus,
  });
  final List<Host> hosts;
  final ValueChanged<Host> onConnectHost;
  final ValueChanged<HostTarget> onTarget;
  final VoidCallback onLocal;
  final VoidCallback onSerial;
  final VoidCallback onQuickSwitch;
  final List<HomeEntry> entries;
  final VoidCallback? onClear;
  final FocusNode? newConnectionFocus;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _search = TextEditingController();
  String query = '';
  bool searchOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void submit() {
    final target = HostTarget.parse(_search.text);
    if (target == null) {
      // Ambiguous text must never create a draft or a connection.
      setState(() => searchOnly = _search.text.trim().isNotEmpty);
      return;
    }
    widget.onTarget(target);
  }

  void clearQuery() {
    _search.clear();
    setState(() {
      query = '';
      searchOnly = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hosts = widget.hosts
        .where((host) => matchesWords(hostSearchText(host), query))
        .toList();
    final canSubmit = _search.text.trim().isNotEmpty;
    return ListView(
      key: const Key('home-page'),
      padding: const EdgeInsets.fromLTRB(
        SalpTokens.space4,
        SalpTokens.space6,
        SalpTokens.space4,
        SalpTokens.space8,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: SalpTokens.space4,
                  runSpacing: SalpTokens.space2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.workspaceHomeTitle,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: SalpTokens.space1),
                        Text(
                          l10n.workspaceHomeSubtitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: SalpTokens.space4),
                    Tooltip(
                      message: l10n.workspaceQuickSwitchShortcut,
                      child: OutlinedButton.icon(
                        key: const Key('home-quick-switch'),
                        onPressed: widget.onQuickSwitch,
                        icon: const Icon(Icons.search, size: 18),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(l10n.workspaceQuickSwitch),
                            if (!Platform.isAndroid) ...[
                              const SizedBox(width: SalpTokens.space2),
                              Text(
                                l10n.workspaceQuickSwitchShortcut,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: SalpTokens.space5),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(SalpTokens.space4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final field = TextField(
                              key: const Key('home-new-connection'),
                              controller: _search,
                              focusNode: widget.newConnectionFocus,
                              autocorrect: false,
                              textInputAction: TextInputAction.go,
                              onChanged: (value) => setState(() {
                                query = value.trim().toLowerCase();
                                searchOnly = false;
                              }),
                              onSubmitted: (_) => canSubmit ? submit() : null,
                              decoration: InputDecoration(
                                hintText: l10n.workspaceNewConnectionHint,
                                prefixIcon: const Icon(Icons.link, size: 20),
                                suffixIcon: canSubmit
                                    ? IconButton(
                                        tooltip: l10n.workspaceClearSearch,
                                        onPressed: clearQuery,
                                        icon: const Icon(Icons.close, size: 18),
                                      )
                                    : null,
                              ),
                            );
                            final button = FilledButton.icon(
                              key: const Key('home-new-connection-submit'),
                              onPressed: canSubmit ? submit : null,
                              icon: const Icon(Icons.add, size: 18),
                              label: Text(l10n.workspaceNewConnection),
                            );
                            if (constraints.maxWidth < 520) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  field,
                                  const SizedBox(height: SalpTokens.space2),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: button,
                                  ),
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: field),
                                const SizedBox(width: SalpTokens.space2),
                                button,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: SalpTokens.space2),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: SalpTokens.space1),
                            Expanded(
                              child: Text(
                                l10n.workspaceNewConnectionDraftNote,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (searchOnly)
                          Padding(
                            key: const Key('home-new-connection-hint'),
                            padding: const EdgeInsets.only(
                              top: SalpTokens.space2,
                            ),
                            child: Text(
                              l10n.workspaceSearchOnlyHint,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.error,
                              ),
                            ),
                          ),
                        const SizedBox(height: SalpTokens.space4),
                        DimmedHeading(
                          title: l10n.workspaceSavedHosts,
                          trailing: l10n.workspaceMatchCount(hosts.length),
                        ),
                        const SizedBox(height: SalpTokens.space2),
                        if (widget.hosts.isEmpty)
                          Text(
                            l10n.workspaceNoSavedHosts,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          )
                        else if (hosts.isEmpty)
                          Text(
                            l10n.workspaceNoHostMatch,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          )
                        else
                          for (final host in hosts)
                            Padding(
                              key: Key('home-host-${host.id}'),
                              padding: const EdgeInsets.only(
                                bottom: SalpTokens.space2,
                              ),
                              child: Material(
                                color: colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(
                                  SalpTokens.radiusControl,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    SalpTokens.space3,
                                    SalpTokens.space2,
                                    SalpTokens.space2,
                                    SalpTokens.space2,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        host.protocol == Protocol.rdp ||
                                                host.protocol == Protocol.vnc
                                            ? Icons.desktop_windows_outlined
                                            : Icons.dns_outlined,
                                        size: 20,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(width: SalpTokens.space2),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              host.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall,
                                            ),
                                            Text(
                                              '${host.username.isEmpty ? '' : '${host.username}@'}${host.address}:${host.port}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                    fontFamily:
                                                        SalpTokens.monoFontFamily,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: SalpTokens.space2),
                                      Text(
                                        host.protocol.name.toUpperCase(),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                      const SizedBox(width: SalpTokens.space2),
                                      FilledButton(
                                        key: Key('home-host-connect-${host.id}'),
                                        onPressed: () =>
                                            widget.onConnectHost(host),
                                        child: Text(l10n.workspaceConnect),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
                if (!Platform.isAndroid) ...[
                  const SizedBox(height: SalpTokens.space5),
                  DimmedHeading(
                    title: l10n.workspaceLocalEntries,
                    trailing: l10n.workspaceLocalEntriesNote,
                  ),
                  const SizedBox(height: SalpTokens.space2),
                  Wrap(
                    spacing: SalpTokens.space2,
                    runSpacing: SalpTokens.space2,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('home-local-terminal'),
                        onPressed: widget.onLocal,
                        icon: const Icon(Icons.terminal, size: 18),
                        label: Text(l10n.workspaceLocalTerminal),
                      ),
                      OutlinedButton.icon(
                        key: const Key('home-serial'),
                        onPressed: widget.onSerial,
                        icon: const Icon(Icons.usb, size: 18),
                        label: Text(l10n.workspaceSerial),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: SalpTokens.space5),
                Row(
                  children: [
                    Expanded(
                      child: DimmedHeading(
                        title: l10n.workspaceRecent,
                        trailing: l10n.workspaceRecentNote,
                      ),
                    ),
                    if (widget.entries.isNotEmpty)
                      TextButton(
                        key: const Key('home-clear-history'),
                        onPressed: widget.onClear,
                        child: Text(l10n.workspaceClearHistory),
                      ),
                  ],
                ),
                const SizedBox(height: SalpTokens.space1),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lock_outline,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: SalpTokens.space1),
                    Expanded(
                      child: Text(
                        l10n.workspaceHistoryStorage,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: SalpTokens.space2),
                if (widget.entries.isEmpty)
                  Text(
                    l10n.workspaceNoRecent,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  for (final entry in widget.entries)
                    Card(
                      margin: const EdgeInsets.only(bottom: SalpTokens.space2),
                      child: ListTile(
                        leading: Icon(
                          entry.active ? Icons.terminal : Icons.history,
                        ),
                        title: Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          entry.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: entry.onOpen,
                        trailing: entry.onRemove == null
                            ? IconButton(
                                tooltip: l10n.workspaceOpenRecent,
                                onPressed: entry.onOpen,
                                icon: const Icon(Icons.arrow_forward),
                              )
                            : IconButton(
                                tooltip: l10n.workspaceRemoveRecent,
                                onPressed: entry.onRemove,
                                icon: const Icon(Icons.close),
                              ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class DimmedHeading extends StatelessWidget {
  const DimmedHeading({super.key, required this.title, this.trailing});
  final String title;
  final String? trailing;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Wrap(
      spacing: SalpTokens.space2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        if (trailing != null)
          Text(
            trailing!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
