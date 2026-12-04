import 'dart:io';

import 'repository.dart';

/// Command-line switches used by the platform autostart entries. An explicit
/// startup entry always carries `--startup`; `--silent` is only added when the
/// user enabled the dependent silent-startup preference.
const startupSwitch = '--startup';
const silentStartupSwitch = '--silent';

List<String> startupArguments({required bool silent}) => [
  startupSwitch,
  if (silent) silentStartupSwitch,
];

/// Parsed launch intent. `--silent` is deliberately ignored unless the entry
/// also carries `--startup`, so a manual invocation never inherits the saved
/// silent preference from the vault.
class StartupLaunchOptions {
  const StartupLaunchOptions({this.startup = false, this.silent = false});

  factory StartupLaunchOptions.fromArguments(Iterable<String> arguments) {
    final startup = arguments.contains(startupSwitch);
    return StartupLaunchOptions(
      startup: startup,
      silent: startup && arguments.contains(silentStartupSwitch),
    );
  }

  final bool startup;
  final bool silent;
}

/// Startup entries are only meaningful on desktop platforms. Android has no
/// user-writable equivalent and must keep both preferences unavailable.
bool launchOnStartupSupported({required bool isAndroid}) => !isAndroid;

enum StartupPlatform { windows, linux, unsupported }

StartupPlatform startupPlatformFor({
  required bool isWindows,
  required bool isLinux,
}) => isWindows
    ? StartupPlatform.windows
    : isLinux
    ? StartupPlatform.linux
    : StartupPlatform.unsupported;

StartupPlatform get hostStartupPlatform => startupPlatformFor(
  isWindows: Platform.isWindows,
  isLinux: Platform.isLinux,
);

const windowsStartupFileName = 'salp.lnk';
const legacyWindowsStartupFileName = 'salp.cmd';
const linuxStartupFileName = 'dev.salp.salp.desktop';

/// The Windows per-user Startup folder (`shell:startup`).
String windowsStartupDirectory(Map<String, String> environment) {
  final appData = environment['APPDATA']?.trim();
  if (appData != null && appData.isNotEmpty) {
    return '$appData\\Microsoft\\Windows\\Start Menu\\Programs\\Startup';
  }
  final profile = environment['USERPROFILE']?.trim();
  if (profile != null && profile.isNotEmpty) {
    return '$profile\\AppData\\Roaming\\Microsoft\\Windows\\Start Menu\\Programs\\Startup';
  }
  throw StateError('Windows Startup folder is unavailable');
}

String windowsStartupFile(Map<String, String> environment) =>
    '${windowsStartupDirectory(environment)}\\$windowsStartupFileName';

/// The XDG autostart directory. `XDG_CONFIG_HOME` wins when it is absolute,
/// following the freedesktop specification; otherwise `~/.config` is used.
String linuxAutostartDirectory(Map<String, String> environment) {
  final configHome = environment['XDG_CONFIG_HOME']?.trim();
  if (configHome != null &&
      configHome.isNotEmpty &&
      configHome.startsWith('/')) {
    return '$configHome/autostart';
  }
  final home = environment['HOME']?.trim();
  if (home != null && home.isNotEmpty) return '$home/.config/autostart';
  throw StateError('XDG autostart directory is unavailable');
}

String linuxStartupFile(Map<String, String> environment) =>
    '${linuxAutostartDirectory(environment)}/$linuxStartupFileName';

String windowsShortcutArguments({required bool silent}) =>
    startupArguments(silent: silent).join(' ');

String _psQuote(String value) => "'${value.replaceAll("'", "''")}'";

/// Builds a one-line PowerShell script that materialises a `.lnk` in the
/// per-user Startup folder through `WScript.Shell`. The file itself is created
/// by PowerShell, so the Dart side never needs to know the binary `.lnk`
/// format.
String windowsShortcutScript({
  required String shortcutPath,
  required String executable,
  required bool silent,
}) {
  final backslash = executable.lastIndexOf('\\');
  final slash = executable.lastIndexOf('/');
  final separator = backslash > slash ? backslash : slash;
  final workingDirectory = separator < 0
      ? ''
      : executable.substring(0, separator);
  final arguments = windowsShortcutArguments(silent: silent);
  return '\$shell = New-Object -ComObject WScript.Shell; '
      '\$link = \$shell.CreateShortcut(${_psQuote(shortcutPath)}); '
      '\$link.TargetPath = ${_psQuote(executable)}; '
      '\$link.Arguments = ${_psQuote(arguments)}; '
      '\$link.WorkingDirectory = ${_psQuote(workingDirectory)}; '
      '\$link.Save()';
}

typedef ShortcutRunner = Future<void> Function(String script);

/// Runs a script through Windows PowerShell. A non-zero exit status is
/// surfaced as a [ProcessException] carrying stderr and the exit code so the
/// service can report the failure instead of silently dropping the entry.
Future<void> runPowerShellScript(String script) async {
  const executable = 'powershell.exe';
  final arguments = ['-NoProfile', '-NonInteractive', '-Command', script];
  final result = await Process.run(
    executable,
    arguments,
    stdoutEncoding: systemEncoding,
    stderrEncoding: systemEncoding,
  );
  if (result.exitCode != 0) {
    throw ProcessException(
      executable,
      arguments,
      result.stderr.toString(),
      result.exitCode,
    );
  }
}

String _desktopQuote(String value) =>
    '"${value.replaceAll('\\', r'\\').replaceAll('"', r'\"').replaceAll('`', r'\`').replaceAll(r'$', r'\$').replaceAll('%', '%%')}"';

String linuxDesktopEntry({required String executable, required bool silent}) {
  final arguments = startupArguments(silent: silent)
      .map(_desktopQuote)
      .join(' ');
  return '[Desktop Entry]\n'
      'Type=Application\n'
      'Name=salp\n'
      'Comment=SSH and remote access workbench\n'
      'Exec=${_desktopQuote(executable)} $arguments\n'
      'Terminal=false\n'
      'X-GNOME-Autostart-enabled=true\n';
}

/// File-level autostart storage. The path can be replaced so tests never touch
/// the real user profile. Unsupported platforms are a genuine no-op.
class StartupEntryStore {
  StartupEntryStore({
    required this.platform,
    required this.executable,
    required this.environment,
    this.pathOverride,
    this.shortcutRunner = runPowerShellScript,
  });

  final StartupPlatform platform;
  final String executable;
  final Map<String, String> environment;
  final String? pathOverride;
  final ShortcutRunner shortcutRunner;

  bool get supported => platform != StartupPlatform.unsupported;

  String get filePath =>
      pathOverride ??
      switch (platform) {
        StartupPlatform.windows => windowsStartupFile(environment),
        StartupPlatform.linux => linuxStartupFile(environment),
        StartupPlatform.unsupported => '',
      };

  String content({required bool silent}) => switch (platform) {
    StartupPlatform.windows => '',
    StartupPlatform.linux => linuxDesktopEntry(
      executable: executable,
      silent: silent,
    ),
    StartupPlatform.unsupported => '',
  };

  Future<void> write({required bool silent}) async {
    if (!supported) return;
    final file = File(filePath);
    await file.parent.create(recursive: true);
    if (platform == StartupPlatform.windows) {
      await shortcutRunner(
        windowsShortcutScript(
          shortcutPath: filePath,
          executable: executable,
          silent: silent,
        ),
      );
      await _removeLegacyWindowsEntry();
      return;
    }
    await file.writeAsString(content(silent: silent), flush: true);
  }

  Future<void> remove() async {
    if (!supported) return;
    final file = File(filePath);
    if (await file.exists()) await file.delete();
    await _removeLegacyWindowsEntry();
  }

  /// Best-effort cleanup for the short-lived `salp.cmd` startup entry. A stale
  /// legacy file must never turn a successful shortcut change into a failure.
  Future<void> _removeLegacyWindowsEntry() async {
    if (platform != StartupPlatform.windows) return;
    final legacy = File(
      '${File(filePath).parent.path}${Platform.pathSeparator}'
      '$legacyWindowsStartupFileName',
    );
    try {
      if (await legacy.exists()) await legacy.delete();
    } catch (_) {
      // Ignore cleanup errors; the shortcut operation already succeeded.
    }
  }
}

StartupEntryStore defaultStartupEntryStore() => StartupEntryStore(
  platform: hostStartupPlatform,
  executable: Platform.resolvedExecutable,
  environment: Map<String, String>.from(Platform.environment),
);

/// Keeps the autostart file and the persisted preference in step. The file is
/// written before the vault so a failed setting save can roll back the entry;
/// a failed file write never changes the vault preference.
class StartupLaunchService {
  StartupLaunchService(this.repository, {StartupEntryStore? store})
    : store = store ?? defaultStartupEntryStore();

  final Repository repository;
  final StartupEntryStore store;

  bool get supported => store.supported;

  Future<bool> setLaunchOnStartup(
    bool enabled, {
    required int authority,
  }) async {
    if (!supported) return false;
    await _commit(
      launch: enabled,
      silent: enabled && repository.silentStartup,
      authority: authority,
    );
    return true;
  }

  Future<bool> setSilentStartup(bool silent, {required int authority}) async {
    if (!supported || !repository.launchOnStartup) return false;
    await _commit(launch: true, silent: silent, authority: authority);
    return true;
  }

  Future<void> _commit({
    required bool launch,
    required bool silent,
    required int authority,
  }) async {
    final previousLaunch = repository.launchOnStartup;
    final previousSilent = repository.silentStartup;
    try {
      if (launch) {
        await store.write(silent: silent);
      } else {
        await store.remove();
      }
    } catch (_) {
      await _restore(previousLaunch, previousSilent);
      rethrow;
    }
    try {
      await repository.update((draft) {
        draft.launchOnStartup = launch;
        draft.silentStartup = launch && silent;
      }, authority: authority);
    } catch (_) {
      await _restore(previousLaunch, previousSilent);
      rethrow;
    }
  }

  Future<void> _restore(bool launch, bool silent) async {
    try {
      if (launch) {
        await store.write(silent: silent);
      } else {
        await store.remove();
      }
    } catch (_) {
      // The caller receives the original failure; best-effort rollback must
      // never replace it with a secondary filesystem error.
    }
  }
}
