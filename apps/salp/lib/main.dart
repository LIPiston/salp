import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/appearance.dart';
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
class SalpRepositoryApp extends StatelessWidget {
  const SalpRepositoryApp({super.key, required this.repository});
  final Repository repository;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AppearanceSettings>(
        valueListenable: repository.appearance,
        builder: (context, appearance, _) => MaterialApp(
          title: 'salp',
          debugShowCheckedModeBanner: false,
          theme: salpTheme(touch: Platform.isAndroid, appearance: appearance),
          home: Workbench(repository: repository),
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
  @override
  void initState() {
    super.initState();
    repository = Repository.open();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Repository>(
    future: repository,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return SalpRepositoryApp(repository: snapshot.data!);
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
                            setState(() => repository = Repository.open()),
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
