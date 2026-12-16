import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/appearance.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/main.dart';
import 'package:salp/ui/workbench.dart';

import 'daily_ssh_visual_test.dart' show shot, until, UiRecording;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  testWidgets(
    'script cards retain drafts, persist encrypted edits and paste only to the selected SSH terminal',
    (tester) async {
      final config =
          jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
      final directory = await Directory.systemTemp.createTemp(
        'salp-scripts-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repo = Repository(directory, Uint8List(32));
      repo.appearance.value = const AppearanceSettings(
        preset: AppearancePreset.termiusBlueGray,
        language: 'zh',
      );
      for (final id in ['first', 'second']) {
        final host = Host(
          id: id,
          name: id == 'first' ? '开发终端 A' : '开发终端 B',
          address: '127.0.0.1',
          port: config['port'] as int,
          username: config['username'] as String,
        );
        repo.hosts.add(host);
        repo.credentials[id] = Credential(
          privateKey: await File('$fixture/client_key').readAsString(),
        );
        repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
      }
      repo.snippets.addAll({
        'ops/health': 'uptime && df -h',
        'ops/services': 'systemctl --failed',
        'deploy/revision': 'git rev-parse --short HEAD',
        'logs/recent': 'journalctl -n 50 --no-pager',
      });
      await repo.save();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: SalpRepositoryApp(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      final dynamic workbench = tester.state(find.byType(Workbench));
      for (final id in ['first', 'second']) {
        await tester.tap(find.byKey(Key('host-inspect-$id')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('host-detail-connect')));
        final count = id == 'first' ? 1 : 2;
        await until(
          tester,
          () =>
              workbench.tabs.length == count &&
              workbench.tabs.last.terminal.connected as bool,
        );
        await tester.tap(find.byKey(const Key('library-tab')));
        await tester.pumpAndSettle();
      }
      final first = workbench.tabs.first.terminal as TerminalSession;
      final second = workbench.tabs.last.terminal as TerminalSession;
      // Use plain shell input, with bracketed paste disabled, so this proves the
      // application did not append Enter rather than relying on shell paste mode.
      await first.send(
        "export PS1='SCRIPT_READY> '; printf '\\033[?2004lSCRIPT_%s\\n' READY\n",
      );
      await second.send(
        "export PS1='OTHER_READY> '; printf 'OTHER_%s\\n' READY\n",
      );
      await until(
        tester,
        () =>
            first.terminal.buffer.getText().contains('SCRIPT_READY') &&
            second.terminal.buffer.getText().contains('OTHER_READY'),
      );
      await tester.tap(find.byKey(const Key('library-nav-scripts')));
      await tester.pumpAndSettle();
      final evidence = Platform.environment['SALP_UI_EVIDENCE'];
      if (evidence != null) await Directory(evidence).create(recursive: true);
      UiRecording? recording = evidence == null
          ? null
          : await UiRecording.start(root, '$evidence/scripts-workflow.mp4');
      addTearDown(() async => recording?.stop());
      await shot(tester, root, 'scripts-cards');
      await tester.enterText(find.byKey(const Key('script-search')), 'health');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('script-card-ops/services')),
        findsNothing,
      );
      await tester.enterText(find.byKey(const Key('script-search')), '');
      await tester.tap(find.byKey(const Key('script-new')));
      await tester.pumpAndSettle();
      final marker = File('${directory.path}/pasted-marker');
      final command = "printf SCRIPT_TARGET_OK > '${marker.path}'";
      await tester.enterText(
        find.byKey(const Key('script-name')),
        'ops/write-marker',
      );
      await tester.enterText(find.byKey(const Key('script-body')), command);
      await tester.tap(find.byKey(const Key('library-nav-hosts')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-nav-scripts')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-body')))
            .controller!
            .text,
        command,
      );
      expect(tester.getSize(find.byKey(const Key('script-editor'))).width, 340);
      await shot(tester, root, 'scripts-editor');
      await tester.tap(find.byKey(const ValueKey('script-card-ops/health')));
      await tester.pumpAndSettle();
      await shot(tester, root, 'scripts-discard');
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-body')))
            .controller!
            .text,
        command,
      );
      final Future<void> back = workbench.navigateBack();
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的脚本？'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      await back;
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await shot(tester, root, 'scripts-zh-390');
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'en',
        ),
      );
      await tester.pumpAndSettle();
      await shot(tester, root, 'scripts-en-390');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('script-body')))
            .controller!
            .text,
        command,
      );
      tester.view.physicalSize = const Size(1280, 800);
      await repo.update(
        (draft) => draft.appearance.value = draft.appearance.value.copyWith(
          language: 'zh',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('script-save')));
      await until(tester, () => repo.snippets['ops/write-marker'] == command);
      await tester.pumpAndSettle();
      final dropdown = find.byType(DropdownButtonFormField<TerminalSession>);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('开发终端 A').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('script-paste')));
      final otherBefore = second.terminal.buffer.getText();
      await tester.tap(find.byKey(const Key('script-paste')));
      await until(
        tester,
        () => first.terminal.buffer.getText().contains('pasted-marker'),
      );
      expect(
        await marker.exists(),
        false,
        reason: 'Pasting must not append Enter',
      );
      expect(second.terminal.buffer.getText(), otherBefore);
      await shot(tester, root, 'scripts-pasted');
      await recording?.stop();
      recording = null;
      debugPrint(
        'SCRIPTS_PASTE_OK real-SSH selected-A B-unchanged no-appended-Enter',
      );
      await first.send('\n');
      await until(tester, () => marker.existsSync());
      expect(await marker.readAsString(), 'SCRIPT_TARGET_OK');
      debugPrint('SCRIPTS_EXEC_OK explicit-Enter writes expected marker');
      await tester.tap(find.byKey(const Key('script-editor-close')));
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的脚本？'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('script-card-ops/write-marker')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('script-name')),
        'ops/marker-renamed',
      );
      await tester.tap(find.byKey(const Key('script-save')));
      await until(
        tester,
        () => repo.snippets.containsKey('ops/marker-renamed'),
      );
      expect(repo.snippets.containsKey('ops/write-marker'), false);
      final loaded = Repository(directory, Uint8List(32));
      await loaded.load();
      expect(loaded.snippets, repo.snippets);
      expect(loaded.syncEntries()['snippet:ops/marker-renamed'], command);
      expect(
        latin1.decode(await File('${directory.path}/vault.salp').readAsBytes()),
        isNot(contains(command)),
      );
      await tester.tap(find.byKey(const Key('script-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(repo.snippets.containsKey('ops/marker-renamed'), true);
      await tester.tap(find.byKey(const Key('script-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await until(
        tester,
        () => !repo.snippets.containsKey('ops/marker-renamed'),
      );
      final deleted = Repository(directory, Uint8List(32));
      await deleted.load();
      expect(deleted.snippets.length, 4);
      expect(tester.takeException(), isNull);
      for (final tab in workbench.tabs.toList()) {
        await tab.close();
      }
      await tester.pumpWidget(const SizedBox());
      debugPrint(
        'SCRIPTS_OK real-UI search new retained-draft discard-cancel zh-en-390-1280 encrypted-reload atomic-rename delete-confirm real-SSH-explicit-target',
      );
    },
    skip: fixture == null,
  );
}
