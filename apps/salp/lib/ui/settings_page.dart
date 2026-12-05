import '../core/system_fonts.dart';
import 'background_settings.dart';
import 'font_picker.dart';

import 'dart:io';

import '../core/mcp.dart';
import 'mcp_dialog.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../core/appearance.dart';
import '../core/desktop_tray.dart';
import '../core/repository.dart';
import '../core/master_password.dart';
import '../core/startup_launch.dart';
import '../core/sync_service.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'highlight_dialog.dart';
import 'sensitive_authentication.dart';
import 'settings_components.dart';
import 'sync_dialog.dart';

enum SettingsSection { general, appearance, terminal, security, sync, mcp }

const _settingsCompactBreakpoint = 760.0;
const _settingsCategoryWidth = 184.0;
const _settingsContentWidth = 720.0;
const _settingsContentPadding = 16.0;
const _settingsContentInnerWidth =
    _settingsContentWidth - 2 * _settingsContentPadding;

extension on SettingsSection {
  String label(AppLocalizations l10n) => switch (this) {
    SettingsSection.general => l10n.themeSectionGeneral,
    SettingsSection.mcp => l10n.themeSectionMcp,
    SettingsSection.appearance => l10n.themeSectionAppearance,
    SettingsSection.terminal => l10n.themeSectionTerminal,
    SettingsSection.security => l10n.themeSectionSecurity,
    SettingsSection.sync => l10n.themeSectionSync,
  };

  String searchKeywords(AppLocalizations l10n) => switch (this) {
    SettingsSection.appearance => l10n.themeSearchAppearance,
    SettingsSection.terminal => l10n.themeSearchTerminal,
    SettingsSection.security => l10n.themeSearchSecurity,
    SettingsSection.sync => l10n.themeSearchSync,
    SettingsSection.mcp => l10n.themeSearchMcp,
    SettingsSection.general => l10n.themeSearchGeneral,
  };

  IconData get icon => switch (this) {
    SettingsSection.general => Icons.tune,
    SettingsSection.mcp => Icons.smart_toy_outlined,
    SettingsSection.appearance => Icons.palette_outlined,
    SettingsSection.terminal => Icons.terminal,
    SettingsSection.security => Icons.shield_outlined,
    SettingsSection.sync => Icons.sync,
  };
}

enum _SaveState { saved, saving, error }

enum _SettingsError {
  saveFailed,
  masterIncorrect,
  masterMismatch,
  masterSetupFailed,
  startupProtectionFailed,
  autoLockFailed,
  trayFailed,
  startupLaunchFailed,
  duplicateLaunchFailed;

  String message(AppLocalizations l10n) => switch (this) {
    _SettingsError.saveFailed => l10n.themeStatusSaveFailed,
    _SettingsError.masterIncorrect => l10n.themeMasterPasswordIncorrect,
    _SettingsError.masterMismatch => l10n.themeMasterPasswordMismatch,
    _SettingsError.masterSetupFailed => l10n.themeMasterPasswordSetupFailed,
    _SettingsError.startupProtectionFailed => l10n.themeStartupProtectionFailed,
    _SettingsError.autoLockFailed => l10n.themeAutoLockFailed,
    _SettingsError.trayFailed => l10n.themeTraySettingsFailed,
    _SettingsError.startupLaunchFailed => l10n.themeStartupSettingsFailed,
    _SettingsError.duplicateLaunchFailed =>
      l10n.themeDuplicateLaunchSettingsFailed,
  };
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.repository,
    required this.onClose,
    required this.onSectionChanged,
    required this.onChanged,
    this.initialSection = SettingsSection.appearance,
    this.initialDetail = false,
    this.mcpServer,
    this.mcpStartupMessage,
    this.onMcpStartupNoticeCleared,
    this.startupStore,
  });
  final McpServer? mcpServer;
  final String? mcpStartupMessage;
  final VoidCallback? onMcpStartupNoticeCleared;
  final VoidCallback onClose;
  final ValueChanged<SettingsSection> onSectionChanged;
  final VoidCallback onChanged;
  final SettingsSection initialSection;
  final bool initialDetail;
  final Repository repository;

  /// Test seam for the platform autostart file. Production uses the real
  /// shell:startup or XDG autostart location.
  final StartupEntryStore? startupStore;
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
  late final StartupLaunchService _startup;
  final _scroll = {
    for (final value in SettingsSection.values) value: ScrollController(),
  };
  final search = TextEditingController();
  final _anchors = <String, GlobalKey>{};
  bool backCategory() {
    if (MediaQuery.sizeOf(context).width >= _settingsCompactBreakpoint ||
        !_categoryDetail) {
      return false;
    }
    setState(() => _categoryDetail = false);
    return true;
  }

  void locate(SettingsSection value, String anchorId) {
    search.clear();
    selectSection(value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _anchors[anchorId]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 200),
        );
      }
    });
  }

  bool _categoryDetail = false;
  bool _languageMenuOpen = false;
  final _mcpKey = GlobalKey();
  bool busy = false;
  _SettingsError? _error;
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
    _categoryDetail = widget.initialDetail;
    _syncVisited = section == SettingsSection.sync;
    _appearance = widget.repository.appearance.value;
    _startup = StartupLaunchService(
      widget.repository,
      store: widget.startupStore,
    );
    uiFont.text = _appearance.uiFontFamily ?? '';
    terminalFont.text = _appearance.terminalFontFamily ?? '';
    uiFont.addListener(_draftChanged);
    terminalFont.addListener(_draftChanged);
  }

  @override
  void didUpdateWidget(SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSection != oldWidget.initialSection &&
        section != widget.initialSection) {
      _categoryDetail = true;
      section = widget.initialSection;
      if (section == SettingsSection.sync) _syncVisited = true;
    } else if (widget.initialDetail != oldWidget.initialDetail) {
      _categoryDetail = widget.initialDetail;
      if (widget.initialDetail) section = widget.initialSection;
    }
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
    final l10n = context.l10n;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.themeFontDraftTitle),
        content: Text(l10n.themeFontDraftMessage),
        actions: [
          TextButton(
            key: const Key('font-draft-continue'),
            onPressed: () => Navigator.pop(context, 'continue'),
            child: Text(l10n.themeContinueEditing),
          ),
          TextButton(
            key: const Key('font-draft-discard'),
            onPressed: () => Navigator.pop(context, 'discard'),
            child: Text(l10n.themeDiscardDraft),
          ),
          FilledButton(
            key: const Key('font-draft-save-close'),
            onPressed: () => Navigator.pop(context, 'save'),
            child: Text(l10n.themeSaveAndClose),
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
      _languageMenuOpen = false;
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
      _error = null;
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
        _error = _SettingsError.saveFailed;
      });
      return false;
    }
  }

  void _selectPreset(AppearancePreset preset) {
    if (_appearance.preset == preset) return;
    unawaited(_saveAppearance(_appearance.copyWith(preset: preset)));
  }

  void _setLanguage(String language) {
    if (_appearance.language == language) return;
    unawaited(_saveAppearance(_appearance.copyWith(language: language)));
  }

  String _languageLabel(AppLocalizations l10n, AppLanguage language) =>
      switch (language) {
        AppLanguage.system => l10n.themeLanguageSystem,
        AppLanguage.zh => l10n.themeLanguageChinese,
        AppLanguage.en => l10n.themeLanguageEnglish,
      };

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
    unawaited(_saveAppearance(_appearance.copyWith(showStatusBarHints: value)));
  }

  Future<void> _resetAppearance() async {
    final l10n = context.l10n;
    final confirmed = await confirmDialog(
      context,
      l10n.themeResetAppearanceTitle,
      l10n.themeResetAppearanceMessage,
    );
    if (!confirmed || !mounted) return;
    uiFont.clear();
    terminalFont.clear();
    await _saveAppearance(
      AppearanceSettings(
        language: _appearance.language,
        showStatusBarHints: _appearance.showStatusBarHints,
      ),
      submitUiFont: true,
      submitTerminalFont: true,
    );
  }

  String? get _fallbackNote {
    final l10n = context.l10n;
    final notes = <String>[];
    if (section == SettingsSection.appearance &&
        _appearance.uiFontFamily != null &&
        !SystemFontService.instance.isLoaded(_appearance.uiFontFamily!)) {
      notes.add(l10n.themeUiFontFallback(_appearance.uiFontFamily!));
    }
    if (section == SettingsSection.terminal &&
        _appearance.terminalFontFamily != null &&
        !SystemFontService.instance.isLoaded(_appearance.terminalFontFamily!)) {
      notes.add(
        l10n.themeTerminalFontFallback(_appearance.terminalFontFamily!),
      );
    }
    return notes.isEmpty ? null : notes.join('\n');
  }

  Future<void> master() async {
    final l10n = context.l10n;
    final repo = widget.repository;
    final openedAt = authority;
    String? old;
    if (repo.masterPassword != null) {
      old = await textDialog(
        context,
        l10n.themeVerifyMasterPassword,
        secret: true,
      );
      if (old == null) return;
      if (!await MasterPassword.verify(old, repo.masterPassword!)) {
        if (mounted) setState(() => _error = _SettingsError.masterIncorrect);
        return;
      }
    }
    if (!mounted) return;
    final password = await textDialog(
      context,
      l10n.themeSetMasterPasswordPrompt,
      secret: true,
    );
    if (password == null || !mounted) return;
    final confirmation = await textDialog(
      context,
      l10n.themeConfirmMasterPassword,
      secret: true,
    );
    if (confirmation != password) {
      if (mounted) setState(() => _error = _SettingsError.masterMismatch);
      return;
    }
    await _securityWrite(() async {
      repo.checkAuthority(openedAt);
      await changeMasterPassword(repo, old, password);
    }, _SettingsError.masterSetupFailed);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < _settingsCompactBreakpoint;
      final l10n = context.l10n;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final touch = theme.materialTapTargetSize == MaterialTapTargetSize.padded;
      final minimum = touch
          ? SalpTokens.controlTouch
          : SalpTokens.controlDesktop;
      final target = WidgetStatePropertyAll(Size(0, minimum));
      final syncState = _syncKey.currentState;
      final status = section == SettingsSection.sync
          ? (syncState?.busy == true
                ? l10n.themeStatusSaving
                : syncState?.hasDraft == true
                ? l10n.themeStatusDirty
                : l10n.themeStatusSyncLocal)
          : _error != null || _saveState == _SaveState.error
          ? (_error?.message(l10n) ?? l10n.themeStatusSaveFailed)
          : _saveState == _SaveState.saving || busy
          ? l10n.themeStatusSaving
          : _dirtyFonts
          ? l10n.themeStatusDirty
          : l10n.themeStatusSaved;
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
                padding: EdgeInsets.only(
                  left: compact ? 16 : 20,
                  right: 4,
                  top: 12,
                  bottom: 12,
                ),
                child: Row(
                  children: [
                    // Compact panels cannot rely on the horizontally
                    // scrollable settings tab X, so the panel owns a close
                    // entry that sits left of the title. Wide keeps the tab X.
                    if (compact)
                      IconButton(
                        key: const Key('settings-close'),
                        tooltip: l10n.workspaceCloseSettings,
                        icon: const Icon(Icons.close),
                        onPressed: widget.onClose,
                      ),
                    if (compact && _categoryDetail) ...[
                      IconButton(
                        tooltip: l10n.themeBackToCategories,
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () =>
                            setState(() => _categoryDetail = false),
                      ),
                      const SizedBox(width: 4),
                    ],
                    if (compact)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: Text(
                          _categoryDetail
                              ? section.label(l10n)
                              : l10n.themeSettingsTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      )
                    else
                      Text(
                        l10n.themeSettingsTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: compact ? 280 : 320,
                          child: TextField(
                            key: const Key('settings-search'),
                            controller: search,
                            decoration: InputDecoration(
                              hintText: l10n.themeSearchHint,
                              prefixIcon: const Icon(Icons.search),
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
                        (v) => v
                            .searchKeywords(l10n)
                            .toLowerCase()
                            .contains(search.text.trim().toLowerCase()),
                      ))
                        ListTile(
                          key: Key('settings-result-${value.name}'),
                          leading: Icon(value.icon),
                          title: Text(value.label(l10n)),
                          subtitle: Text(value.searchKeywords(l10n)),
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
                            width: _settingsCategoryWidth,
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
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 16 : 20,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          status,
                          key: const Key('settings-save-status'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color:
                                    _error != null ||
                                        _saveState == _SaveState.error
                                    ? colors.error
                                    : colors.onSurfaceVariant,
                              ),
                        ),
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
    final l10n = context.l10n;
    if (compact) {
      return DropdownButtonFormField<SettingsSection>(
        key: ValueKey('settings-category-${section.name}'),
        initialValue: section,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.themeSettingsCategory),
        items: [
          for (final value in SettingsSection.values)
            DropdownMenuItem(
              value: value,
              child: Text(
                value.label(l10n),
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
            title: Text(value.label(l10n)),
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
      if (widget.mcpServer != null && !Platform.isAndroid)
        Offstage(
          offstage: section != SettingsSection.mcp,
          child: ExcludeFocus(
            excluding: section != SettingsSection.mcp,
            child: McpDialog(
              key: _mcpKey,
              repository: widget.repository,
              server: widget.mcpServer!,
              embedded: true,
              active: section == SettingsSection.mcp,
              startupMessage: widget.mcpStartupMessage,
              onStartupNoticeCleared: widget.onMcpStartupNoticeCleared,
              onClose: () => selectSection(SettingsSection.appearance),
            ),
          ),
        ),
      if (section == SettingsSection.mcp && Platform.isAndroid)
        Center(child: Text(context.l10n.themeMcpUnavailableAndroid)),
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
    padding: const EdgeInsets.symmetric(
      horizontal: _settingsContentPadding,
      vertical: 16,
    ),
    child: LayoutBuilder(
      builder: (context, _) {
        return Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: _settingsContentInnerWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...switch (section) {
                  SettingsSection.general => _general(),
                  SettingsSection.appearance => _appearanceSection(),
                  SettingsSection.terminal => _terminalSection(),
                  SettingsSection.security => _securitySection(),
                  SettingsSection.sync ||
                  SettingsSection.mcp => const <Widget>[],
                },
              ],
            ),
          ),
        );
      },
    ),
  );

  List<Widget> _general() {
    final l10n = context.l10n;
    return [
      if (launchOnStartupSupported(isAndroid: Platform.isAndroid))
        SettingsGroup(
          key: _anchors.putIfAbsent('general.startup', GlobalKey.new),
          title: l10n.themeStartupTitle,
          description: l10n.themeStartupDescription,
          children: [
            SettingsRow(
              label: l10n.themeLaunchOnStartup,
              description: widget.repository.launchOnStartup
                  ? l10n.themeLaunchOnStartupOn
                  : l10n.themeLaunchOnStartupOff,
              controlWidth: 64,
              control: Switch(
                key: const Key('settings-launch-on-startup'),
                value: widget.repository.launchOnStartup,
                onChanged: busy ? null : _setLaunchOnStartup,
              ),
            ),
            SettingsRow(
              label: l10n.themeSilentStartup,
              description: !widget.repository.launchOnStartup
                  ? l10n.themeSilentStartupRequires
                  : widget.repository.silentStartup
                  ? l10n.themeSilentStartupOn
                  : l10n.themeSilentStartupOff,
              controlWidth: 64,
              control: Switch(
                key: const Key('settings-silent-startup'),
                value:
                    widget.repository.launchOnStartup &&
                    widget.repository.silentStartup,
                onChanged: busy || !widget.repository.launchOnStartup
                    ? null
                    : _setSilentStartup,
              ),
            ),
          ],
        ),
      if (closeToTraySupported(isAndroid: Platform.isAndroid))
        SettingsGroup(
          key: _anchors.putIfAbsent('general.window', GlobalKey.new),
          title: l10n.themeCloseWindowTitle,
          description: l10n.themeCloseWindowDescription,
          children: [
            SettingsRow(
              label: l10n.themeKeepInTray,
              description: widget.repository.closeToTray
                  ? l10n.themeKeepInTrayOn
                  : l10n.themeKeepInTrayOff,
              controlWidth: 64,
              control: Switch(
                key: const Key('settings-close-to-tray'),
                value: widget.repository.closeToTray,
                onChanged: busy ? null : _setCloseToTray,
              ),
            ),
          ],
        ),
      if (closeToTraySupported(isAndroid: Platform.isAndroid))
        SettingsGroup(
          key: _anchors.putIfAbsent('general.duplicateLaunch', GlobalKey.new),
          title: l10n.themeDuplicateLaunchTitle,
          description: l10n.themeDuplicateLaunchDescription,
          children: [
            SettingsRow(
              label: l10n.themeDuplicateLaunchRemember,
              description: widget.repository.duplicateLaunchRemember
                  ? l10n.themeDuplicateLaunchRememberOn
                  : l10n.themeDuplicateLaunchRememberOff,
              controlWidth: 64,
              control: Switch(
                key: const Key('settings-duplicate-launch-remember'),
                value: widget.repository.duplicateLaunchRemember,
                onChanged: busy ? null : _setDuplicateLaunchRemember,
              ),
            ),
          ],
        ),
      SettingsGroup(
        key: _anchors.putIfAbsent('general.about', GlobalKey.new),
        title: l10n.themeAboutTitle,
        description: l10n.themeAboutDescription,
        children: [
          SettingsRow(label: l10n.themeVersion, control: const Text('0.1.0')),
          SettingsRow(
            label: l10n.themeOpenSourceLicense,
            description: 'GPL-3.0-or-later',
            control: OutlinedButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'salp',
                applicationVersion: '0.1.0',
              ),
              child: Text(l10n.themeThirdPartyLicenses),
            ),
          ),
        ],
      ),
    ];
  }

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
    final l10n = context.l10n;
    final prefix = terminal ? 'terminal' : 'ui';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: Key('$prefix-font-family'),
          controller: terminal ? terminalFont : uiFont,
          onTap: () => _pickFont(terminal),
          decoration: InputDecoration(
            labelText: terminal
                ? l10n.themeMonospaceFontName
                : l10n.themeUiFontName,
            hintText: l10n.themeFontHint,
            suffixIcon: IconButton(
              key: Key('$prefix-font-select'),
              tooltip: l10n.themeChooseSystemFont,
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
            child: Text(l10n.themeSaveFont),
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

  List<Widget> _appearanceSection() {
    final l10n = context.l10n;
    const presetWidth = 144.0;
    final left = <Widget>[
      SettingsGroup(
        key: _anchors.putIfAbsent('appearance.presets', GlobalKey.new),
        title: l10n.themeColorPresets,
        description: l10n.themeColorPresetsDescription,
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
                    width: presetWidth,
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Container(
                                      height: 6,
                                      color: SalpPalette.forPreset(preset)
                                          .accent,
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
                          AppearancePreset.graphiteTeal =>
                            l10n.themePresetGraphiteTeal,
                          AppearancePreset.termiusBlueGray =>
                            l10n.themePresetTermiusBlueGray,
                          AppearancePreset.nocturneAmber =>
                            l10n.themePresetNocturneAmber,
                          AppearancePreset.slateAzure =>
                            l10n.themePresetSlateAzure,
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
        key: _anchors.putIfAbsent('appearance.text', GlobalKey.new),
        title: l10n.themeInterfaceText,
        children: [
          SettingsRow(
            label: l10n.themeInterfaceFont,
            description: l10n.themeInterfaceFontDescription,
            control: _fontField(terminal: false),
          ),
          _SizeControl(
            label: l10n.themeInterfaceFontSize,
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
            l10n.themeUiFontPreview,
            key: const Key('ui-font-preview'),
            style: TextStyle(
              fontFamily: _appearance.uiFontFamily,
              fontSize: _appearance.uiFontSize,
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('appearance.statusBar', GlobalKey.new),
        title: l10n.themeStatusBar,
        description: l10n.themeStatusBarDescription,
        children: [
          SettingsRow(
            label: l10n.themeShowStatusBarHints,
            description: l10n.themeShowStatusBarHintsDescription,
            controlWidth: 64,
            control: Switch(
              key: const Key('status-bar-hints'),
              value: _appearance.showStatusBarHints,
              onChanged: busy ? null : _setStatusBarHints,
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('appearance.language', GlobalKey.new),
        title: l10n.themeLanguageTitle,
        description: l10n.themeLanguageDescription,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton(
                key: const Key('settings-language'),
                onPressed: busy
                    ? null
                    : () => setState(
                        () => _languageMenuOpen = !_languageMenuOpen,
                      ),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _languageLabel(
                            l10n,
                            AppLanguage.fromId(_appearance.language),
                          ),
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
              if (_languageMenuOpen)
                Material(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  elevation: 2,
                  borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final language in AppLanguage.values)
                        InkWell(
                          key: ValueKey('settings-language-${language.id}'),
                          onTap: busy
                              ? null
                              : () {
                                  setState(() => _languageMenuOpen = false);
                                  _setLanguage(language.id);
                                },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(_languageLabel(l10n, language)),
                                ),
                                if (language.id == _appearance.language)
                                  const Icon(Icons.check),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const Key('appearance-reset'),
          onPressed: _resetAppearance,
          icon: const Icon(Icons.restart_alt),
          label: Text(l10n.themeResetAppearanceButton),
        ),
      ),
    ];
    final right = <Widget>[
      BackgroundSettingsPanel(
        key: const Key('background-settings'),
        repository: widget.repository,
      ),
    ];
    return [...left, ...right];
  }

  List<Widget> _terminalSection() {
    final l10n = context.l10n;
    return [
      SettingsGroup(
        key: _anchors.putIfAbsent('terminal.text', GlobalKey.new),
        title: l10n.themeTerminalText,
        description: l10n.themeTerminalTextDescription,
        children: [
          SettingsRow(
            label: l10n.themeTerminalFont,
            description: l10n.themeTerminalFontDescription,
            control: _fontField(terminal: true),
          ),
          _SizeControl(
            label: l10n.themeTerminalFontSize,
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
        key: _anchors.putIfAbsent('terminal.highlight', GlobalKey.new),
        title: l10n.themeOutputHighlighting,
        children: [
          SettingsRow(
            label: l10n.themeTerminalRuleHighlighting,
            description: l10n.themeTerminalRuleHighlightingDescription,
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
              child: Text(l10n.themeEditHighlightRules),
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('terminal.shortcuts', GlobalKey.new),
        title: l10n.themeCommonShortcuts,
        description: l10n.themeCommonShortcutsDescription,
        children: [
          SettingsRow(
            label: l10n.themeShortcutQuickSwitch,
            control: const Text('Ctrl + Shift + K'),
          ),
          SettingsRow(
            label: l10n.themeShortcutFindTerminal,
            control: const Text('Ctrl + Shift + F'),
          ),
          SettingsRow(
            label: l10n.themeShortcutPreviousNextTab,
            control: const Text('Ctrl + PageUp / PageDown'),
          ),
          SettingsRow(
            label: l10n.themeShortcutPreviousNextMatch,
            control: const Text('Shift + Enter / Enter'),
          ),
          SettingsRow(
            label: l10n.themeShortcutCloseFind,
            control: const Text('Esc'),
          ),
        ],
      ),
    ];
  }

  Future<void> _setCloseToTray(bool value) async {
    await _securityWrite(
      () => widget.repository.update(
        (draft) => draft.closeToTray = value,
        authority: authority,
      ),
      _SettingsError.trayFailed,
    );
  }

  Future<void> _setLaunchOnStartup(bool value) async {
    await _securityWrite(
      () => _startup.setLaunchOnStartup(value, authority: authority),
      _SettingsError.startupLaunchFailed,
    );
  }

  Future<void> _setSilentStartup(bool value) async {
    await _securityWrite(
      () => _startup.setSilentStartup(value, authority: authority),
      _SettingsError.startupLaunchFailed,
    );
  }

  Future<void> _setDuplicateLaunchRemember(bool value) async {
    await _securityWrite(
      () => widget.repository.update((draft) {
        draft.duplicateLaunchRemember = value;
        if (!value) draft.duplicateLaunchChoice = null;
      }, authority: authority),
      _SettingsError.duplicateLaunchFailed,
    );
  }

  Future<bool> _securityWrite(
    Future<void> Function() action,
    _SettingsError failure,
  ) => _track(() async {
    setState(() {
      busy = true;
      _error = null;
    });
    try {
      widget.repository.checkAuthority(authority);
      await action();
      if (!mounted) return false;
      setState(() {
        _error = null;
      });
      widget.onChanged();
      return true;
    } catch (_) {
      if (mounted) setState(() => _error = failure);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }());

  List<Widget> _securitySection() {
    final l10n = context.l10n;
    final repo = widget.repository;
    final hasMaster = repo.masterPassword != null;
    return [
      SettingsGroup(
        key: _anchors.putIfAbsent('security.masterPassword', GlobalKey.new),
        title: l10n.themeMasterPassword,
        description: l10n.themeMasterPasswordDescription,
        children: [
          SettingsRow(
            label: hasMaster
                ? l10n.themeMasterPasswordIsSet
                : l10n.themeMasterPasswordNotSet,
            control: OutlinedButton(
              onPressed: busy ? null : master,
              child: Text(
                hasMaster
                    ? l10n.themeChangeMasterPassword
                    : l10n.themeSetMasterPassword,
              ),
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('security.lock', GlobalKey.new),
        title: l10n.themeSessionLock,
        description: hasMaster
            ? l10n.themeSessionLockWithMaster
            : l10n.themeSessionLockWithoutMaster,
        children: [
          SettingsRow(
            label: l10n.themeVerifyMasterAtStartup,
            description: l10n.themeVerifyMasterAtStartupDescription,
            controlWidth: 64,
            control: Switch(
              value: repo.startupAuthentication,
              onChanged: busy || !hasMaster
                  ? null
                  : (value) async {
                      final password = await textDialog(
                        context,
                        l10n.themeVerifyMasterPasswordToChangeStartup,
                        secret: true,
                      );
                      if (password == null || !mounted) return;
                      await _securityWrite(
                        () => repo.setStartupAuthentication(
                          value,
                          password,
                          authority,
                        ),
                        _SettingsError.startupProtectionFailed,
                      );
                    },
            ),
          ),
          SettingsRow(
            label: l10n.themeAutoLockAfterIdle,
            control: DropdownButtonFormField<int>(
              key: ValueKey('auto-lock-${repo.autoLockMinutes}'),
              initialValue: repo.autoLockMinutes,
              isExpanded: true,
              items: [
                for (final m in [0, 5, 15, 30, 60])
                  DropdownMenuItem(
                    value: m,
                    child: Text(
                      m == 0
                          ? l10n.themeAutoLockOff
                          : l10n.themeAutoLockMinutes(m),
                    ),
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
                          _SettingsError.autoLockFailed,
                        );
                      }
                    },
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('security.sensitive', GlobalKey.new),
        title: l10n.themeSensitiveReauth,
        description: l10n.themeSensitiveReauthDescription,
        children: [
          SettingsRow(
            label: l10n.themeVerifyByCategory,
            description: hasMaster
                ? l10n.themeVerifyByCategoryWithMaster
                : l10n.themeVerifyByCategoryWithoutMaster,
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
              child: Text(l10n.themeConfigureSensitiveActions),
            ),
          ),
        ],
      ),
      SettingsGroup(
        key: _anchors.putIfAbsent('security.hostKeys', GlobalKey.new),
        title: l10n.themeHostKeyVerification,
        children: [Text(l10n.themeHostKeyVerificationDescription)],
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
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SettingsRow(
      label: label,
      controlWidth: 216,
      control: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: decreaseKey,
            tooltip: l10n.themeDecreaseSize(label),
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
            tooltip: l10n.themeIncreaseSize(label),
            onPressed: value < maximum ? onIncrease : null,
            icon: const Icon(Icons.add),
          ),
          const Text('dp'),
        ],
      ),
    );
  }
}
