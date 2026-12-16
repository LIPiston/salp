import '../l10n/localization.dart';

enum ShortcutPlatformFilter { all, pc, apple }

enum ShortcutScopeFilter { all, workspace, terminal, files, library, palette }

class ShortcutCatalogEntry {
  const ShortcutCatalogEntry({
    required this.id,
    required this.group,
    required this.scope,
    required this.action,
    required this.pcChords,
    required this.appleChords,
    this.aliases = const [],
  });

  final String id;
  final String group;
  final ShortcutScopeFilter scope;
  final String action;
  final List<List<String>> pcChords;
  final List<List<String>> appleChords;
  final List<String> aliases;

  List<List<String>> chords(ShortcutPlatformFilter platform) =>
      switch (platform) {
        ShortcutPlatformFilter.apple => appleChords,
        ShortcutPlatformFilter.all || ShortcutPlatformFilter.pc => pcChords,
      };

  String get searchableKeys => [
    for (final chord in pcChords) chord.join(' '),
    for (final chord in appleChords) chord.join(' '),
    ...aliases,
  ].join(' ');
}

List<ShortcutCatalogEntry> shortcutCatalog(AppLocalizations l10n) => [
  ShortcutCatalogEntry(
    id: 'workspace-quick-switch',
    group: l10n.themeShortcutGroupWorkspace,
    scope: ShortcutScopeFilter.workspace,
    action: l10n.themeShortcutActionQuickSwitch,
    pcChords: [
      ['Ctrl', 'K'],
    ],
    appleChords: [
      ['Ctrl', 'K'],
    ],
    aliases: ['quick switch', '快速切换', 'library settings'],
  ),
  ShortcutCatalogEntry(
    id: 'workspace-quick-switch-global',
    group: l10n.themeShortcutGroupWorkspace,
    scope: ShortcutScopeFilter.workspace,
    action: l10n.themeShortcutActionQuickSwitchGlobal,
    pcChords: [
      ['Ctrl', 'Shift', 'K'],
    ],
    appleChords: [
      ['Ctrl', 'Shift', 'K'],
    ],
    aliases: ['quick switch', 'global', '快速切换', '全局'],
  ),
  ShortcutCatalogEntry(
    id: 'workspace-tabs',
    group: l10n.themeShortcutGroupWorkspace,
    scope: ShortcutScopeFilter.workspace,
    action: l10n.shortcutPreviousTab,
    pcChords: [
      ['Ctrl', 'PageUp'],
    ],
    appleChords: [
      ['Ctrl', 'PageUp'],
      ['Ctrl', 'PageDown'],
    ],
    aliases: ['tab', '标签', 'previous next'],
  ),
  ShortcutCatalogEntry(
    id: 'workspace-tabs-next',
    group: l10n.themeShortcutGroupWorkspace,
    scope: ShortcutScopeFilter.workspace,
    action: l10n.shortcutNextTab,
    pcChords: [
      ['Ctrl', 'PageDown'],
    ],
    appleChords: [
      ['Ctrl', 'PageDown'],
    ],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-copy',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionCopy,
    pcChords: [
      ['Ctrl', 'Shift', 'C'],
    ],
    appleChords: [
      ['Cmd', 'C'],
      ['Cmd', 'Shift', 'C'],
    ],
    aliases: ['copy', '复制'],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-paste',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionPaste,
    pcChords: [
      ['Ctrl', 'Shift', 'V'],
    ],
    appleChords: [
      ['Cmd', 'V'],
      ['Cmd', 'Shift', 'V'],
    ],
    aliases: ['paste', '粘贴'],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-select-all',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionSelectAll,
    pcChords: [
      ['Ctrl', 'Shift', 'A'],
    ],
    appleChords: [
      ['Cmd', 'A'],
      ['Cmd', 'Shift', 'A'],
    ],
    aliases: ['select all', '全选'],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-paste-insert',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionPasteInsert,
    pcChords: [
      ['Shift', 'Insert'],
    ],
    appleChords: [
      ['Shift', 'Insert'],
    ],
    aliases: ['paste', '粘贴'],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-search',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionSearch,
    pcChords: [
      ['Ctrl', 'Shift', 'F'],
    ],
    appleChords: [
      ['Ctrl', 'Shift', 'F'],
    ],
    aliases: ['find', '搜索', '查找'],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-search-next',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionSearchNext,
    pcChords: [
      ['Enter'],
    ],
    appleChords: [
      ['Enter'],
    ],
    aliases: ['find next', '下一处'],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-search-previous',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionSearchPrevious,
    pcChords: [
      ['Shift', 'Enter'],
    ],
    appleChords: [
      ['Shift', 'Enter'],
    ],
    aliases: ['find previous', '上一处'],
  ),
  ShortcutCatalogEntry(
    id: 'terminal-search-close',
    group: l10n.themeShortcutGroupTerminal,
    scope: ShortcutScopeFilter.terminal,
    action: l10n.themeShortcutActionSearchClose,
    pcChords: [
      ['Esc'],
    ],
    appleChords: [
      ['Esc'],
    ],
    aliases: ['find close', '关闭查找'],
  ),
  ShortcutCatalogEntry(
    id: 'files-filter',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesFilter,
    pcChords: [
      ['Ctrl', 'F'],
    ],
    appleChords: [
      ['Ctrl', 'F'],
    ],
    aliases: ['file', '文件', 'filter', '筛选'],
  ),
  ShortcutCatalogEntry(
    id: 'files-go-to',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesGoTo,
    pcChords: [
      ['Ctrl', 'L'],
    ],
    appleChords: [
      ['Ctrl', 'L'],
    ],
    aliases: ['file', '文件', 'directory', '目录'],
  ),
  ShortcutCatalogEntry(
    id: 'files-refresh',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesRefresh,
    pcChords: [
      ['F5'],
      ['Ctrl', 'R'],
    ],
    appleChords: [
      ['F5'],
      ['Ctrl', 'R'],
    ],
    aliases: ['file', '文件', 'refresh', '刷新'],
  ),
  ShortcutCatalogEntry(
    id: 'files-back',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesBack,
    pcChords: [
      ['Alt', '←'],
    ],
    appleChords: [
      ['Alt', '←'],
    ],
    aliases: ['file', '文件', 'back', '后退'],
  ),
  ShortcutCatalogEntry(
    id: 'files-forward',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesForward,
    pcChords: [
      ['Alt', '→'],
    ],
    appleChords: [
      ['Alt', '→'],
    ],
    aliases: ['file', '文件', 'forward', '前进'],
  ),
  ShortcutCatalogEntry(
    id: 'files-parent',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesParent,
    pcChords: [
      ['Alt', '↑'],
    ],
    appleChords: [
      ['Alt', '↑'],
    ],
    aliases: ['file', '文件', 'parent', '上级'],
  ),
  ShortcutCatalogEntry(
    id: 'files-open',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesOpen,
    pcChords: [
      ['Enter'],
    ],
    appleChords: [
      ['Enter'],
    ],
    aliases: ['file', '文件', 'open', '打开'],
  ),
  ShortcutCatalogEntry(
    id: 'files-clear-filter',
    group: l10n.themeShortcutGroupFiles,
    scope: ShortcutScopeFilter.files,
    action: l10n.themeShortcutActionFilesClear,
    pcChords: [
      ['Esc'],
    ],
    appleChords: [
      ['Esc'],
    ],
    aliases: ['file', '文件', 'clear', '清空'],
  ),
  ShortcutCatalogEntry(
    id: 'library-open',
    group: l10n.themeShortcutGroupLibrary,
    scope: ShortcutScopeFilter.library,
    action: l10n.themeShortcutActionLibraryOpen,
    pcChords: [
      ['Enter'],
    ],
    appleChords: [
      ['Enter'],
    ],
    aliases: ['host', '主机', 'open', '打开'],
  ),
  ShortcutCatalogEntry(
    id: 'library-select',
    group: l10n.themeShortcutGroupLibrary,
    scope: ShortcutScopeFilter.library,
    action: l10n.themeShortcutActionLibrarySelect,
    pcChords: [
      ['Space'],
    ],
    appleChords: [
      ['Space'],
    ],
    aliases: ['host', '主机', 'select', '选择'],
  ),
  ShortcutCatalogEntry(
    id: 'palette-move',
    group: l10n.themeShortcutGroupPalette,
    scope: ShortcutScopeFilter.palette,
    action: l10n.themeShortcutActionPaletteMove,
    pcChords: [
      ['↑'],
      ['↓'],
    ],
    appleChords: [
      ['↑'],
      ['↓'],
    ],
    aliases: ['command palette', '命令面板', 'quick switch', '上下'],
  ),
  ShortcutCatalogEntry(
    id: 'palette-accept',
    group: l10n.themeShortcutGroupPalette,
    scope: ShortcutScopeFilter.palette,
    action: l10n.themeShortcutActionPaletteAccept,
    pcChords: [
      ['Enter'],
    ],
    appleChords: [
      ['Enter'],
    ],
    aliases: ['command palette', '命令面板', 'open', '打开'],
  ),
  ShortcutCatalogEntry(
    id: 'palette-close',
    group: l10n.themeShortcutGroupPalette,
    scope: ShortcutScopeFilter.palette,
    action: l10n.themeShortcutActionPaletteClose,
    pcChords: [
      ['Esc'],
    ],
    appleChords: [
      ['Esc'],
    ],
    aliases: ['command palette', '命令面板', 'close', '关闭'],
  ),
];
