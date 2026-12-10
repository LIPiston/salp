import 'support/localized_app.dart';

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/dialogs.dart';
import 'package:salp/ui/workbench.dart';

Finder input(String label) => find.widgetWithText(TextField, label);

final class _KeyFile extends PlatformFile {
  _KeyFile(this.file);
  final File file;
  @override
  Uri get uri => file.uri;
  @override
  String get name => file.uri.pathSegments.last;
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

class _DeferredKeyPicker extends FilePickerPlatform {
  final result = Completer<List<PlatformFile>>();
  bool opened = false;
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
  }) {
    opened = true;
    return result.future;
  }
}

Future<void> chooseProtocol(WidgetTester tester, String protocol) async {
  await tester.ensureVisible(find.byType(DropdownButtonFormField<Protocol>));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<Protocol>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(protocol).last);
  await tester.pumpAndSettle();
}

Future<Repository> openEditor(
  WidgetTester tester, {
  Host? host,
  Credential? credential,
  List<Host> others = const [],
}) async {
  tester.view.physicalSize = const Size(1280, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final dir = (await tester.runAsync(
    () => Directory.systemTemp.createTemp('salp-host-editor-'),
  ))!;
  addTearDown(() => dir.delete(recursive: true));
  final repo = Repository(dir, Uint8List(32));
  if (host != null) repo.hosts.add(host);
  if (host != null && credential != null) {
    repo.credentials[host.id] = credential;
  }
  repo.hosts.addAll(others);
  await tester.pumpWidget(
    localizedTestApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<bool>(
              context: context,
              builder: (_) => HostEditor(repository: repo, host: host),
            ),
            child: const Text('打开编辑器'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开编辑器'));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('host tag edits validate bounds and persist normalized labels', (
    tester,
  ) async {
    final repo = await openEditor(tester);
    await tester.enterText(input('地址'), 'tagged.test');
    await tester.enterText(input('标签'), 'x' * 41);
    await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
    await tester.pumpAndSettle();
    expect(repo.hosts, isEmpty);
    expect(
      tester.widget<TextField>(input('标签')).decoration!.errorText,
      isNotNull,
    );
    await tester.enterText(input('标签'), ' Production, 数据库，production ');
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
      for (
        var i = 0;
        i < 200 && find.byType(HostEditor).evaluate().isNotEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsNothing);
    expect(repo.hosts.single.toJson()['tags'], ['Production', '数据库']);
    final reopened = Repository(repo.directory, Uint8List(32));
    await tester.runAsync(reopened.load);
    expect(reopened.hosts.single.toJson()['tags'], ['Production', '数据库']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('protocol changes follow defaults but preserve a custom port', (
    tester,
  ) async {
    await openEditor(tester);
    await chooseProtocol(tester, 'RDP');
    expect(tester.widget<TextField>(input('端口')).controller!.text, '3389');
    await chooseProtocol(tester, 'SSH');
    expect(tester.widget<TextField>(input('端口')).controller!.text, '22');
    await tester.enterText(input('端口'), '2222');
    await chooseProtocol(tester, 'VNC');
    expect(tester.widget<TextField>(input('端口')).controller!.text, '2222');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('auth fields follow protocol and retain saved credentials', (
    tester,
  ) async {
    final host = Host(id: 'desk', name: '桌面主机', address: 'desk.example.test');
    final repo = await openEditor(
      tester,
      host: host,
      credential: const Credential(
        password: 'saved-password',
        privateKey: 'saved-private-key',
        passphrase: 'saved-passphrase',
        useAgent: true,
      ),
    );
    expect(input('密码'), findsOneWidget);
    expect(input('私钥口令'), findsOneWidget);
    expect(find.text('已加载私钥（加密保存）'), findsOneWidget);

    await chooseProtocol(tester, 'VNC');
    expect(input('密码'), findsOneWidget);
    expect(
      tester.widget<TextField>(input('密码')).controller!.text,
      'saved-password',
    );
    expect(input('私钥口令'), findsNothing);
    expect(find.text('选择私钥'), findsNothing);
    expect(find.text('使用本机 ssh-agent'), findsNothing);

    await chooseProtocol(tester, 'RDP');
    expect(input('密码'), findsOneWidget);
    expect(input('私钥口令'), findsNothing);
    expect(find.text('使用本机 ssh-agent'), findsNothing);

    await chooseProtocol(tester, 'TELNET');
    expect(input('密码'), findsNothing);
    expect(input('私钥口令'), findsNothing);
    expect(find.textContaining('Telnet 不内置认证'), findsOneWidget);

    await chooseProtocol(tester, 'SSH');
    expect(
      tester.widget<TextField>(input('密码')).controller!.text,
      'saved-password',
    );
    expect(
      tester.widget<TextField>(input('私钥口令')).controller!.text,
      'saved-passphrase',
    );
    expect(find.text('已加载私钥（加密保存）'), findsOneWidget);
    await tester.enterText(input('密码'), 'updated-password');
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
      for (
        var i = 0;
        i < 200 && find.byType(HostEditor).evaluate().isNotEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsNothing);
    expect(repo.credentials[host.id]!.password, 'updated-password');
    expect(repo.credentials[host.id]!.privateKey, 'saved-private-key');
    expect(repo.credentials[host.id]!.passphrase, 'saved-passphrase');
    expect(repo.credentials[host.id]!.useAgent, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('invalid input identifies the port without saving a host', (
    tester,
  ) async {
    final repo = await openEditor(tester);
    await tester.enterText(input('地址'), 'demo.example.test');
    await tester.enterText(input('端口'), '70000');
    await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(input('端口')).decoration!.errorText,
      '端口须为 1–65535 的整数',
    );
    expect(repo.hosts, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('escape retains an edited draft until discard is chosen', (
    tester,
  ) async {
    final repo = await openEditor(tester);
    await tester.enterText(input('名称'), '尚未完成的主机');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的主机？'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input('名称')).controller!.text, '尚未完成的主机');
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.byType(HostEditor), findsNothing);
    expect(repo.hosts, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('existing groups can be chosen without retyping', (tester) async {
    final repo = await openEditor(tester);
    repo.hosts.add(
      Host(id: 'one', name: 'API', address: 'api.test', group: '生产环境'),
    );
    // Opening the menu reads the current repository, including newly added groups.
    await tester.tap(find.byTooltip('选择已有分组'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('生产环境'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input('分组')).controller!.text, '生产环境');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('implicit parent groups can be chosen in the editor', (
    tester,
  ) async {
    await openEditor(
      tester,
      others: [
        Host(
          id: 'child',
          name: 'Child',
          address: 'child.test',
          group: '客户甲/生产/API',
        ),
      ],
    );
    await tester.tap(find.byTooltip('选择已有分组'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('客户甲/生产'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input('分组')).controller!.text, '客户甲/生产');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'copy opens a draft and persists an independent host and credential',
    (tester) async {
      final original = Host(
        id: 'original',
        name: 'API',
        address: 'api.example.test',
        group: '生产环境',
        tags: ['Production', 'web'],
        port: 2222,
      );
      final repo = await openEditor(tester, host: original);
      repo.credentials[original.id] = const Credential(
        password: 'original-secret',
        privateKey: 'fixture-private-key',
        passphrase: 'fixture-key-passphrase',
        useAgent: true,
      );
      await tester.runAsync(repo.save);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('主机操作'));
      await tester.pumpAndSettle();
      expect(find.text('复制配置'), findsOneWidget);
      await tester.tap(find.text('复制配置'));
      await tester.pumpAndSettle();
      expect(repo.hosts, hasLength(1));
      expect(tester.widget<TextField>(input('名称')).controller!.text, 'API 副本');
      expect(tester.widget<TextField>(input('端口')).controller!.text, '2222');
      await tester.ensureVisible(input('密码'));
      expect(
        tester.widget<TextField>(input('密码')).controller!.text,
        'original-secret',
      );
      await tester.enterText(input('密码'), 'copy-secret');
      await tester.ensureVisible(input('地址'));
      await tester.enterText(input('地址'), 'api-2.example.test');
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
        for (var i = 0; i < 100 && repo.hosts.length == 1; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      final reopened = Repository(repo.directory, repo.key);
      await tester.runAsync(reopened.load);
      expect(reopened.hosts, hasLength(2));
      final copy = reopened.hosts.singleWhere((h) => h.id != 'original');
      expect(copy.address, 'api-2.example.test');
      expect(copy.group, '生产环境');
      expect(copy.tags, ['Production', 'web']);
      expect(reopened.credentials[copy.id]!.password, 'copy-secret');
      expect(reopened.credentials[copy.id]!.privateKey, 'fixture-private-key');
      expect(
        reopened.credentials[copy.id]!.passphrase,
        'fixture-key-passphrase',
      );
      expect(reopened.credentials[copy.id]!.useAgent, isTrue);
      expect(reopened.host('original').address, 'api.example.test');
      expect(reopened.credentials['original']!.password, 'original-secret');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a missing jump remains removable instead of crashing the editor',
    (tester) async {
      await openEditor(
        tester,
        host: Host(
          id: 'target',
          name: 'Target',
          address: 'target.test',
          jumpIds: ['gone'],
        ),
        others: [Host(id: 'other', name: 'Other', address: 'other.test')],
      );
      expect(tester.takeException(), isNull);
      expect(find.text('跳板主机已不存在'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('移除跳板 1'));
      await tester.tap(find.byTooltip('移除跳板 1'));
      await tester.pumpAndSettle();
      expect(find.text('跳板主机已不存在'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('jump options exclude remote desktop connections', (
    tester,
  ) async {
    await openEditor(
      tester,
      others: [
        Host(id: 'ssh', name: 'SSH入口', address: 'gateway.test'),
        Host(
          id: 'rdp',
          name: '桌面主机',
          address: 'desktop.test',
          protocol: Protocol.rdp,
          port: 3389,
        ),
      ],
    );
    final jumpSelector = find.widgetWithText(DropdownButton<String>, '添加跳板主机');
    await tester.ensureVisible(jumpSelector);
    await tester.tap(jumpSelector);
    await tester.pumpAndSettle();
    expect(find.text('SSH入口'), findsOneWidget);
    expect(find.text('桌面主机'), findsNothing);
    await tester.tap(find.text('SSH入口'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('移除跳板 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed persistence preserves the draft and the saved host', (
    tester,
  ) async {
    final original = Host(id: 'saved', name: '原名称', address: 'api.test');
    final repo = await openEditor(tester, host: original);
    await tester.runAsync(() async {
      await repo.save();
      await Directory('${repo.directory.path}/vault.pending').create();
    });
    await tester.enterText(input('名称'), '待保存的名称');
    final dynamic editor = tester.state(find.byType(HostEditor));
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
      for (var i = 0; i < 200 && editor.saving as bool; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(editor.saving, isFalse);
    });
    await tester.pumpAndSettle();
    expect(find.text('保存失败，请检查系统安全存储和磁盘空间'), findsOneWidget);
    expect(tester.widget<TextField>(input('名称')).controller!.text, '待保存的名称');
    expect(repo.host('saved').name, '原名称');
    final reopened = Repository(repo.directory, repo.key);
    await tester.runAsync(reopened.load);
    expect(reopened.host('saved').name, '原名称');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an old editor cannot save after lock and unlock', (
    tester,
  ) async {
    final repo = await openEditor(tester);
    await tester.enterText(input('地址'), 'api.test');
    repo.epoch += 2;
    await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
    await tester.pumpAndSettle();
    expect(repo.hosts, isEmpty);
    expect(find.text('编辑已失效，请关闭窗口后重新打开。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final outcome in ['current', 'locked', 'closed']) {
    testWidgets('a delayed key selection respects the $outcome editor', (
      tester,
    ) async {
      final repo = await openEditor(tester);
      final file = File('${repo.directory.path}/fixture.key');
      const key = 'private-key-fixture-content';
      await tester.runAsync(() => file.writeAsString(key));
      final previous = FilePickerPlatform.instance;
      final picker = _DeferredKeyPicker();
      FilePickerPlatform.instance = picker;
      try {
        await tester.ensureVisible(find.text('选择私钥'));
        await tester.tap(find.text('选择私钥'));
        expect(picker.opened, isTrue);
        if (outcome == 'locked') repo.epoch += 2;
        if (outcome == 'closed') {
          await tester.tap(find.widgetWithText(TextButton, '取消'));
          await tester.pumpAndSettle();
          expect(find.byType(HostEditor), findsNothing);
        }
        await tester.runAsync(() async {
          picker.result.complete([_KeyFile(file)]);
          for (var i = 0; i < 100; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
            if (outcome == 'closed' ||
                find.text('已加载私钥（加密保存）').evaluate().isNotEmpty ||
                find.text('私钥读取失败、超过 1 MiB 或授权已失效').evaluate().isNotEmpty) {
              break;
            }
          }
        });
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(repo.credentials, isEmpty);
        if (outcome == 'current') {
          expect(find.text('已加载私钥（加密保存）'), findsOneWidget);
          await tester.ensureVisible(input('地址'));
          await tester.enterText(input('地址'), 'api.test');
          await tester.runAsync(() async {
            await tester.tap(find.widgetWithText(FilledButton, '保存主机'));
            for (var i = 0; i < 200 && repo.hosts.isEmpty; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
              await tester.pump();
            }
          });
          await tester.pumpAndSettle();
          expect(find.byType(HostEditor), findsNothing);
          final reopened = Repository(repo.directory, repo.key);
          await tester.runAsync(reopened.load);
          expect(
            reopened.credentials[reopened.hosts.single.id]!.privateKey,
            key,
          );
        } else if (outcome == 'locked') {
          expect(find.text('未选择私钥'), findsOneWidget);
          expect(find.text('私钥读取失败、超过 1 MiB 或授权已失效'), findsOneWidget);
        }
        if (outcome != 'current') {
          expect(repo.hosts, isEmpty);
          expect(
            await tester.runAsync(
              () => File('${repo.directory.path}/vault.salp').exists(),
            ),
            isFalse,
          );
        }
      } finally {
        FilePickerPlatform.instance = previous;
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
