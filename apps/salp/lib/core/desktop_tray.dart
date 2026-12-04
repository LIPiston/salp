import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../l10n/localization.dart';
import 'duplicate_launch.dart';
import 'repository.dart';

enum WindowCloseAction { hide, allowClose }

/// Window close is intercepted only when the user enabled close-to-tray and
/// the tray icon is fully ready. Everything else, including a failed tray
/// initialization or a tray-initiated quit, keeps the normal close path.
WindowCloseAction decideWindowClose({
  required bool enabled,
  required bool trayReady,
  required bool quitting,
}) {
  if (!quitting && enabled && trayReady) return WindowCloseAction.hide;
  return WindowCloseAction.allowClose;
}

bool closeToTraySupported({required bool isAndroid}) => !isAndroid;

/// A silent login launch hides the initial window only after a tray exists.
/// Without a tray the window must stay visible so the app remains reachable.
bool hideWindowForStartup({
  required bool silentStartup,
  required bool trayReady,
}) => silentStartup && trayReady;

/// A silent login session needs a tray even when close-to-tray itself is off.
/// This decides only whether the tray exists; [decideWindowClose] still uses
/// closeToTray, so normal close behavior is unchanged.
bool trayRequiredForStartup({
  required bool closeToTray,
  required bool silentStartup,
}) => closeToTray || silentStartup;

/// The window surface the tray runtime needs. Production wraps the platform
/// [Window]; tests provide a fake so the repeated-launch orchestration can run
/// without the native bindings. This does not change production behavior.
abstract interface class TrayWindow {
  bool get isVisible;
  void show();
  void hide();
  void focus();
  ListenerId addListener(FutureOr<void> Function(WindowEvent) callback);
  bool removeListener(ListenerId listenerId);
  void close();
}

class _NativeTrayWindow implements TrayWindow {
  _NativeTrayWindow(this._window);

  final Window _window;

  @override
  bool get isVisible => _window.isVisible;

  @override
  void show() => _window.show();

  @override
  void hide() => _window.hide();

  @override
  void focus() => _window.focus();

  @override
  ListenerId addListener(FutureOr<void> Function(WindowEvent) callback) =>
      _window.addListener(callback);

  @override
  bool removeListener(ListenerId listenerId) =>
      _window.removeListener(listenerId);

  @override
  void close() => _window.close();
}

/// Owns the desktop window close interception and tray lifecycle. Android
/// never constructs this runtime.
class DesktopTrayRuntime with WidgetsBindingObserver {
  DesktopTrayRuntime(this.repository, {this.startHidden = false});

  /// Test seam: attaches a window without starting the native tray or window
  /// bindings. Production always constructs via [DesktopTrayRuntime].
  @visibleForTesting
  DesktopTrayRuntime.withWindow(
    this.repository,
    TrayWindow window, {
    this.startHidden = false,
  }) : _window = window;

  static const iconAsset = 'assets/icons/tray.png';

  final Repository repository;

  /// True when this process was started by a silent autostart entry. It never
  /// reads the persisted silent preference: a normal manual launch must show
  /// the window even if silent startup is enabled for future logins.
  final bool startHidden;

  /// Runs before the native window is closed. The app uses it to unmount the
  /// workbench so its dispose path can close MCP and sessions.
  Future<void> Function()? onQuit;

  /// Presents the repeated-launch prompt owned by the app root. Until it is
  /// installed the event is held, because the native activation can arrive
  /// while the repository is still opening.
  Future<DuplicateLaunchDialogResult?> Function()? _showDuplicateLaunchPrompt;

  bool _duplicateLaunchListening = false;
  bool _duplicateLaunchPending = false;
  bool _handlingDuplicateLaunch = false;

  TrayWindow? _window;
  TrayIcon? _trayIcon;
  Menu? _menu;
  MenuItem? _openItem;
  MenuItem? _quitItem;
  ListenerId? _windowListener;

  bool _enabled = false;
  bool _trayReady = false;
  bool _quitting = false;
  bool _observingLocale = false;
  bool _observingAppearance = false;

  bool get enabled => _enabled;
  bool get trayReady => _trayReady;

  Future<DuplicateLaunchDialogResult?> Function()?
  get showDuplicateLaunchPrompt => _showDuplicateLaunchPrompt;

  set showDuplicateLaunchPrompt(
    Future<DuplicateLaunchDialogResult?> Function()? value,
  ) {
    _showDuplicateLaunchPrompt = value;
    if (value != null && _duplicateLaunchPending) {
      _duplicateLaunchPending = false;
      unawaited(handleDuplicateLaunch());
    }
  }

  /// The native API is synchronous, so the close listener is registered before
  /// any setting-dependent work. A request is never cancelled before the tray
  /// exists; a failed tray attempt leaves the default close path untouched.
  void start() {
    if (Platform.isAndroid || _window != null) return;
    try {
      var window = WindowManager.instance.getCurrent();
      if (window == null) {
        // On Windows a window that is not active yet is not "current"; this
        // app has a single top-level window, so use it as the startup fallback.
        final windows = WindowManager.instance.getAll();
        if (windows.length == 1) window = windows.single;
      }
      if (window == null) return;
      _window = _NativeTrayWindow(window);
      _windowListener = _window!.addListener(_onWindowEvent);
    } catch (_) {
      // Without the window API the default native close path stays intact.
      _window = null;
      return;
    }
    repository.revision.addListener(_settingsChanged);
    repository.appearance.addListener(_languageChanged);
    _observingAppearance = true;
    WidgetsBinding.instance.addObserver(this);
    _observingLocale = true;
    _applyEnabled();
    if (startHidden) {
      if (hideWindowForStartup(silentStartup: true, trayReady: _trayReady)) {
        try {
          _window?.hide();
        } catch (_) {
          // A failed hide leaves the normal visible window in place.
          _window?.show();
        }
      } else {
        // No recovery entry exists without a tray; never strand the app.
        _window?.show();
      }
    }
    _listenForDuplicateLaunch();
  }

  void _listenForDuplicateLaunch() {
    if (_duplicateLaunchListening) return;
    _duplicateLaunchListening = true;
    duplicateLaunchChannel.setMethodCallHandler((call) async {
      if (call.method == 'duplicateLaunch') {
        await handleDuplicateLaunch();
      }
    });
  }

  void _settingsChanged() {
    if (_quitting) return;
    _applyEnabled();
  }

  /// Native menu labels are rebuilt from the active language instead of
  /// keeping the text captured when the tray was created.
  void _languageChanged() {
    if (_quitting) return;
    _refreshLanguage();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // An explicit language does not depend on the platform locale.
    if (_quitting ||
        AppLanguage.fromId(repository.appearance.value.language) !=
            AppLanguage.system) {
      return;
    }
    _refreshLanguage();
  }

  void _refreshLanguage() {
    final strings = LocaleController.synchronize(
      repository.appearance.value.language,
    );
    _openItem?.label = strings.auxTrayOpen(strings.appName);
    _quitItem?.label = strings.auxTrayQuit;
    _trayIcon?.setTooltip(strings.appName);
  }

  void _onWindowEvent(WindowEvent event) {
    if (event is! WindowCloseRequestedEvent) return;
    if (decideWindowClose(
          enabled: _enabled,
          trayReady: _trayReady,
          quitting: _quitting,
        ) ==
        WindowCloseAction.hide) {
      event.request.cancel();
      _window?.hide();
    }
    // Otherwise the request stays pending and the platform closes the window.
  }

  void _applyEnabled() {
    if (_window == null || _quitting) return;
    _enabled = repository.closeToTray;
    // A silent login session needs the tray as its only recovery entry even
    // while close-to-tray itself is off. Close interception still follows
    // closeToTray, so the original close behavior is unchanged.
    final trayRequired = trayRequiredForStartup(
      closeToTray: _enabled,
      silentStartup: startHidden,
    );
    if (trayRequired && !_trayReady) {
      try {
        _createTray();
        _trayReady = true;
      } catch (_) {
        _trayReady = false;
        _disposeTrayObjects();
      }
    } else if (!trayRequired && _trayReady) {
      _disposeTrayObjects();
      _trayReady = false;
    }
  }

  void _createTray() {
    final strings = LocaleController.synchronize(
      repository.appearance.value.language,
    );
    if (!TrayManager.instance.isSupported()) {
      throw StateError('系统托盘不可用');
    }
    final icon = ImageAsset.fromAsset(iconAsset);
    if (icon == null) throw StateError('无法加载托盘图标');
    final trayIcon = TrayIcon.create();
    if (trayIcon == null) throw StateError('无法创建系统托盘');
    _trayIcon = trayIcon;
    final menu = Menu.create();
    if (menu == null) throw StateError('无法创建托盘菜单');
    _menu = menu;
    final open = MenuItem.createWithLabelAndType(
      strings.auxTrayOpen(strings.appName),
      MenuItemType.normal,
    );
    if (open == null) throw StateError('无法创建托盘菜单项');
    _openItem = open;
    final quit = MenuItem.createWithLabelAndType(
      strings.auxTrayQuit,
      MenuItemType.normal,
    );
    if (quit == null) throw StateError('无法创建托盘菜单项');
    _quitItem = quit;

    open.addListener((event) {
      if (event is MenuItemClickedEvent) showWindow();
    });
    quit.addListener((event) {
      if (event is MenuItemClickedEvent) unawaited(quitApp());
    });
    menu.addItem(open);
    menu.addSeparator();
    menu.addItem(quit);

    trayIcon.icon = icon;
    trayIcon.setTooltip(strings.appName);
    trayIcon.setContextMenu(menu);
    // Linux panels draw the exported menu; other platforms open it on click.
    trayIcon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
    trayIcon.addListener((event) {
      if (event is TrayIconClickedEvent) showWindow();
    });
    if (!trayIcon.setVisible(true)) {
      throw StateError('无法显示系统托盘');
    }
  }

  void _disposeTrayObjects() {
    try {
      _trayIcon?.setVisible(false);
    } catch (_) {}
    try {
      _trayIcon?.dispose();
    } catch (_) {}
    try {
      _quitItem?.dispose();
    } catch (_) {}
    try {
      _openItem?.dispose();
    } catch (_) {}
    try {
      _menu?.dispose();
    } catch (_) {}
    _trayIcon = null;
    _menu = null;
    _openItem = null;
    _quitItem = null;
  }

  /// Reacts to a repeated launch forwarded by the native single-instance
  /// runner. The native side never decides visibility: a hidden window is
  /// temporarily shown for the prompt, and the remembered action is applied
  /// only after the user picks it.
  Future<void> handleDuplicateLaunch() async {
    final window = _window;
    if (window == null || _quitting || _handlingDuplicateLaunch) return;
    final decision = decideDuplicateLaunch(
      windowVisible: window.isVisible,
      rememberEnabled: repository.duplicateLaunchRemember,
      remembered: repository.duplicateLaunchChoice,
    );
    if (decision == DuplicateLaunchDecision.showDialog &&
        _showDuplicateLaunchPrompt == null) {
      _duplicateLaunchPending = true;
      return;
    }
    _handlingDuplicateLaunch = true;
    try {
      switch (decision) {
        case DuplicateLaunchDecision.focusExisting:
          showWindow();
        case DuplicateLaunchDecision.hideExisting:
          window.hide();
        case DuplicateLaunchDecision.showExisting:
          showWindow();
        case DuplicateLaunchDecision.showDialog:
          final wasVisible = window.isVisible;
          showWindow();
          final result = await _showDuplicateLaunchPrompt?.call();
          if (result == null) {
            if (!wasVisible) window.hide();
            return;
          }
          if (result.remember) {
            try {
              await repository.setDuplicateLaunchPreference(
                true,
                result.choice,
              );
            } catch (_) {
              // The window still follows the chosen action if saving fails.
            }
          }
          if (result.choice == DuplicateLaunchChoice.open) {
            showWindow();
          } else {
            window.hide();
          }
      }
    } finally {
      _handlingDuplicateLaunch = false;
    }
  }

  void showWindow() {
    if (_window == null || _quitting) return;
    _window!.show();
    _window!.focus();
  }

  Future<void> quitApp() async {
    if (_quitting) return;
    _quitting = true;
    _disposeTrayObjects();
    _trayReady = false;
    try {
      await onQuit?.call();
    } catch (_) {}
    try {
      _window?.close();
    } catch (_) {}
  }

  void dispose() {
    repository.revision.removeListener(_settingsChanged);
    if (_observingAppearance) {
      repository.appearance.removeListener(_languageChanged);
      _observingAppearance = false;
    }
    if (_observingLocale) {
      WidgetsBinding.instance.removeObserver(this);
      _observingLocale = false;
    }
    final listener = _windowListener;
    final window = _window;
    if (listener != null && window != null) window.removeListener(listener);
    _windowListener = null;
    _disposeTrayObjects();
    _trayReady = false;
    _window = null;
  }
}
