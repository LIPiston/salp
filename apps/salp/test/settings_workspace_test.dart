import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/mcp.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/mcp_dialog.dart';
import 'package:salp/ui/split_pane.dart';
import 'package:salp/ui/workbench.dart';
import 'package:xterm/xterm.dart';

import 'workspace_navigation.dart';

class HeldSettingsRepository extends Repository {
  HeldSettingsRepository(super.directory, super.key);
  final release = Completer<void>();
  @override
  Future<void> update(
    void Function(Repository) change, {
    int? authority,
    void Function()? authorize,
  }) async {
    await release.future;
    await super.update(change, authority: authority, authorize: authorize);
  }
}

Future<Repository> setup(
  WidgetTester tester, {
  Repository Function(Directory)? create,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.localesTestValue = const [
    Locale('zh'),
    Locale('en'),
  ];
  addTearDown(() {
    tester.platformDispatcher.localesTestValue = const [
      Locale('zh'),
      Locale('en'),
    ];
  });
  final dir = Directory.systemTemp.createTempSync('salp-settings-workspace-');
  addTearDown(() => dir.deleteSync(recursive: true));
  final repo = create?.call(dir) ?? Repository(dir, Uint8List(32));
  await tester.pumpWidget(SalpRepositoryApp(repository: repo));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets(
    'background terminal output cannot take focus from a font draft',
    (tester) async {
      await setup(tester);
      await openLocal(tester);
      final dynamic workbench = tester.state(find.byType(Workbench));
      final session = workbench.tabs.first.terminal;
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('ui-font-family')), 'Draft');
      final editor = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('ui-font-family')),
          matching: find.byType(EditableText),
        ),
      );
      expect(editor.focusNode.hasFocus, isTrue);
      session.terminal.write('background output\r\n');
      await tester.pump();
      for (final focus in tester.widgetList<Focus>(
        find.descendant(
          of: find.byType(TerminalView, skipOffstage: false),
          matching: find.byType(Focus, skipOffstage: false),
        ),
      )) {
        focus.focusNode?.requestFocus();
      }
      await tester.pump();
      expect(editor.focusNode.hasFocus, isTrue);
      await tester.enterText(
        find.byKey(const Key('ui-font-family')),
        'Draft 中文',
      );
      expect(editor.controller.text, 'Draft 中文');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'closing settings returns to overview when its original session is gone',
    (tester) async {
      await setup(tester);
      await openLocal(tester);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('关闭会话'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-panel')), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-tab-close')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-tab')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      expect(find.byKey(const Key('settings-tab')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'closing dirty fonts asks and discarding leaves saved values intact',
    (tester) async {
      final repo = await setup(tester);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('ui-font-family')),
        'Draft Sans',
      );
      await tester.pump();
      expect(find.text('尚未保存'), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-tab-close')));
      await tester.pumpAndSettle();
      expect(find.text('继续编辑'), findsOneWidget);
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('ui-font-family')))
            .controller!
            .text,
        'Draft Sans',
      );
      await tester.tap(find.byKey(const Key('settings-tab-close')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('放弃未提交内容'));
      await tester.pumpAndSettle();
      expect(repo.appearance.value.uiFontFamily, isNull);
      expect(find.byKey(const Key('settings-tab')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('save and close persists both font drafts', (tester) async {
    final repo = await setup(tester);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('ui-font-family')),
      'Draft Sans',
    );
    await tester.tap(find.byKey(const Key('settings-section-terminal')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('terminal-font-family')),
      'Draft Mono',
    );
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('保存并关闭'));
      for (
        var i = 0;
        i < 100 && repo.appearance.value.terminalFontFamily == null;
        i++
      ) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(repo.appearance.value.uiFontFamily, 'Draft Sans');
    expect(repo.appearance.value.terminalFontFamily, 'Draft Mono');
    expect(find.byKey(const Key('settings-tab')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('close waits for a pending write and stays open on failure', (
    tester,
  ) async {
    final repo = await setup(
      tester,
      create: (dir) => HeldSettingsRepository(dir, Uint8List(32)),
    ) as HeldSettingsRepository;
    Directory('${repo.directory.path}/vault.salp').createSync();
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('ui-font-size-increase')));
    await tester.tap(find.byKey(const Key('ui-font-size-increase')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-panel')), findsOneWidget);
    await tester.runAsync(() async {
      repo.release.complete();
      for (
        var i = 0;
        i < 100 && find.textContaining('未保存').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-panel')), findsOneWidget);
    expect(find.textContaining('未保存'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('settings is one workspace tab and returns to host library', (
    tester,
  ) async {
    await setup(tester);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-tab')), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byKey(const Key('ui-font-family')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-tab')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-tab-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-tab')), findsNothing);
    expect(find.byKey(const Key('host-overview')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'embedded MCP keeps only the settings tab close on wide layouts',
    (tester) async {
      await setup(tester);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-section-mcp')));
      await tester.pumpAndSettle();

      expect(find.byType(McpDialog), findsOneWidget);
      expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
      expect(find.text('管理 MCP 服务与客户端'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(McpDialog),
          matching: find.text(appStrings.mcpClose),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('settings-tab-close')), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-tab-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-tab')), findsNothing);
      expect(find.byKey(const Key('settings-panel')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'compact MCP entry opens embedded content without a category step',
    (tester) async {
      await setup(tester);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-panel')), findsOneWidget);
      expect(
        find.byKey(const Key('settings-section-appearance')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('settings-section-mcp')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
      await tester.tap(find.byTooltip('返回设置分类'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings-section-appearance')),
        findsOneWidget,
      );

      final dynamic state = tester.state(find.byType(Workbench));
      state.mcpSettings();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mcp-service-switch')), findsOneWidget);
      expect(
        find.byKey(const Key('settings-section-appearance')),
        findsNothing,
      );
      expect(find.byType(Dialog), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('client management hides again after leaving the MCP section', (
    tester,
  ) async {
    await setup(
      tester,
      create: (dir) =>
          Repository(dir, Uint8List(32))
            ..mcpAgents.add(McpAgent.create('private-agent', []).toJson()),
    );
    await tester.tap(find.byKey(const Key('settings-open-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-mcp')));
    await tester.pumpAndSettle();
    expect(find.text('private-agent'), findsNothing);
    final unlock = find.byKey(const Key('mcp-unlock-clients'));
    await tester.ensureVisible(unlock);
    await tester.pumpAndSettle();
    await tester.tap(unlock);
    await tester.pumpAndSettle();
    expect(find.text('private-agent'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-section-general')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-section-mcp')));
    await tester.pumpAndSettle();
    expect(find.text('private-agent'), findsNothing);
    expect(find.byKey(const Key('mcp-unlock-clients')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'settings keeps terminal output, split and draft across tab switches',
    (tester) async {
      await setup(tester);
      await openLocal(tester);
      await openLocal(tester);
      await tester.tap(find.byTooltip('切换分屏'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SimpleDialogOption).first);
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      final session = workbench.tabs[1].terminal;
      session.terminal.write('preserved output');
      final split = workbench.split;
      final terminalViews = tester
          .widgetList<TerminalView>(find.byType(TerminalView))
          .map((view) => view.terminal)
          .toList();
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('切换分屏'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('ui-font-family')),
        'Draft Sans',
      );
      await tester.tap(find.byKey(const Key('session-tab-1')));
      await tester.pumpAndSettle();
      expect(find.byType(SplitPane), findsOneWidget);
      expect(workbench.split, split);
      expect(workbench.tabs[1].terminal, same(session));
      expect(
        tester
            .widgetList<TerminalView>(find.byType(TerminalView))
            .map((view) => view.terminal),
        terminalViews,
      );
      await tester.tap(find.byKey(const Key('settings-tab-select')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('ui-font-family')))
            .controller!
            .text,
        'Draft Sans',
      );
      await tester.enterText(find.byKey(const Key('ui-font-family')), '');
      await tester.tap(find.byKey(const Key('settings-tab-close')));
      await tester.pumpAndSettle();
      expect(find.byType(SplitPane), findsOneWidget);
      expect(workbench.split, split);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'OS lock destroys settings draft and reopening reads saved data',
    (tester) async {
      final repo = await setup(tester);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('ui-font-family')),
        'Discard me',
      );
      for (final method in ['lock', 'unlock']) {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'dev.salp/session-lock',
          const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
          (_) {},
        );
        await tester.pumpAndSettle();
      }
      expect(repo.locked, isFalse);
      expect(find.byKey(const Key('settings-tab')), findsNothing);
      await tester.tap(find.byKey(const Key('settings-open-button')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('ui-font-family')))
            .controller!
            .text,
        '',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
