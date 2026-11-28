import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/sftp_view.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

// Only the OS chooser response is controlled. Upload/download and their bytes
// use real files and a real loopback OpenSSH connection.
final class _PickedFile extends PlatformFile {
  _PickedFile(this.file);
  final File file;
  @override
  String get name => file.uri.pathSegments.last;
  @override
  Uri get uri => file.uri;
  @override
  int? lengthSync() => file.lengthSync();
  @override
  Future<int?> length() => file.length();
  @override
  Future<Uint8List> readAsBytes() => file.readAsBytes();
  @override
  Stream<Uint8List> readAsByteStream() =>
      file.openRead().map(Uint8List.fromList);
  @override
  Never get xFile => throw UnimplementedError();
}

class _Picker extends FilePickerPlatform {
  _Picker(this.file, this.destination);
  final File file;
  Directory destination;
  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => [_PickedFile(file)];
  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => destination.uri;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets('short SFTP error layout with enlarged system text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final files = SftpSession(
      Host(
        id: 'layout',
        name: '布局夹具',
        address: 'example.test',
        username: 'test',
      ),
    );
    addTearDown(files.dispose);
    files.entries = [
      SftpName(
        filename: 'readme.txt',
        longname: '',
        attr: SftpFileAttrs(size: 42),
      ),
    ];
    files.error = '无法读取目标目录，请检查路径与权限（最多 10000 项）。已保留当前列表。';
    files.jobs.add(
      TransferJob('readme.txt', false, (_) async {})
        ..state = TransferState.complete,
    );
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: salpTheme(
            touch: true,
            appearance: const AppearanceSettings(uiFontSize: 18),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(body: SftpView(session: files)),
        ),
      ),
    );
    await shot(tester, root, 'browser-short-scaled-error');
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const Key('sftp-file-list'))).height,
      greaterThanOrEqualTo(64),
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('SFTP browser uses real remote paths and refreshed selections', (
    tester,
  ) async {
    final config =
        jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
    final directory = Directory('$fixture/browser');
    await directory.create();
    await Directory('${directory.path}/配置').create();
    await Directory('${directory.path}/logs').create();
    await File('${directory.path}/README.md').writeAsString('SFTP fixture\n');
    await File('${directory.path}/release.tar')
        .writeAsBytes(List.filled(2048, 0));
    await File('${directory.path}/.env.example').writeAsString('MODE=test');
    final repo = Repository(Directory('$fixture/repository'), Uint8List(32));
    await repo.directory.create(recursive: true);
    final host = Host(
      id: 'sftp',
      name: '隔离文件管理',
      address: '127.0.0.1',
      port: config['port'] as int,
      username: config['username'] as String,
    );
    repo.credentials[host.id] = Credential(
      privateKey: await File('$fixture/client_key').readAsString(),
    );
    repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
    final files = SftpSession(host);
    await files.open(repo, (_, _, _, _) async => false, (_) async => null);
    await files.list(Uint8List.fromList(utf8.encode(directory.path)));
    addTearDown(files.close);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: MaterialApp(
          theme: salpTheme(),
          home: Scaffold(body: SftpView(session: files)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'browser-wide');
    // A file selected in one directory must never remain downloadable after
    // navigation, even when the old selection is no longer visible.
    final checkboxes = find.byType(Checkbox);
    await tester.tap(checkboxes.last);
    await tester.pump();
    await files.parent();
    await tester.pumpAndSettle();
    await shot(tester, root, 'selection-after-navigation');
    final download = find.widgetWithText(TextButton, '下载所选');
    expect(tester.widget<TextButton>(download).onPressed, isNull);
    expect(find.byTooltip('转到目录'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await files.close();

    repo.hosts.add(host);
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: SalpRepositoryApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('主机操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开文件传输'));
    final dynamic workbench = tester.state(find.byType(Workbench));
    final activeFiles = workbench.tabs.single.files as SftpSession;
    addTearDown(activeFiles.close);
    await until(
      tester,
      () => activeFiles.status == '已连接' && !activeFiles.loading,
    );
    await tester.pumpAndSettle();

    Future<void> goTo(String path) async {
      await tester.tap(find.byTooltip('转到目录'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        path,
      );
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      await until(tester, () => !activeFiles.loading);
    }

    await goTo(directory.path);
    expect(utf8.decode(activeFiles.path), directory.path);
    final evidence = Platform.environment['SALP_UI_EVIDENCE'];
    final recording = evidence == null
        ? null
        : await UiRecording.start(root, '$evidence/sftp-workflow.mp4');
    var recordingStopped = false;
    addTearDown(() async {
      if (!recordingStopped) await recording?.stop();
    });
    await tester.tap(find.text('配置'));
    await until(
      tester,
      () =>
          utf8.decode(activeFiles.path).endsWith('/配置') && !activeFiles.loading,
    );
    await tester.tap(find.byTooltip('后退'));
    await until(
      tester,
      () =>
          utf8.decode(activeFiles.path) == directory.path &&
          !activeFiles.loading,
    );
    await goTo('does-not-exist');
    expect(utf8.decode(activeFiles.path), directory.path);
    expect(find.text('README.md'), findsOneWidget);
    await shot(tester, root, 'navigation-error');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('刷新'));
    await until(
      tester,
      () => !activeFiles.loading && activeFiles.error == null,
    );
    await tester.enterText(find.byKey(const Key('sftp-filter')), 'read');
    await tester.pumpAndSettle();
    expect(find.text('README.md'), findsOneWidget);
    expect(find.text('release.tar'), findsNothing);
    await shot(tester, root, 'filtered-files');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('清空筛选'));
    await tester.pumpAndSettle();

    final upload = File('$fixture/upload.txt');
    const content = '真实 SFTP 上传下载验证\n0123456789\n';
    await upload.writeAsString(content);
    final local = await Directory('$fixture/downloaded').create();
    final picker = _Picker(upload, local);
    final previousPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = previousPicker);
    await tester.tap(find.byTooltip('上传文件'));
    await until(
      tester,
      () =>
          activeFiles.jobs.isNotEmpty &&
          activeFiles.jobs.last.state == TransferState.complete,
    );
    expect(await File('${directory.path}/upload.txt').readAsString(), content);
    await until(tester, () => find.text('upload.txt').evaluate().length >= 2);
    final row = find.byKey(const ValueKey('sftp-entry-dXBsb2FkLnR4dA=='));
    await tester.tap(find.descendant(of: row, matching: find.byType(Checkbox)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('下载所选'));
    await until(
      tester,
      () =>
          activeFiles.jobs.length == 2 &&
          activeFiles.jobs.last.state == TransferState.complete,
    );
    expect(await File('${local.path}/upload.txt').readAsString(), content);

    // The same download prompts for a collision and keeps both files.
    await File('${local.path}/upload.txt').writeAsString('keep-original');
    await tester.tap(find.byTooltip('下载所选'));
    await until(tester, () => find.text('目标文件已存在').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await shot(tester, root, 'transfer-conflict');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('保留双方'));
    await until(
      tester,
      () =>
          activeFiles.jobs.length == 3 &&
          activeFiles.jobs.last.state == TransferState.complete,
    );
    expect(
      await File('${local.path}/upload.txt').readAsString(),
      'keep-original',
    );
    final copy = local.listSync().whereType<File>().singleWhere(
      (file) => file.path.contains('.copy-'),
    );
    expect(await copy.readAsString(), content);

    picker.destination = Directory('$fixture/missing-local');
    await tester.tap(find.byTooltip('下载所选'));
    await until(
      tester,
      () =>
          activeFiles.jobs.length == 4 &&
          activeFiles.jobs.last.state == TransferState.failed,
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'transfer-results');
    await tester.tap(find.byTooltip('查看失败原因'));
    await tester.pumpAndSettle();
    expect(find.textContaining('本地文件'), findsOneWidget);
    await shot(tester, root, 'transfer-error-detail');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('清除已完成记录'));
    await tester.pumpAndSettle();
    expect(activeFiles.jobs.length, 1);
    expect(activeFiles.jobs.single.state, TransferState.failed);
    await picker.destination.create();
    await tester.tap(find.byTooltip('重试'));
    await until(
      tester,
      () => activeFiles.jobs.single.state == TransferState.complete,
    );
    expect(
      await File('${picker.destination.path}/upload.txt').readAsString(),
      content,
    );
    await tester.pumpAndSettle();
    await shot(tester, root, 'transfer-retried');
    await tester.pump(const Duration(milliseconds: 750));
    await recording?.stop();
    recordingStopped = true;
    for (final width in [800.0, 390.0]) {
      tester.view.physicalSize = Size(width, width == 800 ? 600 : 844);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await shot(tester, root, 'browser-${width.toInt()}');
    }
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await repo.update((draft) {
      draft.appearance.value = draft.appearance.value.copyWith(
        uiFontSize: 18,
        preset: AppearancePreset.slateAzure,
      );
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await shot(tester, root, 'browser-large-text');
    debugPrint(
      'SFTP_BROWSER_UI_OK navigation=real filter=local upload=exact download=exact conflict=keep-both retry=exact cleanup=completed-only',
    );
    await tester.pumpWidget(const SizedBox());
  }, skip: fixture == null);
}
