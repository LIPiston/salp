import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/desktop_tray.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/startup_launch.dart';
import 'package:salp/core/vault_cipher.dart';
import 'package:salp/ui/settings_page.dart';

import 'support/localized_app.dart';

Future<void> writeVault(
  Directory directory,
  Uint8List key,
  Map<String, dynamic> data,
) async {
  final bytes = VaultCipher().seal(
    Uint8List.fromList(utf8.encode(jsonEncode(data))),
    key,
  );
  await File('${directory.path}/vault.salp').writeAsBytes(bytes, flush: true);
}

StartupEntryStore testStore(
  Directory directory, {
  StartupPlatform platform = StartupPlatform.linux,
  String executable = '/opt/salp/salp',
}) => StartupEntryStore(
  platform: platform,
  executable: executable,
  environment: const {},
  pathOverride: '${directory.path}/autostart/${platform.name}.entry',
);

Future<void> pumpSettings(
  WidgetTester tester,
  Repository repository,
  StartupEntryStore store,
) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    localizedTestApp(
      home: SettingsPage(
        repository: repository,
        initialSection: SettingsSection.general,
        initialDetail: true,
        onClose: () {},
        onSectionChanged: (_) {},
        onChanged: () {},
        startupStore: store,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapAndWait(
  WidgetTester tester,
  Finder finder,
  bool Function() condition,
) async {
  await tester.runAsync(() async {
    await tester.tap(finder);
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  test('startup arguments require --startup before honoring --silent', () {
    final both = StartupLaunchOptions.fromArguments(['--startup', '--silent']);
    expect(both.startup, isTrue);
    expect(both.silent, isTrue);

    final manual = StartupLaunchOptions.fromArguments(['--silent']);
    expect(manual.startup, isFalse);
    expect(manual.silent, isFalse);

    final normal = StartupLaunchOptions.fromArguments([]);
    expect(normal.startup, isFalse);
    expect(normal.silent, isFalse);

    expect(startupArguments(silent: false), ['--startup']);
    expect(startupArguments(silent: true), ['--startup', '--silent']);
  });

  test(
    'startup preference defaults off and restores an invalid pair as off',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-startup-');
      final key = Uint8List(32);
      try {
        final repository = Repository(directory, key);
        expect(repository.launchOnStartup, isFalse);
        expect(repository.silentStartup, isFalse);

        await writeVault(directory, key, {
          'hosts': <Object>[],
          'credentials': <String, Object>{},
          'knownHosts': <String, String>{},
          'launchOnStartup': false,
          'silentStartup': true,
        });
        await repository.load();
        expect(repository.launchOnStartup, isFalse);
        expect(
          repository.silentStartup,
          isFalse,
          reason: 'the dependent switch cannot survive its parent being off',
        );
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'startup preferences persist locally and never enter sync entries',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-startup-');
      final key = Uint8List(32);
      try {
        final repository = Repository(directory, key)..snippets['keep'] = 'ok';
        final syncBefore = jsonEncode(repository.syncEntries());
        await repository.setStartupPreference(
          launchOnStartup: true,
          silentStartup: true,
        );
        expect(repository.launchOnStartup, isTrue);
        expect(repository.silentStartup, isTrue);
        expect(jsonEncode(repository.syncEntries()), syncBefore);

        await repository.setStartupPreference(
          launchOnStartup: false,
          silentStartup: true,
        );
        expect(repository.launchOnStartup, isFalse);
        expect(repository.silentStartup, isFalse);

        await repository.setStartupPreference(
          launchOnStartup: true,
          silentStartup: true,
        );
        final reopened = Repository(directory, key);
        await reopened.load();
        expect(reopened.launchOnStartup, isTrue);
        expect(reopened.silentStartup, isTrue);
        expect(jsonEncode(reopened.syncEntries()), syncBefore);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('startup locations resolve to shell:startup and XDG autostart', () {
    expect(
      windowsStartupFile({'APPDATA': r'C:\Users\me\AppData\Roaming'}),
      r'C:\Users\me\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\salp.lnk',
    );
    expect(
      windowsStartupFile({'USERPROFILE': r'C:\Users\me'}),
      r'C:\Users\me\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\salp.lnk',
    );
    expect(
      linuxStartupFile({'HOME': '/home/me'}),
      '/home/me/.config/autostart/dev.salp.salp.desktop',
    );
    expect(
      linuxStartupFile({
        'HOME': '/home/me',
        'XDG_CONFIG_HOME': '/tmp/config-home',
      }),
      '/tmp/config-home/autostart/dev.salp.salp.desktop',
    );
    expect(
      () => linuxAutostartDirectory({'XDG_CONFIG_HOME': 'relative'}),
      throwsA(anything),
    );
  });

  test('Windows startup shortcut quotes paths and passes arguments', () {
    final script = windowsShortcutScript(
      shortcutPath: r'C:\Users\me\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\salp.lnk',
      executable: r'C:\Program Files\salp\salp.exe',
      silent: true,
    );
    expect(
      script,
      contains(
        r"CreateShortcut('C:\Users\me\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\salp.lnk')",
      ),
    );
    expect(script, contains(r"TargetPath = 'C:\Program Files\salp\salp.exe'"));
    expect(script, contains("Arguments = '--startup --silent'"));
    expect(script, contains("WorkingDirectory = 'C:\\Program Files\\salp'"));
    expect(
      windowsShortcutScript(
        shortcutPath: r'C:\Startup\salp.lnk',
        executable: r'C:\salp\salp.exe',
        silent: false,
      ),
      isNot(contains('--silent')),
    );
  });

  test(
    'Windows startup shortcut resolves a forward-slash working directory',
    () {
      final script = windowsShortcutScript(
        shortcutPath: r'C:\Startup\salp.lnk',
        executable: 'C:/Program Files/salp/salp.exe',
        silent: false,
      );
      expect(script, contains("WorkingDirectory = 'C:/Program Files/salp'"));
    },
  );

  test('Windows startup shortcut escapes single quotes', () {
    final script = windowsShortcutScript(
      shortcutPath: r"C:\Users\o'brien\Startup\salp.lnk",
      executable: r"C:\Program Files\o'brien\salp.exe",
      silent: false,
    );
    expect(
      script,
      contains(r"CreateShortcut('C:\Users\o''brien\Startup\salp.lnk')"),
    );
    expect(
      script,
      contains(r"TargetPath = 'C:\Program Files\o''brien\salp.exe'"),
    );
    expect(script, contains(r"WorkingDirectory = 'C:\Program Files\o''brien'"));
  });

  test('Linux desktop entry quotes the executable and sets autostart keys', () {
    final entry = linuxDesktopEntry(
      executable: '/opt/salp bin/salp',
      silent: true,
    );
    expect(entry, contains('Type=Application'));
    expect(entry, contains('Name=salp'));
    expect(entry, contains('Exec="/opt/salp bin/salp" "--startup" "--silent"'));
    expect(entry, contains('X-GNOME-Autostart-enabled=true'));
    expect(
      linuxDesktopEntry(executable: '/opt/salp', silent: false),
      isNot(contains('--silent')),
    );
    expect(
      linuxDesktopEntry(executable: r'/tmp/$name%salp', silent: false),
      contains(r'Exec="/tmp/\$name%%salp" "--startup"'),
    );
  });

  test('service writes, updates and removes the platform entry', () async {
    final directory = await Directory.systemTemp.createTemp('salp-startup-');
    addTearDown(() => directory.delete(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    final store = testStore(directory);
    final service = StartupLaunchService(repository, store: store);

    expect(
      await service.setSilentStartup(true, authority: repository.epoch),
      isFalse,
      reason: 'the dependent switch is fixed off while the parent is off',
    );
    expect(repository.silentStartup, isFalse);
    expect(File(store.filePath).existsSync(), isFalse);

    expect(
      await service.setLaunchOnStartup(true, authority: repository.epoch),
      isTrue,
    );
    expect(repository.launchOnStartup, isTrue);
    expect(repository.silentStartup, isFalse);
    var content = await File(store.filePath).readAsString();
    expect(content, contains('--startup'));
    expect(content, isNot(contains('--silent')));

    expect(
      await service.setSilentStartup(true, authority: repository.epoch),
      isTrue,
    );
    expect(repository.silentStartup, isTrue);
    content = await File(store.filePath).readAsString();
    expect(content, contains('--silent'));

    expect(
      await service.setLaunchOnStartup(false, authority: repository.epoch),
      isTrue,
    );
    expect(repository.launchOnStartup, isFalse);
    expect(repository.silentStartup, isFalse);
    expect(File(store.filePath).existsSync(), isFalse);
  });

  test('Windows service writes the shortcut through the runner', () async {
    final directory = await Directory.systemTemp.createTemp('salp-startup-');
    addTearDown(() => directory.delete(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    final scripts = <String>[];
    Future<void> fakeRunner(String script) async => scripts.add(script);
    final store = StartupEntryStore(
      platform: StartupPlatform.windows,
      executable: r'C:\Program Files\salp\salp.exe',
      environment: const {},
      pathOverride: '${directory.path}/Startup/salp.lnk',
      shortcutRunner: fakeRunner,
    );
    final service = StartupLaunchService(repository, store: store);

    expect(
      await service.setLaunchOnStartup(true, authority: repository.epoch),
      isTrue,
    );
    expect(scripts, hasLength(1));
    expect(scripts.single, contains('WScript.Shell'));
    expect(scripts.single, contains(r"CreateShortcut('"));
    expect(
      scripts.single,
      contains(r"TargetPath = 'C:\Program Files\salp\salp.exe'"),
    );
    expect(scripts.single, contains("Arguments = '--startup'"));
    expect(scripts.single, isNot(contains('--silent')));
    expect(repository.launchOnStartup, isTrue);
    expect(repository.silentStartup, isFalse);

    expect(
      await service.setSilentStartup(true, authority: repository.epoch),
      isTrue,
    );
    expect(scripts, hasLength(2));
    expect(scripts.last, contains("Arguments = '--startup --silent'"));
    expect(repository.silentStartup, isTrue);

    await File(store.filePath).writeAsString('shortcut');
    expect(
      await service.setLaunchOnStartup(false, authority: repository.epoch),
      isTrue,
    );
    expect(File(store.filePath).existsSync(), isFalse);
    expect(repository.launchOnStartup, isFalse);
    expect(repository.silentStartup, isFalse);
  });

  test('legacy salp.cmd is removed after shortcut write and removal', () async {
    final directory = await Directory.systemTemp.createTemp('salp-startup-');
    addTearDown(() => directory.delete(recursive: true));
    final startupDirectory = Directory('${directory.path}/Startup')
      ..createSync();
    final legacy = File('${startupDirectory.path}/salp.cmd');
    await legacy.writeAsString('legacy');
    final repository = Repository(directory, Uint8List(32));
    final store = StartupEntryStore(
      platform: StartupPlatform.windows,
      executable: r'C:\Program Files\salp\salp.exe',
      environment: const {},
      pathOverride: '${startupDirectory.path}/salp.lnk',
      shortcutRunner: (script) async {},
    );
    final service = StartupLaunchService(repository, store: store);

    expect(
      await service.setLaunchOnStartup(true, authority: repository.epoch),
      isTrue,
    );
    expect(legacy.existsSync(), isFalse);

    await legacy.writeAsString('legacy');
    await File(store.filePath).writeAsString('shortcut');
    expect(
      await service.setLaunchOnStartup(false, authority: repository.epoch),
      isTrue,
    );
    expect(legacy.existsSync(), isFalse);
    expect(File(store.filePath).existsSync(), isFalse);

    // Repeating the removal when neither file exists must stay a no-op.
    await store.remove();
  });

  test(
    'a failed preference save rebuilds the shortcut with the old silent value',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-startup-');
      addTearDown(() => directory.delete(recursive: true));
      final repository = Repository(directory, Uint8List(32));
      await repository.setStartupPreference(
        launchOnStartup: true,
        silentStartup: true,
      );
      Directory('${directory.path}/vault.pending').createSync();
      final scripts = <String>[];
      Future<void> fakeRunner(String script) async => scripts.add(script);
      final store = StartupEntryStore(
        platform: StartupPlatform.windows,
        executable: r'C:\Program Files\salp\salp.exe',
        environment: const {},
        pathOverride: '${directory.path}/Startup/salp.lnk',
        shortcutRunner: fakeRunner,
      );
      final service = StartupLaunchService(repository, store: store);

      await expectLater(
        service.setSilentStartup(false, authority: repository.epoch),
        throwsA(anything),
      );
      expect(scripts, hasLength(2));
      expect(scripts.first, contains("Arguments = '--startup'"));
      expect(scripts.first, isNot(contains('--silent')));
      expect(scripts.last, contains("Arguments = '--startup --silent'"));
      expect(repository.launchOnStartup, isTrue);
      expect(repository.silentStartup, isTrue);
    },
  );

  test('a failing shortcut runner leaves the preference off', () async {
    final directory = await Directory.systemTemp.createTemp('salp-startup-');
    addTearDown(() => directory.delete(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    Future<void> failingRunner(String script) async => throw ProcessException(
      'powershell.exe',
      const [],
      'shortcut creation failed',
      1,
    );
    final store = StartupEntryStore(
      platform: StartupPlatform.windows,
      executable: r'C:\salp\salp.exe',
      environment: const {},
      pathOverride: '${directory.path}/Startup/salp.lnk',
      shortcutRunner: failingRunner,
    );
    final service = StartupLaunchService(repository, store: store);

    await expectLater(
      service.setLaunchOnStartup(true, authority: repository.epoch),
      throwsA(isA<ProcessException>()),
    );
    expect(repository.launchOnStartup, isFalse);
    expect(repository.silentStartup, isFalse);
  });

  test(
    'a failed file write leaves the persisted preference unchanged',
    () async {
      final directory = await Directory.systemTemp.createTemp('salp-startup-');
      addTearDown(() => directory.delete(recursive: true));
      final repository = Repository(directory, Uint8List(32));
      final blocked = Directory('${directory.path}/blocked')..createSync();
      final store = StartupEntryStore(
        platform: StartupPlatform.linux,
        executable: '/opt/salp',
        environment: const {},
        pathOverride: blocked.path,
      );
      final service = StartupLaunchService(repository, store: store);

      await expectLater(
        service.setLaunchOnStartup(true, authority: repository.epoch),
        throwsA(anything),
      );
      expect(repository.launchOnStartup, isFalse);
      expect(repository.silentStartup, isFalse);
    },
  );

  test('a failed preference save rolls the newly written entry back', () async {
    final directory = await Directory.systemTemp.createTemp('salp-startup-');
    addTearDown(() => directory.delete(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    Directory('${directory.path}/vault.pending').createSync();
    final store = testStore(directory);
    final service = StartupLaunchService(repository, store: store);

    await expectLater(
      service.setLaunchOnStartup(true, authority: repository.epoch),
      throwsA(anything),
    );
    expect(repository.launchOnStartup, isFalse);
    expect(File(store.filePath).existsSync(), isFalse);
  });

  test('unsupported platforms are a no-op', () async {
    final directory = await Directory.systemTemp.createTemp('salp-startup-');
    addTearDown(() => directory.delete(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    final store = testStore(directory, platform: StartupPlatform.unsupported);
    final service = StartupLaunchService(repository, store: store);

    expect(launchOnStartupSupported(isAndroid: true), isFalse);
    expect(launchOnStartupSupported(isAndroid: false), isTrue);
    expect(
      startupPlatformFor(isWindows: false, isLinux: false),
      StartupPlatform.unsupported,
    );
    expect(
      await service.setLaunchOnStartup(true, authority: repository.epoch),
      isFalse,
    );
    expect(
      await service.setSilentStartup(true, authority: repository.epoch),
      isFalse,
    );
    expect(repository.launchOnStartup, isFalse);
    expect(repository.silentStartup, isFalse);
  });

  test('silent startup only hides the window when a tray can recover it', () {
    expect(hideWindowForStartup(silentStartup: true, trayReady: true), isTrue);
    expect(
      hideWindowForStartup(silentStartup: true, trayReady: false),
      isFalse,
    );
    expect(
      hideWindowForStartup(silentStartup: false, trayReady: true),
      isFalse,
    );
    expect(
      trayRequiredForStartup(closeToTray: false, silentStartup: true),
      isTrue,
      reason: 'a silent login session needs a tray recovery entry',
    );
    expect(
      trayRequiredForStartup(closeToTray: false, silentStartup: false),
      isFalse,
    );
    expect(
      decideWindowClose(enabled: false, trayReady: true, quitting: false),
      WindowCloseAction.allowClose,
      reason: 'the silent tray must not change close-to-tray semantics',
    );
  });

  testWidgets('General settings gate and persist both startup switches', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('salp-startup-ui-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    final store = testStore(directory);
    await pumpSettings(tester, repository, store);

    final launch = find.byKey(const Key('settings-launch-on-startup'));
    final silent = find.byKey(const Key('settings-silent-startup'));
    expect(launch, findsOneWidget);
    expect(silent, findsOneWidget);
    expect(tester.widget<Switch>(launch).value, isFalse);
    expect(tester.widget<Switch>(silent).onChanged, isNull);
    expect(tester.widget<Switch>(silent).value, isFalse);
    expect(find.text('需要先开启“登录系统时自动启动”。'), findsOneWidget);

    await tapAndWait(tester, launch, () => repository.launchOnStartup);
    expect(repository.launchOnStartup, isTrue);
    expect(tester.widget<Switch>(launch).value, isTrue);
    expect(tester.widget<Switch>(silent).onChanged, isNotNull);
    expect(File(store.filePath).existsSync(), isTrue);

    await tapAndWait(tester, silent, () => repository.silentStartup);
    expect(repository.silentStartup, isTrue);
    expect(tester.widget<Switch>(silent).value, isTrue);
    expect(File(store.filePath).readAsStringSync(), contains('--silent'));

    await tapAndWait(tester, launch, () => !repository.launchOnStartup);
    expect(repository.launchOnStartup, isFalse);
    expect(repository.silentStartup, isFalse);
    expect(tester.widget<Switch>(launch).value, isFalse);
    expect(tester.widget<Switch>(silent).onChanged, isNull);
    expect(tester.widget<Switch>(silent).value, isFalse);
    expect(File(store.filePath).existsSync(), isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('General settings report failed startup writes', (tester) async {
    final directory = Directory.systemTemp.createTempSync('salp-startup-ui-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final repository = Repository(directory, Uint8List(32));
    final blocked = Directory('${directory.path}/blocked')..createSync();
    final store = StartupEntryStore(
      platform: StartupPlatform.linux,
      executable: '/opt/salp',
      environment: const {},
      pathOverride: blocked.path,
    );
    await pumpSettings(tester, repository, store);

    final launch = find.byKey(const Key('settings-launch-on-startup'));
    await tapAndWait(
      tester,
      launch,
      () => find.textContaining('登录启动设置未保存').evaluate().isNotEmpty,
    );
    expect(repository.launchOnStartup, isFalse);
    expect(tester.widget<Switch>(launch).value, isFalse);
    expect(find.textContaining('登录启动设置未保存'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
