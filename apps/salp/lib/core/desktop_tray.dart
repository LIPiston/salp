import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../l10n/localization.dart';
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

/// Owns the desktop window close interception and tray lifecycle. Android
/// never constructs this runtime.
class DesktopTrayRuntime with WidgetsBindingObserver {
  DesktopTrayRuntime(this.repository);

  static const iconAsset = 'assets/icons/tray.png';

  final Repository repository;

  /// Runs before the native window is closed. The app uses it to unmount the
  /// workbench so its dispose path can close MCP and sessions.
  Future<void> Function()? onQuit;

  Window? _window;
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
      _window = window;
      if (_window == null) return;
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
    _applyEnabled(repository.closeToTray);
  }

  void _settingsChanged() {
    if (_quitting) return;
    _applyEnabled(repository.closeToTray);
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

  void _applyEnabled(bool enabled) {
    if (_window == null || _quitting) return;
    _enabled = enabled;
    if (enabled && !_trayReady) {
      try {
        _createTray();
        _trayReady = true;
      } catch (_) {
        _trayReady = false;
        _disposeTrayObjects();
      }
    } else if (!enabled && _trayReady) {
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
