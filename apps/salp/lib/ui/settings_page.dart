import '../core/system_fonts.dart';
import 'background_settings.dart';
import 'font_picker.dart';

import 'dart:io';

import '../core/mcp.dart';
import 'mcp_dialog.dart';
import '../core/sensitive_authentication.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../core/appearance.dart';
import '../core/desktop_tray.dart';
import '../core/repository.dart';
import '../core/master_password.dart';
import '../core/sync_service.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'highlight_dialog.dart';
import 'sensitive_authentication.dart';
import 'settings_components.dart';
import 'sync_dialog.dart';

enum SettingsSection { appearance, terminal, security, sync, mcp, general }

extension on SettingsSection {
  String get label => switch (this) {
    SettingsSection.general => '关于',
    SettingsSection.mcp => 'MCP',
    SettingsSection.appearance => '外观',
    SettingsSection.terminal => '终端',
    SettingsSection.security => '安全',
    SettingsSection.sync => '同步',
  };

  IconData get icon => switch (this) {
    SettingsSection.general => Icons.info_outline,
    SettingsSection.mcp => Icons.smart_toy_outlined,
    SettingsSection.appearance => Icons.palette_outlined,
    SettingsSection.terminal => Icons.terminal,
    SettingsSection.security => Icons.shield_outlined,
    SettingsSection.sync => Icons.sync,
  };
}

enum _SaveState { saved, saving, error }

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.repository,
    required this.onClose,
    required this.onSectionChanged,
    required this.onChanged,
    this.initialSection = SettingsSection.appearance,
    this.mcpServer,
  });
  final McpServer? mcpServer;
  final VoidCallback onClose;
  final ValueChanged<SettingsSection> onSectionChanged;
  final VoidCallback onChanged;
  final SettingsSection initialSection;
  final Repository repository;
  @override
  State<SettingsPage> createState() => SettingsPageState();
}

class SettingsPageState extends State<SettingsPage> {
  late final int authority;
  late SettingsSection section;
  late AppearanceSettings _appearance;
  _SaveState _saveState = _SaveState.saved;
  int _saveGeneration = 0;
  final _pending = <Future<bool>>{};
  final _syncKey = GlobalKey<SyncPanelState>();
  bool _syncVisited = false;
  final _scroll = {
    for (final value in SettingsSection.values) value: ScrollController(),
  };
  final search = TextEditingController();
  final _anchors = <String, GlobalKey>{};
  bool backCategory() {
    if (MediaQuery.sizeOf(context).width >= 680 || !_categoryDetail) {
      return false;
    }
    setState(() => _categoryDetail = false);
    return true;
  }

  void locate(SettingsSection value, String query) {
    search.clear();
    selectSection(value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final candidates = _anchors.entries.where(
        (entry) =>
            entry.key.contains(query) ||
            (query.contains('字体') && entry.key.contains('文字')) ||
            (query.contains('字号') && entry.key.contains('文字')),
      );
      final target = candidates.firstOrNull?.value.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 200),
        );
      }
    });
  }

  bool _categoryDetail = false, _mcpAuthorized = false;
  final _mcpKey = GlobalKey();
  static const _searchTerms = {
    SettingsSection.appearance: '外观 主题 颜色预设 界面字体 字号 背景 图片 URL 状态栏 详细提示 本地终端 串口',
    SettingsSection.terminal: '终端 字体 字号 输出 着色 快捷键',
    SettingsSection.security: '安全 主密码 锁定 敏感操作 身份核验',
    SettingsSection.sync: '同步 WebDAV 备份',
    SettingsSection.mcp: 'MCP 服务 客户端 agent 监听 审批 密钥',
    SettingsSection.general: '关于 版本 许可证 关闭 窗口 系统托盘',
  };
  bool busy = false;
  String? error;
  final uiFont = TextEditingController();
  final terminalFont = TextEditingController();
  final preview = Terminal()
    ..write(
      'salp@workbench:~\$ bash\r\n'
      'bash-5.2\$ echo "The quick brown fox jumps over the lazy dog"\r\n'
      'The quick brown fox jumps over the lazy dog\r\n'
      'bash-5.2\$ echo "我可以吞下玻璃而不伤身体"\r\n'
      '我可以吞下玻璃而不伤身体\r\n'
      '\x1b[32mOK\x1b[0m 对齐 0123456789',
    );

  @override
  void initState() {
    super.initState();
    authority = widget.repository.epoch;
    section = widget.initialSection;
    _syncVisited = section == SettingsSection.sync;
    _appearance = widget.repository.appearance.value;
    uiFont.text = _appearance.uiFontFamily ?? '';
    terminalFont.text = _appearance.terminalFontFamily ?? '';
    uiFont.addListener(_draftChanged);
    terminalFont.addListener(_draftChanged);
  }

  void _draftChanged() {
    if (mounted) setState(() {});
  }

  bool get _dirtyFonts {
    final saved = widget.repository.appearance.value;
    return uiFont.text.trim() != (saved.uiFontFamily ?? '') ||
        terminalFont.text.trim() != (saved.terminalFontFamily ?? '');
  }

  Future<bool> _track(Future<bool> operation) async {
    _pending.add(operation);
    try {
      return await operation;
    } finally {
      _pending.remove(operation);
    }
  }

  Future<bool> requestClose() async {
    while (_pending.isNotEmpty) {
      final results = await Future.wait(_pending.toList());
      if (!mounted || results.contains(false)) return false;
    }
    if (!await (_syncKey.currentState?.requestClose() ?? Future.value(true))) {
      return false;
    }
    if (!mounted) return false;
    if (!_dirtyFonts) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('字体名称尚未保存'),
        content: const Text('已保存的设置会保留。如何处理尚未提交的字体名称？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'continue'),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: const Text('放弃未提交内容'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'save'),
            child: const Text('保存并关闭'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'continue') return false;
    if (choice == 'discard') return true;
    final saved = await _saveAppearance(
      _appearance.copyWith(
        uiFontFamily: uiFont.text.trim(),
        clearUiFontFamily: uiFont.text.trim().isEmpty,
        terminalFontFamily: terminalFont.text.trim(),
        clearTerminalFontFamily: terminalFont.text.trim().isEmpty,
      ),
      submitUiFont: true,
      submitTerminalFont: true,
    );
    return saved && mounted && !_dirtyFonts;
  }

  void invalidate() => _syncKey.currentState?.invalidate();

  void selectSection(SettingsSection value) {
    _categoryDetail = true;
    setState(() {
      section = value;
      if (value == SettingsSection.sync) _syncVisited = true;
    });
    widget.onSectionChanged(value);
  }

  @override
  void dispose() {
    search.dispose();
    uiFont.dispose();
    terminalFont.dispose();
    for (final controller in _scroll.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<bool> _saveAppearance(
    AppearanceSettings next, {
    bool submitUiFont = false,
    bool submitTerminalFont = false,
  }) => _track(
    _writeAppearance(
      next,
      submitUiFont: submitUiFont,
      submitTerminalFont: submitTerminalFont,
    ),
  );

  Future<bool> _writeAppearance(
    AppearanceSettings next, {
    required bool submitUiFont,
    required bool submitTerminalFont,
  }) async {
    final generation = ++_saveGeneration;
    final submittedUiFont = uiFont.text;
    final submittedTerminalFont = terminalFont.text;
    setState(() {
      _appearance = next;
      _saveState = _SaveState.saving;
      error = null;
    });
    try {
      // The epoch is captured once when this dialog opens. A lock/unlock while
      // the dialog is alive must reject this draft, never re-capture authority.
      widget.repository.checkAuthority(authority);
      await widget.repository.update((draft) {
        draft.appearance.value = next.copyWith(
          background: draft.appearance.value.background,
        );
      }, authority: authority);
      if (!mounted) return false;
      if (generation == _saveGeneration) {
        setState(() => _saveState = _SaveState.saved);
      }
      widget.onChanged();
      return true;
    } catch (_) {
      if (!mounted || generation != _saveGeneration) return false;
      setState(() {
        _appearance = widget.repository.appearance.value;
        // Restore failed submissions without erasing text typed while the
        // asynchronous write was pending.
        if (submitUiFont && uiFont.text == submittedUiFont) {
          uiFont.text = _appearance.uiFontFamily ?? '';
        }
        if (submitTerminalFont && terminalFont.text == submittedTerminalFont) {
          terminalFont.text = _appearance.terminalFontFamily ?? '';
        }
        _saveState = _SaveState.error;
        error = '未保存，已恢复上一值';
      });
      return false;
    }
  }

  void _selectPreset(AppearancePreset preset) {
    if (_appearance.preset == preset) return;
    unawaited(_saveAppearance(_appearance.copyWith(preset: preset)));
  }

  void _applyUiFont() {
    final value = uiFont.text.trim();
    final next = value.isEmpty
        ? _appearance.copyWith(clearUiFontFamily: true)
        : _appearance.copyWith(uiFontFamily: value);
    if (next == _appearance) return;
    unawaited(_saveAppearance(next, submitUiFont: true));
  }

  void _applyTerminalFont() {
    final value = terminalFont.text.trim();
    final next = value.isEmpty
        ? _appearance.copyWith(clearTerminalFontFamily: true)
        : _appearance.copyWith(terminalFontFamily: value);
    if (next == _appearance) return;
    unawaited(_saveAppearance(next, submitTerminalFont: true));
  }

  void _setUiSize(double delta) {
    final next = (_appearance.uiFontSize + delta)
        .clamp(
          AppearanceSettings.minUiFontSize,
          AppearanceSettings.maxUiFontSize,
        )
        .toDouble();
    if (next == _appearance.uiFontSize) return;
    unawaited(_saveAppearance(_appearance.copyWith(uiFontSize: next)));
  }

  void _setTerminalSize(double delta) {
    final next = (_appearance.terminalFontSize + delta)
        .clamp(
          AppearanceSettings.minTerminalFontSize,
          AppearanceSettings.maxTerminalFontSize,
        )
        .toDouble();
    if (next == _appearance.terminalFontSize) return;
    unawaited(_saveAppearance(_appearance.copyWith(terminalFontSize: next)));
  }

  void _setStatusBarHints(bool value) {
    if (_appearance.showStatusBarHints == value) return;
    unawaited(
      _saveAppearance(_appearance.copyWith(showStatusBarHints: value)),
    );
  }

  Future<void> _resetAppearance() async {
    final confirmed = await confirmDialog(
      context,
      '重置外观与终端？',
      '只重置主题预设、界面字体与终端字体/字号；不会改动安全、同步、主机或凭据。',
    );
    if (!confirmed || !mounted) return;
    uiFont.clear();
    terminalFont.clear();
    await _saveAppearance(
      const AppearanceSettings(),
      submitUiFont: true,
      submitTerminalFont: true,
    );
  }

  String? get _fallbackNote {
    final notes = <String>[];
    if (section == SettingsSection.appearance &&
        _appearance.uiFontFamily != null &&
        !SystemFontService.instance.isLoaded(_appearance.uiFontFamily!)) {
      final family = _appearance.uiFontFamily!;
      notes.add('界面字体“$family”：无法确认系统能否解析；如果不可用，将回退到系统界面字体。');
    }
    if (section == SettingsSection.terminal &&
        _appearance.terminalFontFamily != null &&
        !SystemFontService.instance.isLoaded(_appearance.terminalFontFamily!)) {
      final family = _appearance.terminalFontFamily!;
      notes.add('终端字体“$family”：无法确认系统能否解析；如果不可用，将回退到系统等宽字体。');
    }
    return notes.isEmpty ? null : notes.join('\n');
  }

  Future<void> master() async {
    final repo = widget.repository;
    final openedAt = authority;
    String? old;
    if (repo.masterPassword != null) {
      old = await textDialog(context, '验证当前主密码', secret: true);
      if (old == null) return;
      if (!await MasterPassword.verify(old, repo.masterPassword!)) {
        if (mounted) setState(() => error = '主密码不正确');
        return;
      }
    }
    if (!mounted) return;
    final password = await textDialog(context, '设置主密码（至少 8 字符）', secret: true);
    if (password == null || !mounted) return;
    final confirmation = await textDialog(context, '再次输入主密码', secret: true);
    if (confirmation != password) {
      if (mounted) setState(() => error = '两次输入不一致');
      return;
    }
    await _securityWrite(() async {
      repo.checkAuthority(openedAt);
      await changeMasterPassword(repo, old, password);
    }, '主密码设置未完成，请检查密码长度与同步状态');
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 600;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final minimum = compact ? 48.0 : 40.0;
      final target = WidgetStatePropertyAll(Size(0, minimum));
      return Theme(
        data: theme.copyWith(
          visualDensity: VisualDensity.standard,
          inputDecorationTheme: theme.inputDecorationTheme.copyWith(
            constraints: BoxConstraints(minHeight: minimum),
          ),
          textButtonTheme: TextButtonThemeData(
            style: theme.textButtonTheme.style?.copyWith(minimumSize: target),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: theme.outlinedButtonTheme.style?.copyWith(
              minimumSize: target,
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: theme.filledButtonTheme.style?.copyWith(minimumSize: target),
          ),
        ),
        child: Material(
          key: const Key('settings-panel'),
          color: colors.surface,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 16 : 24,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    if (compact && _categoryDetail)
                      IconButton(
                        tooltip: '返回设置分类',
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () =>
                            setState(() => _categoryDetail = false),
                      ),
                    Text('设置', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: 360,
                          child: TextField(
                            key: const Key('settings-search'),
                            controller: search,
                            decoration: const InputDecoration(
                              hintText: '搜索设置',
                              prefixIcon: Icon(Icons.search),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (search.text.trim().isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final value in SettingsSection.values.where(
                        (v) => _searchTerms[v]!.toLowerCase().contains(
                          search.text.trim().toLowerCase(),
                        ),
                      ))
                        ListTile(
                          key: Key('settings-result-${value.name}'),
                          leading: Icon(value.icon),
                          title: Text(value.label),
                          subtitle: Text(_searchTerms[value]!),
                          onTap: () {
                            search.clear();
                            selectSection(value);
                          },
                        ),
                    ],
                  ),
                ),
              Divider(height: 1, color: colors.outlineVariant),
              Expanded(
                child: compact
                    ? (_categoryDetail ? _content() : _navigation(false))
                    : Row(
                        children: [
                          SizedBox(
                            width: constraints.maxWidth >= 840 ? 184 : 156,
                            child: _navigation(false),
                          ),
                          VerticalDivider(
                            width: 1,
                            color: colors.outlineVariant,
                          ),
                          Expanded(child: _content()),
                        ],
                      ),
              ),
              Divider(height: 1, color: colors.outlineVariant),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 16 : 24,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          section == SettingsSection.sync
                              ? (_syncKey.currentState?.status ?? '连接配置仅保存在本机')
                              : error != null || _saveState == _SaveState.error
                              ? (error ?? '未保存，已恢复上一值')
                              : _saveState == _SaveState.saving || busy
                              ? '正在保存…'
                              : _dirtyFonts
                              ? '尚未保存'
                              : '已保存到本机',
                          key: const Key('settings-save-status'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: _saveState == _SaveState.error
                                    ? colors.error
                                    : colors.onSurfaceVariant,
                              ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TextButton(
                        key: const Key('settings-close'),
                        onPressed: widget.onClose,
                        child: const Text('关闭'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _navigation(bool compact) {
    if (compact) {
      return DropdownButtonFormField<SettingsSection>(
        key: ValueKey('settings-category-${section.name}'),
        initialValue: section,
        isExpanded: true,
        decoration: const InputDecoration(labelText: '设置分类'),
        items: [
          for (final value in SettingsSection.values)
            DropdownMenuItem(
              value: value,
              child: Text(
                value.label,
                key: ValueKey('settings-section-${value.name}'),
              ),
            ),
        ],
        onChanged: (value) {
          if (value != null) selectSection(value);
        },
      );
    }
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        for (final value in SettingsSection.values)
          ListTile(
            key: ValueKey('settings-section-${value.name}'),
            selected: section == value,
            leading: Icon(value.icon, size: 20),
            title: Text(value.label),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: () => selectSection(value),
          ),
      ],
    );
  }

  Widget _content() => Stack(
    fit: StackFit.expand,
    children: [
      Offstage(
        offstage:
            section == SettingsSection.sync || section == SettingsSection.mcp,
        child: _settingsContent(),
      ),
      if (_mcpAuthorized && widget.mcpServer != null)
        Offstage(
          offstage: section != SettingsSection.mcp,
          child: ExcludeFocus(
            excluding: section != SettingsSection.mcp,
            child: McpDialog(
              key: _mcpKey,
              repository: widget.repository,
              server: widget.mcpServer!,
              embedded: true,
              onClose: () => selectSection(SettingsSection.appearance),
            ),
          ),
        ),
      if (section == SettingsSection.mcp && !_mcpAuthorized)
        Center(
          child: Platform.isAndroid
              ? const Text('Android 暂不提供 MCP 服务')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('MCP 服务与客户端'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        final guard = await authorizeSensitiveDialog(
                          context,
                          widget.repository,
                          SensitiveAction.mcpConfigure,
                        );
                        if (guard == null || !mounted) return;
                        guard();
                        setState(() => _mcpAuthorized = true);
                      },
                      child: const Text('管理 MCP 服务与客户端'),
                    ),
                  ],
                ),
        ),
      if (_syncVisited)
        Offstage(
          offstage: section != SettingsSection.sync,
          child: ExcludeFocus(
            excluding: section != SettingsSection.sync,
            child: SyncPanel(
              key: _syncKey,
              repository: widget.repository,
              onChanged: () {
                if (mounted) {
                  setState(() {});
                  widget.onChanged();
                }
              },
            ),
          ),
        ),
    ],
  );

  Widget _settingsContent() => SingleChildScrollView(
    key: const Key('settings-content'),
    controller: _scroll[section],
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
    child: Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 940),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...switch (section) {
              SettingsSection.general => _general(),
              SettingsSection.appearance => _appearanceSection(),
              SettingsSection.terminal => _terminalSection(),
              SettingsSection.security => _securitySection(),
              SettingsSection.sync || SettingsSection.mcp => const <Widget>[],
            },
          ],
        ),
      ),
    ),
  );

  List<Widget> _general() => [
    if (closeToTraySupported(isAndroid: Platform.isAndroid))
      SettingsGroup(
        key: _anchors.putIfAbsent('关闭窗口', GlobalKey.new),
        title: '关闭窗口',
        description: '仅桌面端。开启且系统托盘可用时，关闭窗口会隐藏到托盘，MCP 继续运行。',
        children: [
          SettingsRow(
            label: '关闭后保留在系统托盘',
            description: widget.repository.closeToTray
                ? '关闭窗口只会隐藏；请从托盘菜单选择“退出”来结束应用。'
                : '关闭窗口会退出应用。',
            controlWidth: 64,
            control: Switch(
              key: const Key('settings-close-to-tray'),
              value: widget.repository.closeToTray,
              onChanged: busy ? null : _setCloseToTray,
            ),
          ),
        ],
      ),
    SettingsGroup(
      key: _anchors.putIfAbsent('关于 salp', GlobalKey.new),
      title: '关于 salp',
      description: '跨平台 SSH 与远程访问工作台',
      children: [
        const SettingsRow(label: '版本', control: Text('0.1.0')),
        SettingsRow(
          label: '开源许可证',
          description: 'GPL-3.0-or-later',
          control: OutlinedButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'salp',
              applicationVersion: '0.1.0',
            ),
            child: const Text('第三方许可证'),
          ),
        ),
      ],
    ),
  ];

  Future<void> _pickFont(bool terminal) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => FontPicker(
        terminal: terminal,
        current: terminal
            ? _appearance.terminalFontFamily
            : _appearance.uiFontFamily,
      ),
    );
    if (value == null ||
        !mounted ||
        widget.repository.locked ||
        widget.repository.epoch != authority) {
      return;
    }
    if (terminal) {
      terminalFont.text = value;
      _applyTerminalFont();
    } else {
      uiFont.text = value;
      _applyUiFont();
    }
  }

  Widget _fontField({required bool terminal}) {
    final prefix = terminal ? 'terminal' : 'ui';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: Key('$prefix-font-family'),
          controller: terminal ? terminalFont : uiFont,
          onTap: () => _pickFont(terminal),
          decoration: InputDecoration(
            labelText: terminal ? '等宽字体名称' : '界面字体名称',
            hintText: '系统默认 · 点选系统字体',
            suffixIcon: IconButton(
              key: Key('$prefix-font-select'),
              tooltip: '选择系统字体',
              onPressed: () => _pickFont(terminal),
              icon: const Icon(Icons.font_download_outlined),
            ),
          ),
          onSubmitted: (_) => terminal ? _applyTerminalFont() : _applyUiFont(),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: Key('$prefix-font-family-apply'),
            onPressed: terminal ? _applyTerminalFont : _applyUiFont,
            child: const Text('保存字体'),
          ),
        ),
        if (_fallbackNote != null)
          Text(
            _fallbackNote!,
            key: const Key('appearance-fallback-note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }

  List<Widget> _appearanceSection() => [
    SettingsGroup(
      key: _anchors.putIfAbsent('颜色预设', GlobalKey.new),
      title: '颜色预设',
      description: '外观偏好仅保存在本机。',
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final preset in AppearancePreset.values)
              ChoiceChip(
                key: ValueKey('appearance-preset-${preset.name}'),
                showCheckmark: false,
                label: SizedBox(
                  width: 144,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 52,
                        margin: const EdgeInsets.only(top: 8, bottom: 8),
                        decoration: BoxDecoration(
                          color: SalpPalette.forPreset(preset).background,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            Container(
                              width: 20,
                              decoration: BoxDecoration(
                                color: SalpPalette.forPreset(preset)
                                    .surfaceRaised,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    height: 6,
                                    color: SalpPalette.forPreset(preset).accent,
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    height: 6,
                                    color: SalpPalette.forPreset(preset)
                                        .surfaceHigh,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(switch (preset) {
                        AppearancePreset.graphiteTeal => '石墨青绿',
                        AppearancePreset.slateAzure => '深岩天青',
                        AppearancePreset.nocturneAmber => '暗夜琥珀',
                      }),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
                selected: _appearance.preset == preset,
                onSelected: (_) => _selectPreset(preset),
              ),
          ],
        ),
      ],
    ),
    SettingsGroup(
      key: _anchors.putIfAbsent('界面文字', GlobalKey.new),
      title: '界面文字',
      children: [
        SettingsRow(
          label: '界面字体',
          description: '从系统列表选择并预览，也可输入旧字体名称。',
          control: _fontField(terminal: false),
        ),
        _SizeControl(
          label: '界面字号',
          valueKey: const Key('ui-font-size-value'),
          decreaseKey: const Key('ui-font-size-decrease'),
          increaseKey: const Key('ui-font-size-increase'),
          value: _appearance.uiFontSize,
          minimum: AppearanceSettings.minUiFontSize,
          maximum: AppearanceSettings.maxUiFontSize,
          onDecrease: () => _setUiSize(-1),
          onIncrease: () => _setUiSize(1),
        ),
        Text(
          '连接你的工作空间 The quick brown fox jumps over the lazy dog '
          '我可以吞下玻璃而不伤身体 Aa 0123456789',
          key: const Key('ui-font-preview'),
          style: TextStyle(
            fontFamily: _appearance.uiFontFamily,
            fontSize: _appearance.uiFontSize,
          ),
        ),
      ],
    ),
    SettingsGroup(
      key: _anchors.putIfAbsent('状态栏', GlobalKey.new),
      title: '状态栏',
      description: '控制工作台底部状态栏的信息密度。',
      children: [
        SettingsRow(
          label: '显示详细提示',
          description:
              '开启后显示资源探测指标、重试与主机/脚本计数，并为本地终端和串口入口显示文字。',
          controlWidth: 64,
          control: Switch(
            key: const Key('status-bar-hints'),
            value: _appearance.showStatusBarHints,
            onChanged: busy ? null : _setStatusBarHints,
          ),
        ),
      ],
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: const Key('appearance-reset'),
        onPressed: _resetAppearance,
        icon: const Icon(Icons.restart_alt),
        label: const Text('重置外观与终端'),
      ),
    ),
    BackgroundSettingsPanel(
      key: const Key('background-settings'),
      repository: widget.repository,
    ),
  ];

  List<Widget> _terminalSection() => [
    SettingsGroup(
      key: _anchors.putIfAbsent('终端文字', GlobalKey.new),
      title: '终端文字',
      description: '独立于界面文字，应用于当前终端和预览。',
      children: [
        SettingsRow(
          label: '终端字体',
          description: '建议使用等宽字体。',
          control: _fontField(terminal: true),
        ),
        _SizeControl(
          label: '终端字号',
          valueKey: const Key('terminal-font-size-value'),
          decreaseKey: const Key('terminal-font-size-decrease'),
          increaseKey: const Key('terminal-font-size-increase'),
          value: _appearance.terminalFontSize,
          minimum: AppearanceSettings.minTerminalFontSize,
          maximum: AppearanceSettings.maxTerminalFontSize,
          onDecrease: () => _setTerminalSize(-1),
          onIncrease: () => _setTerminalSize(1),
        ),
        SizedBox(
          height: 168,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ExcludeFocus(
              child: TerminalView(
                preview,
                key: const Key('terminal-font-preview'),
                readOnly: true,
                textStyle: salpTerminalStyle(_appearance),
              ),
            ),
          ),
        ),
      ],
    ),
    SettingsGroup(
      key: _anchors.putIfAbsent('输出着色', GlobalKey.new),
      title: '输出着色',
      children: [
        SettingsRow(
          label: '终端规则着色',
          description: '字面量 / 正则 · ANSI 颜色优先',
          control: OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    final changed = await showDialog<bool>(
                      context: context,
                      builder: (_) =>
                          HighlightDialog(repository: widget.repository),
                    );
                    if (mounted && changed == true) widget.onChanged();
                  },
            child: const Text('编辑高亮规则'),
          ),
        ),
      ],
    ),
    SettingsGroup(
      key: _anchors.putIfAbsent('常用快捷键', GlobalKey.new),
      title: '常用快捷键',
      description: '查找只检索当前终端的输出。Ctrl+C、Ctrl+D 等终端按键继续发送给远端。',
      children: [
        SettingsRow(label: '快速切换主机或会话', control: Text('Ctrl + Shift + K')),
        SettingsRow(label: '查找终端输出', control: Text('Ctrl + Shift + F')),
        SettingsRow(
          label: '上一个 / 下一个标签',
          control: Text('Ctrl + PageUp / PageDown'),
        ),
        SettingsRow(
          label: '上一处 / 下一处匹配',
          control: Text('Shift + Enter / Enter'),
        ),
        SettingsRow(label: '关闭查找，返回终端', control: Text('Esc')),
      ],
    ),
  ];

  Future<void> _setCloseToTray(bool value) async {
    await _securityWrite(
      () => widget.repository.update(
        (draft) => draft.closeToTray = value,
        authority: authority,
      ),
      '保留托盘设置未保存，已恢复上一值',
    );
  }

  Future<bool> _securityWrite(Future<void> Function() action, String failure) =>
      _track(() async {
        setState(() {
          busy = true;
          error = null;
        });
        try {
          widget.repository.checkAuthority(authority);
          await action();
          if (!mounted) return false;
          setState(() {
            error = null;
          });
          widget.onChanged();
          return true;
        } catch (_) {
          if (mounted) setState(() => error = failure);
          return false;
        } finally {
          if (mounted) setState(() => busy = false);
        }
      }());

  List<Widget> _securitySection() {
    final repo = widget.repository;
    final hasMaster = repo.masterPassword != null;
    return [
      SettingsGroup(
        key: _anchors.putIfAbsent('主密码', GlobalKey.new),
        title: '主密码',
        description: '本机数据始终加密保存；主密码用于应用锁定、敏感操作验证和加密同步。',
        children: [
          SettingsRow(
            label: hasMaster ? '已设置主密码' : '尚未设置主密码',
            control: OutlinedButton(
              onPressed: busy ? null : master,
              child: Text(hasMaster ? '更改主密码' : '设置主密码'),
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('会话锁定', GlobalKey.new),
        title: '会话锁定',
        description: hasMaster
            ? '手动锁定与空闲锁定使用主密码解锁。操作系统锁屏保护始终保留。'
            : '先设置主密码，才能使用应用手动锁定与空闲锁定。操作系统锁屏保护仍然有效。',
        children: [
          SettingsRow(
            label: '启动时验证主密码',
            description: '关闭时使用系统密钥库自动打开。',
            controlWidth: 64,
            control: Switch(
              value: repo.startupAuthentication,
              onChanged: busy || !hasMaster
                  ? null
                  : (value) async {
                      final password = await textDialog(
                        context,
                        '验证主密码以更改启动保护',
                        secret: true,
                      );
                      if (password == null || !mounted) return;
                      await _securityWrite(
                        () => repo.setStartupAuthentication(
                          value,
                          password,
                          authority,
                        ),
                        '未更改启动保护，请检查主密码或重新打开设置',
                      );
                    },
            ),
          ),
          SettingsRow(
            label: '空闲后自动锁定',
            control: DropdownButtonFormField<int>(
              key: ValueKey('auto-lock-${repo.autoLockMinutes}'),
              initialValue: repo.autoLockMinutes,
              isExpanded: true,
              items: [
                for (final m in [0, 5, 15, 30, 60])
                  DropdownMenuItem(
                    value: m,
                    child: Text(m == 0 ? '关闭' : '$m 分钟'),
                  ),
              ],
              onChanged: busy || !hasMaster
                  ? null
                  : (m) async {
                      if (m != null) {
                        await _securityWrite(
                          () => repo.update(
                            (draft) => draft.autoLockMinutes = m,
                            authority: authority,
                          ),
                          '自动锁定设置未保存',
                        );
                      }
                    },
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('敏感操作再认证', GlobalKey.new),
        title: '敏感操作再认证',
        description: '编辑已存凭据、显示敏感内容、查看本地日志、配置 MCP 权限。',
        children: [
          SettingsRow(
            label: '按类别要求验证',
            description: hasMaster ? '更改需要验证当前主密码。' : '先设置主密码。',
            control: OutlinedButton(
              onPressed: busy || !hasMaster
                  ? null
                  : () async {
                      await showDialog<void>(
                        context: context,
                        builder: (_) =>
                            SensitiveAuthenticationDialog(repository: repo),
                      );
                      if (mounted) {
                        setState(() {});
                        widget.onChanged();
                      }
                    },
              child: const Text('配置敏感操作'),
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('SSH 主机身份核验', GlobalKey.new),
        title: 'SSH 主机身份核验',
        children: [Text('首次连接需核对并保存主机密钥。密钥变更会阻断连接，重新确认并保存后才能再次连接。')],
      ),
    ];
  }
}

class _SizeControl extends StatelessWidget {
  const _SizeControl({
    required this.label,
    required this.valueKey,
    required this.decreaseKey,
    required this.increaseKey,
    required this.value,
    required this.minimum,
    required this.maximum,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String label;
  final Key valueKey;
  final Key decreaseKey;
  final Key increaseKey;
  final double value;
  final double minimum;
  final double maximum;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) => SettingsRow(
    label: label,
    controlWidth: 216,
    control: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: decreaseKey,
          tooltip: '减小$label',
          onPressed: value > minimum ? onDecrease : null,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 44,
          child: Text(
            value.toStringAsFixed(0),
            key: valueKey,
            textAlign: TextAlign.center,
          ),
        ),
        IconButton(
          key: increaseKey,
          tooltip: '增大$label',
          onPressed: value < maximum ? onIncrease : null,
          icon: const Icon(Icons.add),
        ),
        const Text('dp'),
      ],
    ),
  );
}
