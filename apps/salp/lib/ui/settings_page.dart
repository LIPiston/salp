import 'package:flutter/services.dart';

import 'shortcut_dispatch.dart';
import '../core/system_fonts.dart';
import '../core/shortcut_bindings.dart';
import 'background_settings.dart';
import 'font_picker.dart';

import 'dart:io';
import 'dart:convert';

import '../core/mcp.dart';
import 'mcp_dialog.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../core/appearance.dart';
import '../core/custom_theme.dart';
import '../core/desktop_tray.dart';
import '../core/repository.dart';
import '../core/bounded_read.dart';
import '../core/platform_files.dart';
import '../core/shell_history.dart';
import '../core/master_password.dart';
import '../core/startup_launch.dart';
import '../core/sync_service.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';
import 'dialogs.dart';
import 'highlight_dialog.dart';
import 'sensitive_authentication.dart';
import 'settings_components.dart';
import 'shortcut_catalog.dart';
import 'sync_dialog.dart';

enum SettingsSection {
  general,
  appearance,
  terminal,
  shortcuts,
  security,
  sync,
  mcp,
}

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
    SettingsSection.shortcuts => l10n.themeSectionShortcuts,
    SettingsSection.security => l10n.themeSectionSecurity,
    SettingsSection.sync => l10n.themeSectionSync,
  };

  String searchKeywords(AppLocalizations l10n) => switch (this) {
    SettingsSection.appearance => l10n.themeSearchAppearance,
    SettingsSection.terminal => l10n.themeSearchTerminal,
    SettingsSection.shortcuts => l10n.themeSearchShortcuts,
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
    SettingsSection.shortcuts => Icons.keyboard_outlined,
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
  final shortcutSearch = TextEditingController();
  ShortcutPlatformFilter _shortcutPlatform = ShortcutPlatformFilter.all;
  ShortcutScopeFilter _shortcutScope = ShortcutScopeFilter.all;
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
    shortcutSearch.addListener(_draftChanged);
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
    shortcutSearch.dispose();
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
    if (_appearance.preset == preset && _appearance.customTheme == null) return;
    unawaited(
      _saveAppearance(
        _appearance.copyWith(preset: preset, clearCustomTheme: true),
      ),
    );
  }

  bool _themeFileBusy = false;

  Future<void> _importTheme() async {
    setState(() => _themeFileBusy = true);
    try {
      widget.repository.checkAuthority(authority);
      final file = await PlatformFiles.pickFile();
      if (file == null || !mounted) return;
      final bytes = await readBounded(
        file.readAsByteStream(),
        maxBytes: 32 * 1024,
        authorize: () => widget.repository.checkAuthority(authority),
      );
      if (!mounted) return;
      final data = jsonDecode(utf8.decode(bytes));
      // Accept the earlier preset-only export without silently mapping typos
      // or a malformed custom palette to the legacy default.
      if (data is Map &&
          data['format'] == 'salp-theme-v1' &&
          data.keys.every((key) => key == 'format' || key == 'preset') &&
          AppearancePreset.values.any(
            (preset) => preset.id == data['preset'],
          )) {
        await _saveAppearance(
          _appearance.copyWith(
            preset: AppearancePreset.fromId(data['preset']),
            clearCustomTheme: true,
          ),
        );
      } else {
        final custom = CustomTheme.fromJson(data);
        await _saveAppearance(_appearance.copyWith(customTheme: custom));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.themeImportFailed)));
      }
    } finally {
      if (mounted) setState(() => _themeFileBusy = false);
    }
  }

  Future<void> _exportTheme() async {
    setState(() => _themeFileBusy = true);
    try {
      widget.repository.checkAuthority(authority);
      final bytes = Uint8List.fromList(
        utf8.encode(
          const JsonEncoder.withIndent('  ')
              .convert(SalpPalette.exportTheme(_appearance).toJson()),
        ),
      );
      await PlatformFiles.saveFile(
        fileName: 'salp-theme.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.themeExportFailed)));
      }
    } finally {
      if (mounted) setState(() => _themeFileBusy = false);
    }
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

  void _setTerminalPreference(AppearanceSettings next) {
    if (next == _appearance) return;
    unawaited(_saveAppearance(next));
  }

  Future<void> _importShellHistory() async {
    final epoch = authority;
    final l10n = context.l10n;
    try {
      widget.repository.checkAuthority(epoch);
      final file = await PlatformFiles.pickFile();
      if (file == null || !mounted) return;
      final bytes = await readBounded(
        file.readAsByteStream(),
        maxBytes: 2 * 1024 * 1024,
        authorize: () {
          if (!mounted) throw StateError('Settings closed');
          widget.repository.checkAuthority(epoch);
        },
      );
      final imported = ShellHistory.parse(utf8.decode(bytes));
      if (imported.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.themeImportShellHistoryEmpty)),
        );
        return;
      }
      final merged = ShellHistory.merge(_appearance.shellHistory, imported);
      final saved = await _saveAppearance(
        _appearance.copyWith(
          importShellHistory: true,
          autocompleteMode:
              _appearance.autocompleteMode == TerminalAutocomplete.disabled
              ? TerminalAutocomplete.shellHistory
              : _appearance.autocompleteMode,
          shellHistory: merged,
        ),
      );
      if (saved && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.themeImportShellHistoryDone)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.themeImportShellHistoryFailed)),
        );
      }
    }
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
              borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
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
                  SettingsSection.shortcuts => _shortcutsSection(),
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
    final brightness = Theme.of(context).brightness;
    const presetWidth = 144.0;
    final left = <Widget>[
      SettingsGroup(
        key: _anchors.putIfAbsent('appearance.presets', GlobalKey.new),
        title: l10n.themeColorPresets,
        description: l10n.themeColorPresetsDescription,
        children: [
          SettingsRow(
            label: l10n.themeMode,
            description: l10n.themeModeDescription,
            control: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mode in AppearanceThemeMode.values)
                  ChoiceChip(
                    key: Key('theme-mode-${mode.name}'),
                    label: Text(switch (mode) {
                      AppearanceThemeMode.light => l10n.themeModeLight,
                      AppearanceThemeMode.dark => l10n.themeModeDark,
                      AppearanceThemeMode.system => l10n.themeModeSystem,
                    }),
                    selected: _appearance.themeMode == mode,
                    onSelected: busy
                        ? null
                        : (_) => unawaited(
                            _saveAppearance(
                              _appearance.copyWith(themeMode: mode),
                            ),
                          ),
                  ),
              ],
            ),
          ),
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
                            color: SalpPalette.forPreset(
                              preset,
                              brightness: brightness,
                            ).background,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            children: [
                              Container(
                                width: 20,
                                decoration: BoxDecoration(
                                  color: SalpPalette.forPreset(
                                    preset,
                                    brightness: brightness,
                                  ).surfaceRaised,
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
                                      color: SalpPalette.forPreset(
                                        preset,
                                        brightness: brightness,
                                      ).accent,
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      height: 6,
                                      color: SalpPalette.forPreset(
                                        preset,
                                        brightness: brightness,
                                      ).surfaceHigh,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(switch (preset) {
                          AppearancePreset.carbonOrange =>
                            l10n.themePresetCarbonOrange,
                          AppearancePreset.graphiteTeal =>
                            l10n.themePresetGraphiteTeal,
                          AppearancePreset.termiusBlueGray =>
                            l10n.themePresetTermiusBlueGray,
                          AppearancePreset.nocturneAmber =>
                            l10n.themePresetNocturneAmber,
                          AppearancePreset.slateAzure =>
                            l10n.themePresetSlateAzure,
                          AppearancePreset.dracula => l10n.themePresetDracula,
                          AppearancePreset.nord => l10n.themePresetNord,
                          AppearancePreset.catppuccin =>
                            l10n.themePresetCatppuccin,
                          AppearancePreset.tokyoNight =>
                            l10n.themePresetTokyoNight,
                          AppearancePreset.gruvbox => l10n.themePresetGruvbox,
                        }),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                  selected:
                      _appearance.customTheme == null &&
                      _appearance.preset == preset,
                  onSelected: busy || _themeFileBusy
                      ? null
                      : (_) => _selectPreset(preset),
                ),
            ],
          ),
          if (_appearance.customTheme case final custom?)
            Text(
              l10n.themeCustomActive(custom.name),
              key: const Key('theme-custom-active'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                key: const Key('theme-import'),
                onPressed: busy || _themeFileBusy ? null : _importTheme,
                child: Text(l10n.themeImport),
              ),
              OutlinedButton(
                key: const Key('theme-export'),
                onPressed: busy || _themeFileBusy ? null : _exportTheme,
                child: Text(l10n.themeExport),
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
                  elevation: 0,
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
              borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
              child: ExcludeFocus(
                child: TerminalView(
                  preview,
                  key: const Key('terminal-font-preview'),
                  readOnly: true,
                  textStyle: salpTerminalStyle(_appearance),
                  theme: salpTerminalTheme(
                    _appearance,
                    brightness: Theme.of(context).brightness,
                  ),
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
        key: _anchors.putIfAbsent('terminal.settings', GlobalKey.new),
        title: l10n.themeTerminalSettings,
        description: l10n.themeTerminalSettingsDescription,
        children: [
          SettingsRow(
            label: l10n.themeAutocomplete,
            description: l10n.themeAutocompleteDescription,
            control: DropdownButtonFormField<TerminalAutocomplete>(
              key: Key(
                'terminal-autocomplete-${_appearance.autocompleteMode.name}',
              ),
              initialValue: _appearance.autocompleteMode,
              isExpanded: true,
              items: [
                DropdownMenuItem(
                  value: TerminalAutocomplete.disabled,
                  child: Text(l10n.themeAutocompleteDisabled),
                ),
                DropdownMenuItem(
                  value: TerminalAutocomplete.shellHistory,
                  child: Text(l10n.themeAutocompleteShellHistory),
                ),
              ],
              onChanged: busy || !_appearance.importShellHistory
                  ? null
                  : (value) {
                      if (value != null) {
                        _setTerminalPreference(
                          _appearance.copyWith(autocompleteMode: value),
                        );
                      }
                    },
            ),
          ),
          SettingsRow(
            label: l10n.themeAutoreconnect,
            description: l10n.themeAutoreconnectDescription,
            controlWidth: 64,
            control: Switch(
              key: const Key('terminal-autoreconnect'),
              value: _appearance.autoReconnect,
              onChanged: busy
                  ? null
                  : (value) => _setTerminalPreference(
                      _appearance.copyWith(autoReconnect: value),
                    ),
            ),
          ),
          SettingsRow(
            label: l10n.themeImportShellHistory,
            description: l10n.themeImportShellHistoryDescription,
            controlWidth: 64,
            control: Switch(
              key: const Key('terminal-import-history'),
              value: _appearance.importShellHistory,
              onChanged: busy
                  ? null
                  : (value) => _setTerminalPreference(
                      _appearance.copyWith(importShellHistory: value),
                    ),
            ),
          ),
          if (_appearance.importShellHistory)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('terminal-import-history-button'),
                onPressed: busy ? null : _importShellHistory,
                icon: const Icon(Icons.file_open_outlined),
                label: Text(l10n.themeImportShellHistoryButton),
              ),
            ),
          SettingsRow(
            label: l10n.themeCopyOnSelect,
            description: l10n.themeCopyOnSelectDescription,
            controlWidth: 64,
            control: Switch(
              key: const Key('terminal-copy-on-select'),
              value: _appearance.copyOnSelect,
              onChanged: busy
                  ? null
                  : (value) => _setTerminalPreference(
                      _appearance.copyWith(copyOnSelect: value),
                    ),
            ),
          ),
          SettingsRow(
            label: l10n.themeRightClickPaste,
            description: l10n.themeRightClickPasteDescription,
            controlWidth: 64,
            control: Switch(
              key: const Key('terminal-right-click-paste'),
              value: _appearance.rightClickPaste,
              onChanged: busy
                  ? null
                  : (value) => _setTerminalPreference(
                      _appearance.copyWith(rightClickPaste: value),
                    ),
            ),
          ),
          SettingsRow(
            label: l10n.themeBellSound,
            description: l10n.themeBellSoundDescription,
            controlWidth: 64,
            control: Switch(
              key: const Key('terminal-bell-sound'),
              value: _appearance.bellSound,
              onChanged: busy
                  ? null
                  : (value) => _setTerminalPreference(
                      _appearance.copyWith(bellSound: value),
                    ),
            ),
          ),
          SettingsRow(
            label: l10n.themeBrightBold,
            description: l10n.themeBrightBoldDescription,
            controlWidth: 64,
            control: Switch(
              key: const Key('terminal-bright-bold'),
              value: _appearance.brightBold,
              onChanged: busy
                  ? null
                  : (value) => _setTerminalPreference(
                      _appearance.copyWith(brightBold: value),
                    ),
            ),
          ),
          SettingsRow(
            label: l10n.themeTerminalEmulation,
            description: l10n.themeTerminalEmulationDescription,
            control: DropdownButtonFormField<String>(
              key: Key('terminal-emulation-${_appearance.terminalEmulation}'),
              initialValue: _appearance.terminalEmulation,
              isExpanded: true,
              items: [
                for (final type in supportedTerminalEmulations)
                  DropdownMenuItem(value: type, child: Text(type)),
              ],
              onChanged: busy
                  ? null
                  : (value) {
                      if (value != null) {
                        _setTerminalPreference(
                          _appearance.copyWith(terminalEmulation: value),
                        );
                      }
                    },
            ),
          ),
          if (_appearance.shellHistory.isNotEmpty)
            Text(
              '${_appearance.shellHistory.length} · ${l10n.themeAutocompleteShellHistory}',
              key: const Key('terminal-history-count'),
              style: Theme.of(context).textTheme.bodySmall,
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

  String _shortcutPlatformLabel(
    AppLocalizations l10n,
    ShortcutPlatformFilter value,
  ) => switch (value) {
    ShortcutPlatformFilter.all => l10n.themeShortcutPlatformAll,
    ShortcutPlatformFilter.pc => l10n.themeShortcutPlatformPc,
    ShortcutPlatformFilter.apple => l10n.themeShortcutPlatformApple,
  };

  String _shortcutScopeLabel(
    AppLocalizations l10n,
    ShortcutScopeFilter value,
  ) => switch (value) {
    ShortcutScopeFilter.all => l10n.themeShortcutScopeAll,
    ShortcutScopeFilter.workspace => l10n.themeShortcutScopeWorkspace,
    ShortcutScopeFilter.terminal => l10n.themeShortcutScopeTerminal,
    ShortcutScopeFilter.files => l10n.themeShortcutScopeFiles,
    ShortcutScopeFilter.library => l10n.themeShortcutScopeLibrary,
    ShortcutScopeFilter.palette => l10n.themeShortcutScopePalette,
  };

  String _shortcutSearchText(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fff]+'), '');

  List<List<String>> _shortcutSearchChords(ShortcutCatalogEntry entry) =>
      switch (_shortcutPlatform) {
        ShortcutPlatformFilter.all => [...entry.pcChords, ...entry.appleChords],
        ShortcutPlatformFilter.pc => entry.pcChords,
        ShortcutPlatformFilter.apple => entry.appleChords,
      };

  bool _shortcutMatches(ShortcutCatalogEntry entry) {
    if (_shortcutScope != ShortcutScopeFilter.all &&
        entry.scope != _shortcutScope) {
      return false;
    }
    if (_shortcutPlatform != ShortcutPlatformFilter.all &&
        entry.chords(_shortcutPlatform).isEmpty) {
      return false;
    }
    final rawQuery = shortcutSearch.text;
    final custom = configuredShortcuts(_appearance).bindings[entry.id];
    if (rawQuery.trim().isNotEmpty &&
        custom != null &&
        _shortcutSearchText(custom.chords.join())
            .contains(_shortcutSearchText(rawQuery))) {
      return true;
    }
    final terms = rawQuery
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9\u4e00-\u9fff]+'))
        .where((term) => term.isNotEmpty)
        .toList();
    if (terms.isEmpty) return true;
    final keyQuery = _shortcutSearchText(rawQuery);
    final keySearch =
        rawQuery.contains('+') &&
        terms.any(
          (term) =>
              term == 'ctrl' ||
              term == 'cmd' ||
              term == 'shift' ||
              term == 'alt' ||
              term == 'meta',
        );
    if (keySearch) {
      final chordMatches = _shortcutSearchChords(entry)
          .any((chord) => _shortcutSearchText(chord.join()).contains(keyQuery));
      final aliasMatches = entry.aliases.any(
        (alias) => _shortcutSearchText(alias).contains(keyQuery),
      );
      return chordMatches || aliasMatches;
    }
    final text = _shortcutSearchText(
      '${entry.group} ${entry.action} ${entry.chords(_shortcutPlatform).expand((chord) => chord).join(' ')} ${entry.aliases.join(' ')}',
    );
    return terms.every((term) => text.contains(_shortcutSearchText(term)));
  }

  Future<void> _recordShortcut(ShortcutCatalogEntry entry) async {
    final l10n = context.l10n;
    ShortcutBinding? candidate;
    String? error;
    final chosen = await showDialog<ShortcutBinding>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) {
          return Focus(
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.handled;
              if (event.logicalKey == LogicalKeyboardKey.escape) {
                Navigator.pop(dialogContext);
                return KeyEventResult.handled;
              }
              final keyboard = HardwareKeyboard.instance;
              if (candidate != null &&
                  !keyboard.isControlPressed &&
                  !keyboard.isMetaPressed &&
                  !keyboard.isAltPressed) {
                if (event.logicalKey == LogicalKeyboardKey.tab) {
                  return KeyEventResult.ignored;
                }
                if (event.logicalKey == LogicalKeyboardKey.enter &&
                    error == null) {
                  Navigator.pop(dialogContext, candidate);
                  return KeyEventResult.handled;
                }
              }
              final recorded = ShortcutBinding.record(event, keyboard);
              if (recorded == null) return KeyEventResult.handled;
              final contextual =
                  entry.id.startsWith('terminal-search-') ||
                  entry.id == 'files-open' ||
                  entry.id == 'files-clear-filter';
              final functionKey = RegExp(r'^F([1-9]|1[0-9]|2[0-4])$')
                  .hasMatch(event.logicalKey.keyLabel);
              final insertPaste =
                  keyboard.isShiftPressed &&
                  event.logicalKey == LogicalKeyboardKey.insert;
              final unsafe =
                  !keyboard.isControlPressed &&
                  !keyboard.isMetaPressed &&
                  !keyboard.isAltPressed &&
                  !functionKey &&
                  !insertPaste &&
                  (!contextual || event.logicalKey.keyLabel.length == 1);
              final reserved =
                  recorded.identity ==
                  const ShortcutBinding(['Ctrl', 'B']).identity;
              final bindings = configuredShortcuts(_appearance);
              final platform = Platform.isMacOS || Platform.isIOS
                  ? ShortcutPlatformFilter.apple
                  : ShortcutPlatformFilter.pc;
              final conflicts = shortcutCatalog(l10n)
                  .where(
                    (other) =>
                        other.id != entry.id &&
                        (other.scope == entry.scope ||
                            (other.scope == ShortcutScopeFilter.workspace &&
                                other.id != 'workspace-quick-switch') ||
                            (entry.scope == ShortcutScopeFilter.workspace &&
                                entry.id != 'workspace-quick-switch')) &&
                        bindings
                            .alternatives(other.id, other.chords(platform))
                            .any((b) => b.identity == recorded.identity),
                  )
                  .toList();
              update(() {
                candidate = recorded;
                error = unsafe || reserved
                    ? l10n.shortcutUnsafe
                    : conflicts.isEmpty
                    ? null
                    : '${l10n.shortcutConflict}: ${conflicts.map((e) => e.action).join(', ')}';
              });
              return KeyEventResult.handled;
            },
            child: AlertDialog(
              title: Text(entry.action),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.shortcutRecordHint),
                  if (candidate != null) Text(candidate!.chords.join('+')),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(l10n.shortcutCancel),
                ),
                TextButton(
                  key: const Key('shortcut-save'),
                  onPressed: candidate == null || error != null
                      ? null
                      : () => Navigator.pop(dialogContext, candidate),
                  child: Text(l10n.shortcutSave),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (chosen == null || !mounted) return;
    final next = configuredShortcuts(_appearance).withBinding(entry.id, chosen);
    await _saveAppearance(
      _appearance.copyWith(
        shortcuts: {
          for (final e in next.bindings.entries) e.key: e.value.toJson(),
        },
      ),
    );
  }

  Widget _shortcutEditor(AppLocalizations l10n, ShortcutCatalogEntry entry) {
    if (entry.scope == ShortcutScopeFilter.library ||
        entry.scope == ShortcutScopeFilter.palette) {
      return _shortcutKeys(l10n, entry);
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _shortcutKeys(l10n, entry),
        IconButton(
          key: ValueKey('shortcut-record-${entry.id}'),
          tooltip: l10n.shortcutRecord,
          icon: const Icon(Icons.fiber_manual_record, size: 16),
          onPressed: () => _recordShortcut(entry),
        ),
        IconButton(
          key: ValueKey('shortcut-restore-${entry.id}'),
          tooltip: l10n.shortcutRestore,
          icon: const Icon(Icons.restore, size: 18),
          onPressed: !_appearance.shortcuts.containsKey(entry.id)
              ? null
              : () {
                  final next = Map<String, dynamic>.of(_appearance.shortcuts)
                    ..remove(entry.id);
                  unawaited(
                    _saveAppearance(_appearance.copyWith(shortcuts: next)),
                  );
                },
        ),
      ],
    );
  }

  Widget _shortcutKeys(AppLocalizations l10n, ShortcutCatalogEntry entry) {
    final custom = configuredShortcuts(_appearance).bindings[entry.id];
    if (custom != null) return _shortcutChord(custom.chords);
    final showPlatformLabels = _shortcutPlatform == ShortcutPlatformFilter.all;
    final platforms = _shortcutPlatform == ShortcutPlatformFilter.apple
        ? [ShortcutPlatformFilter.apple]
        : _shortcutPlatform == ShortcutPlatformFilter.pc
        ? [ShortcutPlatformFilter.pc]
        : [ShortcutPlatformFilter.pc, ShortcutPlatformFilter.apple];
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final platform in platforms)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (showPlatformLabels)
                Text(
                  platform == ShortcutPlatformFilter.apple ? '⌘' : 'PC',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              for (var i = 0; i < entry.chords(platform).length; i++) ...[
                if (i > 0)
                  Text(
                    '/',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                _shortcutChord(entry.chords(platform)[i]),
              ],
            ],
          ),
      ],
    );
  }

  Widget _shortcutChord(List<String> keys) => Wrap(
    spacing: 3,
    children: [
      for (final key in keys)
        DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Theme.of(context).colorScheme.outline),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: Text(key, style: Theme.of(context).textTheme.labelSmall),
          ),
        ),
    ],
  );

  List<Widget> _shortcutsSection() {
    final l10n = context.l10n;
    final entries = shortcutCatalog(l10n).where(_shortcutMatches).toList();
    final grouped = <String, List<ShortcutCatalogEntry>>{};
    for (final entry in entries) {
      grouped.putIfAbsent(entry.group, () => []).add(entry);
    }
    return [
      SettingsGroup(
        key: _anchors.putIfAbsent('shortcuts.table', GlobalKey.new),
        title: l10n.themeSectionShortcuts,
        description: l10n.themeShortcutPageDescription,
        children: [
          SwitchListTile(
            key: const Key('shortcuts-prefix'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.shortcutPrefix),
            subtitle: Text(l10n.shortcutPrefixHint),
            value: _appearance.shortcutPrefixMode,
            onChanged: (value) => unawaited(
              _saveAppearance(_appearance.copyWith(shortcutPrefixMode: value)),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('shortcuts-restore-all'),
              onPressed: () => unawaited(
                _saveAppearance(
                  _appearance.copyWith(
                    shortcuts: {},
                    shortcutPrefixMode: false,
                  ),
                ),
              ),
              child: Text(l10n.shortcutRestoreAll),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 560;
              final searchField = TextField(
                key: const Key('shortcuts-search'),
                controller: shortcutSearch,
                decoration: InputDecoration(
                  hintText: l10n.themeShortcutSearchHint,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: shortcutSearch.text.isEmpty
                      ? null
                      : IconButton(
                          key: const Key('shortcuts-clear'),
                          tooltip: l10n.themeShortcutClearSearch,
                          onPressed: () {
                            shortcutSearch.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.clear),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              );
              final filters = Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    key: const Key('shortcuts-platform'),
                    width: stacked ? constraints.maxWidth : 168,
                    child: DropdownButtonFormField<ShortcutPlatformFilter>(
                      initialValue: _shortcutPlatform,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.themeShortcutPlatform,
                      ),
                      items: [
                        for (final value in ShortcutPlatformFilter.values)
                          DropdownMenuItem(
                            value: value,
                            child: Text(_shortcutPlatformLabel(l10n, value)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _shortcutPlatform = value);
                      },
                    ),
                  ),
                  SizedBox(
                    key: const Key('shortcuts-scope'),
                    width: stacked ? constraints.maxWidth : 168,
                    child: DropdownButtonFormField<ShortcutScopeFilter>(
                      initialValue: _shortcutScope,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.themeShortcutScope,
                      ),
                      items: [
                        for (final value in ShortcutScopeFilter.values)
                          DropdownMenuItem(
                            value: value,
                            child: Text(_shortcutScopeLabel(l10n, value)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _shortcutScope = value);
                      },
                    ),
                  ),
                ],
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [searchField, const SizedBox(height: 12), filters],
              );
            },
          ),
          if (entries.isEmpty)
            Padding(
              key: const Key('shortcuts-empty'),
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                l10n.themeShortcutNoMatches,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final group in grouped.entries)
              _shortcutGroup(l10n, group.key, group.value),
        ],
      ),
    ];
  }

  Widget _shortcutGroup(
    AppLocalizations l10n,
    String title,
    List<ShortcutCatalogEntry> entries,
  ) => Column(
    key: ValueKey('shortcut-group-${entries.first.scope.name}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      ),
      for (final entry in entries)
        Padding(
          key: ValueKey('shortcut-${entry.id}'),
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 560;
              final keys = _shortcutEditor(l10n, entry);
              final action = Text(
                entry.action,
                key: ValueKey('shortcut-action-${entry.id}'),
              );
              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [action, const SizedBox(height: 8), keys],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: action),
                  const SizedBox(width: 16),
                  SizedBox(width: 300, child: keys),
                ],
              );
            },
          ),
        ),
    ],
  );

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
