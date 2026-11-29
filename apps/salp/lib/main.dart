import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/appearance.dart';
import 'core/desktop_tray.dart';
import 'core/repository.dart';
import 'ui/app_theme.dart';
import 'ui/workbench.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final name in ['FreeRDP', 'OpenSSL']) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/licenses/$name.txt'));
    }
  });
  runApp(const SalpApp());
}

class SalpApp extends StatelessWidget {
  const SalpApp({super.key});
  @override
  Widget build(BuildContext context) => const Bootstrap();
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

class _SalpRepositoryAppState extends State<SalpRepositoryApp> {
  bool _quitting = false;
  final _workbenchShutdown = WorkbenchShutdown();

  @override
  void initState() {
    super.initState();
    widget.desktop?.onQuit = _exitFromTray;
  }

  @override
  void didUpdateWidget(SalpRepositoryApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.desktop != widget.desktop) {
      oldWidget.desktop?.onQuit = null;
      widget.desktop?.onQuit = _exitFromTray;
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
    widget.desktop?.onQuit = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AppearanceSettings>(
        valueListenable: widget.repository.appearance,
        builder: (context, appearance, _) => MaterialApp(
          title: 'salp',
          debugShowCheckedModeBanner: false,
          theme: salpTheme(touch: Platform.isAndroid, appearance: appearance),
          home: _quitting
              ? const SizedBox.shrink()
              : Workbench(
                  repository: widget.repository,
                  shutdown: _workbenchShutdown,
                ),
        ),
      );
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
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
    final desktop = DesktopTrayRuntime(repo);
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
  Widget build(BuildContext context) => FutureBuilder<Repository>(
    future: repository,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return SalpRepositoryApp(repository: snapshot.data!, desktop: _desktop);
      }
      return MaterialApp(
        title: 'salp',
        debugShowCheckedModeBanner: false,
        theme: salpTheme(touch: Platform.isAndroid),
        home: Scaffold(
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
                    const Text('salp', style: TextStyle(fontSize: 28)),
                    const SizedBox(height: 20),
                    if (snapshot.hasError) ...[
                      const Text(
                        '无法打开系统安全存储或本地保险库。请解锁系统密钥库后重试；已有数据会保留。',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () =>
                            setState(() => repository = _openRepository()),
                        child: const Text('重试'),
                      ),
                    ] else
                      const CircularProgressIndicator(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
