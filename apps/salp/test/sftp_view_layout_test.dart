import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/local_browser.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/sftp_view.dart';
import 'package:salp/l10n/localization.dart';

SftpSession newSession() => SftpSession(
  Host(id: 'host', name: 'Host', address: 'example.test', username: 'deploy'),
  local: LocalBrowser()..initialized = true,
);

SftpName fileEntry(String name, int size) => SftpName(
  filename: name,
  longname: '-rw-r--r-- 1 deploy deploy $size Jan 1 $name',
  attr: SftpFileAttrs(size: size),
);

Widget app(SftpSession session) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: salpLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: salpTheme(touch: true),
  home: Scaffold(body: SftpView(session: session)),
);

Future<void> setSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(() => LocaleController.synchronize('zh'));
  testWidgets(
    'large text in a short viewport keeps directory errors and files reachable',
    (tester) async {
      await setSurface(tester, const Size(390, 300));
      final files = newSession();
      addTearDown(files.dispose);
      files.entries = [fileEntry('readme.txt', 42)];
      files.error = '无法读取目标目录，请检查路径与权限（最多 10000 项）。已保留当前列表。';
      files.jobs.add(
        TransferJob('readme.txt', false, (_) async {})
          ..state = TransferState.complete,
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: salpLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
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
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const Key('sftp-file-list'))).height,
        greaterThanOrEqualTo(64),
      );
      await tester.tap(find.byTooltip('查看目录错误'));
      await tester.pumpAndSettle();
      expect(find.text(files.errorText!), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sftp-file-list')), findsOneWidget);
      await tester.tap(find.byTooltip('浏览选项'));
      await tester.pumpAndSettle();
      expect(find.text('上传文件'), findsOneWidget);
      await tester.ensureVisible(find.text('筛选文件'));
      await tester.tap(find.text('筛选文件'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'readme');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('readme.txt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in const [Size(390, 844), Size(800, 600), Size(1440, 900)]) {
    testWidgets('initial workspace has no overflow at '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await setSurface(tester, size);
      final files = newSession();
      addTearDown(files.dispose);
      await tester.pumpWidget(app(files));
      await tester.pump();
      expect(find.text('连接中'), findsOneWidget);
      expect(find.byTooltip('刷新'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('wide toolbar shows labels, compact toolbar keeps tooltips', (
    tester,
  ) async {
    await setSurface(tester, const Size(1440, 900));
    final files = newSession();
    addTearDown(files.dispose);
    await tester.pumpWidget(app(files));
    await tester.pump();
    expect(find.text('新建目录'), findsOneWidget);
    expect(find.text('上传文件'), findsOneWidget);
    expect(find.text('下载所选'), findsOneWidget);
    expect(find.byTooltip('新建目录'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(app(files));
    await tester.pump();
    expect(find.text('新建目录'), findsNothing);
    expect(find.text('上传文件'), findsNothing);
    expect(find.text('下载所选'), findsNothing);
    expect(find.byTooltip('新建目录'), findsOneWidget);
    expect(find.byTooltip('上传文件'), findsOneWidget);
    expect(find.byTooltip('下载所选'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('transfer queue exposes only real cancel and retry actions', (
    tester,
  ) async {
    await setSurface(tester, const Size(390, 844));
    final files = newSession();
    addTearDown(files.dispose);
    final running = TransferJob('upload.bin', true, (_) async {});
    running.state = TransferState.running;
    final failed = TransferJob('download.bin', false, (_) async {});
    failed.state = TransferState.failed;
    files.jobs.addAll([running, failed]);
    await tester.pumpWidget(app(files));
    await tester.pump();
    expect(find.text('传输队列'), findsOneWidget);
    expect(find.byTooltip('取消'), findsOneWidget);
    expect(find.byTooltip('重试'), findsOneWidget);
    expect(find.textContaining('暂停'), findsNothing);
    expect(find.textContaining('继续'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('short touch viewport keeps files visible and bounds queue', (
    tester,
  ) async {
    await setSurface(tester, const Size(390, 300));
    final files = newSession();
    addTearDown(files.dispose);
    files.entries = [
      for (var i = 0; i < 10; i++) fileEntry('report-$i.txt', 1024 + i),
    ];
    final running = TransferJob('upload-1.bin', true, (_) async {});
    running
      ..state = TransferState.running
      ..bytes = 42
      ..total = 100;
    final complete = TransferJob('upload-2.bin', true, (_) async {});
    complete.state = TransferState.complete;
    final failed = TransferJob('download-3.bin', false, (_) async {});
    failed.state = TransferState.failed;
    files.jobs.addAll([running, complete, failed]);
    await tester.pumpWidget(app(files));
    await tester.pump();

    expect(tester.takeException(), isNull);
    final fileList = find.byKey(const Key('sftp-file-list'));
    final queue = find.byKey(const Key('sftp-transfer-queue'));
    final queueList = find.byKey(const Key('sftp-transfer-list'));
    expect(fileList, findsOneWidget);
    expect(queue, findsOneWidget);
    expect(queueList, findsOneWidget);
    expect(tester.getSize(fileList).height, greaterThanOrEqualTo(32));
    final expandedFileHeight = tester.getSize(fileList).height;
    expect(tester.getSize(queue).height, lessThanOrEqualTo(140));
    expect(
      tester.getBottomLeft(fileList).dy,
      lessThanOrEqualTo(tester.getTopLeft(queue).dy),
    );

    await tester.drag(fileList, const Offset(0, -80));
    await tester.pump();
    await tester.drag(queueList, const Offset(0, -80));
    await tester.pump();
    expect(find.byTooltip('取消'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('收起传输队列'));
    await tester.pump();
    expect(find.byKey(const Key('sftp-transfer-list')), findsNothing);
    expect(find.byTooltip('展开传输队列'), findsOneWidget);
    expect(tester.getSize(fileList).height, greaterThan(expandedFileHeight));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'short viewport with error banner keeps files and opens full queue panel',
    (tester) async {
      await setSurface(tester, const Size(390, 300));
      final files = newSession();
      addTearDown(files.dispose);
      files.entries = [
        for (var i = 0; i < 10; i++) fileEntry('report-$i.txt', 1024 + i),
      ];
      files.error = '目录读取失败或超过 10000 项上限';
      final running = TransferJob('upload-1.bin', true, (_) async {});
      running
        ..state = TransferState.running
        ..bytes = 42
        ..total = 100;
      final complete = TransferJob('upload-2.bin', true, (_) async {});
      complete.state = TransferState.complete;
      final failed = TransferJob('download-3.bin', false, (_) async {});
      failed.state = TransferState.failed;
      files.jobs.addAll([running, complete, failed]);
      await tester.pumpWidget(app(files));
      await tester.pump();

      expect(tester.takeException(), isNull);
      final fileList = find.byKey(const Key('sftp-file-list'));
      expect(fileList, findsOneWidget);
      expect(tester.getSize(fileList).height, greaterThanOrEqualTo(32));
      // The inline job list would consume the file region, so the queue keeps
      // only its header and opens a full-height panel on demand.
      expect(find.byKey(const Key('sftp-transfer-list')), findsNothing);
      expect(find.byTooltip('打开传输队列'), findsOneWidget);

      await tester.tap(find.byTooltip('打开传输队列'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('sftp-transfer-panel')), findsOneWidget);
      expect(find.byKey(const Key('sftp-file-list')), findsNothing);
      expect(find.byTooltip('重试'), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('sftp-transfer-list')),
        const Offset(0, -120),
      );
      await tester.pump();
      expect(find.byTooltip('取消'), findsOneWidget);

      await tester.tap(find.byTooltip('取消'));
      await tester.pump();
      expect(running.cancelled, isTrue);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('关闭传输队列'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('sftp-transfer-panel')), findsNothing);
      expect(fileList, findsOneWidget);
      expect(tester.getSize(fileList).height, greaterThanOrEqualTo(32));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('wide layout keeps queue actions and copyable remote path', (
    tester,
  ) async {
    await setSurface(tester, const Size(1440, 900));
    final files = newSession();
    addTearDown(files.dispose);
    const path = '/srv/releases/2026.11/build';
    files.path = Uint8List.fromList(utf8.encode(path));
    final running = TransferJob('upload-1.bin', true, (_) async {});
    running
      ..state = TransferState.running
      ..bytes = 10
      ..total = 100;
    final failed = TransferJob('download-2.bin', false, (_) async {});
    failed.state = TransferState.failed;
    final complete = TransferJob('upload-3.bin', true, (_) async {});
    complete.state = TransferState.complete;
    final completeAgain = TransferJob('download-4.bin', false, (_) async {});
    completeAgain.state = TransferState.complete;
    files.jobs.addAll([failed, complete, completeAgain, running]);

    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(app(files));
    await tester.pump();
    expect(find.text(path), findsOneWidget);
    expect(find.byTooltip('复制远端路径'), findsOneWidget);
    expect(find.byTooltip('取消'), findsOneWidget);
    expect(find.byTooltip('重试'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('sftp-transfer-queue'))).height,
      greaterThan(140),
    );
    await tester.tap(find.byTooltip('复制远端路径'));
    await tester.pump();
    expect(copied, path);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'ultra compact toolbar keeps path copy reachable without overflow',
    (tester) async {
      const path = '/srv/releases/2026.11/build-artifacts/linux-x86_64';
      for (final width in const [234.0, 220.0]) {
        await setSurface(tester, Size(width, 600));
        final files = newSession();
        addTearDown(files.dispose);
        files.path = Uint8List.fromList(utf8.encode(path));
        files.entries = [fileEntry('report.txt', 2048)];

        String? copied;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        await tester.pumpWidget(app(files));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('复制远端路径'), findsOneWidget);
        expect(find.byTooltip('刷新'), findsOneWidget);
        final copyRect = tester.getRect(find.byTooltip('复制远端路径'));
        expect(copyRect.left, greaterThanOrEqualTo(0));
        expect(copyRect.right, lessThanOrEqualTo(width));

        await tester.tap(find.byTooltip('复制远端路径'));
        await tester.pump();
        expect(copied, path);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('empty remote path displays and copies as root', (tester) async {
    await setSurface(tester, const Size(390, 844));
    final files = newSession();
    addTearDown(files.dispose);
    files.path = Uint8List(0);

    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(app(files));
    await tester.pump();
    expect(find.text('/'), findsOneWidget);
    await tester.tap(find.byTooltip('复制远端路径'));
    await tester.pump();
    expect(copied, '/');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('file rows expose selected tonal background and icon container', (
    tester,
  ) async {
    await setSurface(tester, const Size(390, 844));
    final files = newSession();
    addTearDown(files.dispose);
    files.entries = [
      SftpName(
        filename: 'report.txt',
        longname: '-rw-r--r-- 1 deploy deploy 2048 Jan 1 report.txt',
        attr: SftpFileAttrs(size: 2048),
      ),
    ];
    await tester.pumpWidget(app(files));
    await tester.pump();
    expect(find.text('report.txt'), findsOneWidget);
    expect(find.textContaining('2.0 KiB'), findsOneWidget);
    final checkbox = find.byType(Checkbox).first;
    await tester.tap(checkbox);
    await tester.pump();
    expect(tester.widget<Checkbox>(checkbox).value, isTrue);
    final selected = tester
        .widgetList<Material>(find.byType(Material))
        .where(
          (material) =>
              material.color ==
              salpTheme().colorScheme.primaryContainer.withValues(
                alpha: SalpTokens.selectionAlpha,
              ),
        );
    expect(selected, isNotEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
