import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/appearance.dart';
import 'core/desktop_tray.dart';
import 'core/duplicate_launch.dart';
import 'core/repository.dart';
import 'core/startup_launch.dart';
import 'l10n/localization.dart';
import 'ui/app_theme.dart';
import 'ui/duplicate_launch_dialog.dart';
import 'ui/workbench.dart';

void main([List<String> arguments = const []]) {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final name in ['FreeRDP', 'OpenSSL']) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/licenses/$name.txt'));
    }
  });
  runApp(SalpApp(startup: StartupLaunchOptions.fromArguments(arguments)));
}

class SalpApp extends StatelessWidget {
  const SalpApp({super.key, this.startup = const StartupLaunchOptions()});
  final StartupLaunchOptions startup;
  @override
  Widget build(BuildContext context) => Bootstrap(startup: startup);
}

/// The loaded application boundary. Theme rebuilds keep one MaterialApp and
/// one Workbench state, so sessions, tabs and dialogs are not recreated.
class SalpRepositoryApp extends StatefulWidget {
  const SalpRepositoryApp({super.key, required this.repository, this.desktop});
  final Repository repository;
  final DesktopTrayRuntime? desktop;

  @override
  State<SalpRepositoryApp> createState() => _SalpRepositoryAppState();
}

class _SalpRepositoryAppState extends State<SalpRepositoryApp>
    with WidgetsBindingObserver {
  bool _quitting = false;
  final _workbenchShutdown = WorkbenchShutdown();
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.desktop?.onQuit = _exitFromTray;
    widget.desktop?.showDuplicateLaunchPrompt = _showDuplicateLaunchPrompt;
  }

  Future<DuplicateLaunchDialogResult?> _showDuplicateLaunchPrompt() async {
    final context = _navigatorKey.currentContext;
    if (!mounted || context == null) return null;
    return showDuplicateLaunchDialog(context);
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // Core translations follow the platform only while language is "system";
    // an explicit language does not depend on this notification.
    if (mounted &&
        AppLanguage.fromId(widget.repository.appearance.value.language) ==
            AppLanguage.system) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(SalpRepositoryApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.desktop != widget.desktop) {
      oldWidget.desktop?.onQuit = null;
      oldWidget.desktop?.showDuplicateLaunchPrompt = null;
      widget.desktop?.onQuit = _exitFromTray;
      widget.desktop?.showDuplicateLaunchPrompt = _showDuplicateLaunchPrompt;
    }
  }

  /// Quit waits for the workbench shutdown future (MCP server and audit log)
  /// before the tray closes the native window. A hidden window may never
  /// schedule another frame, so this must not rely on disposal or endOfFrame.
  Future<void> _exitFromTray() async {
    if (!mounted || _quitting) return;
    _quitting = true;
    try {
      // Final fail-safe only; the shutdown itself is awaited directly.
      await _workbenchShutdown.shutdown().timeout(const Duration(seconds: 10));
    } catch (_) {
      // The native window still closes even if shutdown reports an error.
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.desktop?.onQuit = null;
    widget.desktop?.showDuplicateLaunchPrompt = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AppearanceSettings>(
        valueListenable: widget.repository.appearance,
        builder: (context, appearance, _) {
          // The root owns core translations. Updating them here keeps
          // LocalizedException messages in step without eager stringifying or
          // recreating any workbench session.
          final strings = LocaleController.synchronize(appearance.language);
          return MaterialApp(
            title: strings.appName,
            navigatorKey: _navigatorKey,
            debugShowCheckedModeBanner: false,
            locale: LocaleController.preferredLocale(appearance.language),
            localizationsDelegates: salpLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: salpTheme(
              touch: Platform.isAndroid,
              appearance: appearance,
              brightness: Brightness.light,
            ),
            darkTheme: salpTheme(
              touch: Platform.isAndroid,
              appearance: appearance,
            ),
            themeMode: switch (appearance.themeMode) {
              AppearanceThemeMode.light => ThemeMode.light,
              AppearanceThemeMode.dark => ThemeMode.dark,
              AppearanceThemeMode.system => ThemeMode.system,
            },
            home: _quitting
                ? const SizedBox.shrink()
                : Workbench(
                    repository: widget.repository,
                    shutdown: _workbenchShutdown,
                  ),
          );
        },
      );
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key, this.startup = const StartupLaunchOptions()});
  final StartupLaunchOptions startup;
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  late Future<Repository> repository;
  DesktopTrayRuntime? _desktop;

  Future<Repository> _openRepository() async {
    final repo = await Repository.open();
    if (!closeToTraySupported(isAndroid: Platform.isAndroid)) return repo;
    final previous = _desktop;
    final desktop = DesktopTrayRuntime(
      repo,
      startHidden: widget.startup.silent,
    );
    try {
      // The window listener is installed before any tray work, but a close
      // request is cancelled only once the tray is ready. A failed tray leaves
      // the native close path untouched.
      desktop.start();
      _desktop = desktop;
      if (previous != null) previous.dispose();
    } catch (_) {
      desktop.dispose();
    }
    return repo;
  }

  @override
  void initState() {
    super.initState();
    repository = _openRepository();
  }

  @override
  void dispose() {
    _desktop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    LocaleController.synchronize(AppLanguage.system);
    return FutureBuilder<Repository>(
      future: repository,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return SalpRepositoryApp(
            repository: snapshot.data!,
            desktop: _desktop,
          );
        }
        final strings = appStrings;
        return MaterialApp(
          title: strings.appName,
          debugShowCheckedModeBanner: false,
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: salpTheme(touch: Platform.isAndroid),
          home: Builder(
            builder: (context) {
              final strings = context.l10n;
              return Scaffold(
                body: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.terminal, size: 40),
                          const SizedBox(height: 20),
                          Text(
                            strings.appName,
                            style: const TextStyle(fontSize: 28),
                          ),
                          const SizedBox(height: 20),
                          if (snapshot.hasError) ...[
                            Text(
                              strings.appOpeningVaultError,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: () => setState(
                                () => repository = _openRepository(),
                              ),
                              child: Text(strings.appRetry),
                            ),
                          ] else
                            const CircularProgressIndicator(),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
