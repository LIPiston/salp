import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/dialogs.dart';
import 'package:salp/ui/host_bulk_dialog.dart';
import 'package:salp/ui/workbench.dart';

import 'support/localized_app.dart';

Future<Repository> fixture() async {
  final dir = await Directory.systemTemp.createTemp('salp-bulk-defaults-');
  addTearDown(() => dir.delete(recursive: true));
  final repo = Repository(dir, Uint8List(32));
  repo.hosts.addAll([
    Host(
      id: 'a',
      name: 'API with a deliberately long name 客户甲生产环境',
      address: 'a.test',
      group: 'team/prod',
      tags: ['Old'],
      inheritedFields: ['username', 'port', 'protocol'],
    ),
    Host(
      id: 'b',
      name: 'DB',
      address: 'b.test',
      group: 'team/prod',
      username: 'explicit',
      tags: ['old', 'Keep'],
    ),
  ]);
  repo.credentials['a'] = const Credential(password: 'local-secret');
  await repo.save();
  return repo;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> saveDialog(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const Key('host-change-save')));
    for (
      var i = 0;
      i < 300 &&
          find.byKey(const Key('host-change-save')).evaluate().isNotEmpty;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  test('global and nested defaults update inherited hosts, preserve overrides and follow group moves', () async {
    final repo = await fixture();
    await repo.setHostGroupDefaults('', {
      'username': 'global',
      'port': 2200,
    }, repo.epoch);
    await repo.setHostGroupDefaults('team', {
      'username': 'team-user',
    }, repo.epoch);
    await repo.setHostGroupDefaults('team/prod', {'port': 2222}, repo.epoch);
    expect(repo.host('a').username, 'team-user');
    expect(repo.host('a').port, 2222);
    expect(repo.host('b').username, 'explicit');
    expect(repo.host('b').port, 22);
    await repo.bulkEditHosts(
      ['a'],
      username: 'host-user',
      authority: repo.epoch,
    );
    await repo.setHostGroupDefaults('team', {
      'username': 'changed',
    }, repo.epoch);
    expect(repo.host('a').username, 'host-user');
    expect(repo.host('a').inheritedFields, ['port', 'protocol']);
    await repo.relocateHostGroup('team', 'renamed', repo.epoch);
    expect(repo.hostGroupDefaults['renamed/prod'], {'port': 2222});
    expect(repo.hostGroupDefaults.containsKey('team/prod'), isFalse);
    await repo.bulkEditHosts(
      ['a', 'b'],
      group: '',
      addTags: ['New', 'KEEP'],
      removeTags: ['OLD'],
      authority: repo.epoch,
    );
    expect(repo.host('a').port, 2200);
    expect(repo.host('b').port, 22);
    expect(repo.host('a').tags, ['New', 'KEEP']);
    expect(repo.host('b').tags, ['Keep', 'New']);
    expect(repo.credentials['a']!.password, 'local-secret');
    final reopened = Repository(repo.directory, repo.key);
    await reopened.load();
    expect(reopened.host('a').toJson(), repo.host('a').toJson());
    expect(reopened.hostGroupDefaults, repo.hostGroupDefaults);
    await reopened.setHostGroupDefaults('', {}, reopened.epoch);
    expect(reopened.host('a').port, 22);
    expect(reopened.host('a').username, 'host-user');
  });

  test('invalid patches, stale reviews, expired authority and write failures publish nothing', () async {
    final repo = await fixture();
    final file = File('${repo.directory.path}/vault.salp');
    final bytes = await file.readAsBytes();
    final expected = {for (final host in repo.hosts) host.id: host.toJson()};
    await expectLater(
      repo.bulkEditHosts(['a', 'b'], port: 0, authority: repo.epoch),
      throwsFormatException,
    );
    await expectLater(
      repo.bulkEditHosts(
        ['a', 'missing'],
        name: 'partial',
        authority: repo.epoch,
      ),
      throwsStateError,
    );
    for (final values in <Map<String, dynamic>>[
      {'port': '22'},
      {'port': null},
      {'username': 1},
      {'username': ''},
      {'protocol': 'ftp'},
      {'address': 'bad'},
    ]) {
      await expectLater(
        repo.setHostGroupDefaults('', values, repo.epoch),
        throwsFormatException,
      );
    }
    expect(await file.readAsBytes(), bytes);
    expect(repo.host('a').port, 22);
    await repo.bulkEditHosts(
      ['b'],
      name: 'Concurrent change',
      authority: repo.epoch,
    );
    await expectLater(
      repo.bulkEditHosts(
        ['a', 'b'],
        tags: ['reviewed'],
        expected: expected,
        authority: repo.epoch,
      ),
      throwsStateError,
    );
    expect(repo.host('a').tags, ['Old']);
    await repo.setHostGroupDefaults('', {'port': 2224}, repo.epoch);
    await expectLater(
      repo.bulkEditHosts(
        ['a', 'b'],
        name: 'Unexpected',
        expectedDefaults: {},
        authority: repo.epoch,
      ),
      throwsStateError,
    );
    await expectLater(
      repo.setHostGroupDefaults(
        '',
        {'port': 2225},
        repo.epoch,
        expectedDefaults: {},
      ),
      throwsStateError,
    );
    expect(repo.host('a').name, contains('API'));
    expect(repo.hostGroupDefaults[''], {'port': 2224});
    await Directory('${repo.directory.path}/vault.pending').create();
    await expectLater(
      repo.bulkEditHosts(['a', 'b'], tags: [], authority: repo.epoch),
      throwsA(isA<FileSystemException>()),
    );
    expect(repo.host('a').tags, ['Old']);
    final committed = await file.readAsBytes();
    final authority = repo.epoch;
    repo.epoch++;
    await expectLater(
      repo.bulkEditHosts(['a', 'b'], name: 'expired', authority: authority),
      throwsStateError,
    );
    expect(await file.readAsBytes(), committed);
  });

  for (final width in [390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'overview bulk edit reviews and persists at $width dark=$dark',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final repo = (await tester.runAsync(fixture))!;
          await tester.pumpWidget(
            localizedTestApp(
              locale: Locale(dark ? 'zh' : 'en'),
              theme: dark ? ThemeData.dark() : ThemeData.light(),
              home: Workbench(repository: repo),
            ),
          );
          await tester.pumpAndSettle();
          await tapKey(tester, 'host-bulk-select');
          await tapKey(tester, 'host-bulk-check-a');
          await tester.enterText(
            find.byKey(const Key('host-overview-search')),
            'DB',
          );
          await tester.pumpAndSettle();
          await tapKey(tester, 'host-bulk-select-visible');
          await tapKey(tester, 'host-bulk-edit');
          await tapKey(tester, 'host-change-username');
          await tester.enterText(
            find.byKey(const Key('host-change-input-username')),
            'operator',
          );
          await tapKey(tester, 'host-change-tags');
          await tester.enterText(
            find.byKey(const Key('host-change-input-tags')),
            'Reviewed, 数据库',
          );
          await tapKey(tester, 'host-change-review');
          expect(repo.host('a').username, 'root');
          expect(find.textContaining('root → operator'), findsOneWidget);
          expect(find.textContaining('explicit → operator'), findsOneWidget);
          await saveDialog(tester);
          expect(
            repo.hosts.every((host) => host.username == 'operator'),
            isTrue,
          );
          expect(
            repo.hosts.every((host) => host.tags.join(',') == 'Reviewed,数据库'),
            isTrue,
          );
          expect(repo.host('a').inheritedFields, ['port', 'protocol']);
          final reopened = Repository(repo.directory, repo.key);
          await tester.runAsync(reopened.load);
          expect(reopened.host('b').tags, ['Reviewed', '数据库']);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    'defaults dialog and editor inheritance persist per-host overrides',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = (await tester.runAsync(fixture))!;
      await tester.pumpWidget(
        localizedTestApp(
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => showHostDefaultsDialog(context, repo, ''),
                    child: const Text('defaults'),
                  ),
                  TextButton(
                    onPressed: () => showDialog<bool>(
                      context: context,
                      builder: (_) =>
                          HostEditor(repository: repo, host: repo.host('a')),
                    ),
                    child: const Text('editor'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('defaults'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'host-change-username');
      await tester.enterText(
        find.byKey(const Key('host-change-input-username')),
        'global-user',
      );
      await tapKey(tester, 'host-change-review');
      await saveDialog(tester);
      expect(repo.host('a').username, 'global-user');
      expect(repo.host('b').username, 'explicit');
      await tester.tap(find.text('editor'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('host-inherit-username')),
            )
            .value,
        isTrue,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Username'),
        'per-host',
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('host-inherit-username')),
            )
            .value,
        isFalse,
      );
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Save host'));
        for (
          var i = 0;
          i < 300 && find.byType(HostEditor).evaluate().isNotEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(repo.host('a').username, 'per-host');
      await tester.runAsync(
        () => repo.setHostGroupDefaults('', {'username': 'later'}, repo.epoch),
      );
      expect(repo.host('a').username, 'per-host');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'bulk group and tag modes review, cancel and reject stale hosts',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = (await tester.runAsync(fixture))!;
      await tester.pumpWidget(
        localizedTestApp(
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showHostBulkDialog(context, repo, {'a', 'b'}),
                child: const Text('bulk'),
              ),
            ),
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('bulk'));
        await tester.pumpAndSettle();
      }

      await open();
      await tapKey(tester, 'host-change-group');
      await tester.enterText(
        find.byKey(const Key('host-change-input-group')),
        'new/nested',
      );
      await tapKey(tester, 'host-change-port');
      await tester.enterText(
        find.byKey(const Key('host-change-input-port')),
        '2022',
      );
      await tapKey(tester, 'host-change-review');
      expect(find.textContaining('team/prod → new/nested'), findsNWidgets(2));
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(repo.host('a').group, 'team/prod');
      await open();
      await tapKey(tester, 'host-change-group');
      await tester.enterText(
        find.byKey(const Key('host-change-input-group')),
        'new/nested',
      );
      await tapKey(tester, 'host-change-port');
      await tester.enterText(
        find.byKey(const Key('host-change-input-port')),
        '2022',
      );
      await tapKey(tester, 'host-change-tags');
      await tester.enterText(
        find.byKey(const Key('host-change-input-tags')),
        'Added',
      );
      await tapKey(tester, 'host-change-tag-mode');
      await tester.tap(find.text('Add tags').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'host-change-review');
      await saveDialog(tester);
      expect(repo.host('a').group, 'new/nested');
      expect(repo.host('a').port, 2022);
      expect(repo.host('b').port, 2022);
      expect(repo.host('b').tags, ['old', 'Keep', 'Added']);
      await open();
      await tapKey(tester, 'host-change-tags');
      await tester.enterText(
        find.byKey(const Key('host-change-input-tags')),
        'OLD',
      );
      await tapKey(tester, 'host-change-tag-mode');
      await tester.tap(find.text('Remove tags').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'host-change-review');
      await saveDialog(tester);
      expect(repo.host('a').tags, ['Added']);
      expect(repo.host('b').tags, ['Keep', 'Added']);
      await open();
      await tapKey(tester, 'host-change-name');
      await tester.enterText(
        find.byKey(const Key('host-change-input-name')),
        'Reviewed name',
      );
      await tapKey(tester, 'host-change-review');
      await tester.runAsync(
        () => repo.bulkEditHosts(
          ['b'],
          name: 'Concurrent',
          authority: repo.epoch,
        ),
      );
      await saveDialog(tester);
      expect(find.byKey(const Key('host-change-error')), findsOneWidget);
      expect(repo.host('a').name, contains('API'));
      expect(repo.host('b').name, 'Concurrent');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'empty overview exposes global defaults and nested groups expose defaults',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = (await tester.runAsync(fixture))!;
      await tester.runAsync(() => repo.update((draft) => draft.hosts.clear()));
      await tester.pumpWidget(
        localizedTestApp(home: Workbench(repository: repo)),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'host-defaults-menu');
      await tapKey(tester, 'host-global-defaults');
      expect(find.byKey(const Key('host-change-review')), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => repo.createHostGroup('team/prod', repo.epoch),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'host-group-team');
      await tapKey(tester, 'host-group-team/prod');
      await tapKey(tester, 'host-defaults-menu');
      await tapKey(tester, 'host-group-defaults');
      await tapKey(tester, 'host-change-port');
      await tester.enterText(
        find.byKey(const Key('host-change-input-port')),
        '2223',
      );
      await tapKey(tester, 'host-change-review');
      await saveDialog(tester);
      expect(repo.hostGroupDefaults['team/prod'], {'port': 2223});
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'new editor follows nested defaults and can resume inheritance in a narrow dark window',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = (await tester.runAsync(fixture))!;
      await tester.runAsync(() async {
        await repo.setHostGroupDefaults('', {
          'username': 'global',
          'port': 2220,
        }, repo.epoch);
        await repo.setHostGroupDefaults('team', {
          'username': 'nested',
        }, repo.epoch);
        await repo.setHostGroupDefaults('team/prod', {
          'port': 2323,
        }, repo.epoch);
      });
      final key = GlobalKey<HostEditorState>();
      await tester.pumpWidget(
        localizedTestApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: HostEditor(key: key, repository: repo, embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final groupInput = find.widgetWithText(TextField, '分组');
      final usernameInput = find.widgetWithText(TextField, '用户名');
      final portInput = find.widgetWithText(TextField, '端口');
      expect(
        tester.widget<TextField>(usernameInput).controller!.text,
        'global',
      );
      await tester.ensureVisible(groupInput);
      await tester.enterText(groupInput, 'team/prod');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(usernameInput).controller!.text,
        'nested',
      );
      expect(tester.widget<TextField>(portInput).controller!.text, '2323');
      await tester.enterText(usernameInput, 'manual');
      await tester.enterText(groupInput, '');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(usernameInput).controller!.text,
        'manual',
      );
      expect(tester.widget<TextField>(portInput).controller!.text, '2220');
      await tapKey(tester, 'host-inherit-username');
      expect(
        tester.widget<TextField>(usernameInput).controller!.text,
        'global',
      );
      final addressInput = find.widgetWithText(TextField, '地址');
      await tester.ensureVisible(addressInput);
      await tester.enterText(addressInput, 'new.test');
      await tester.runAsync(() => key.currentState!.save());
      await tester.pumpAndSettle();
      final host = repo.hosts.singleWhere((h) => h.address == 'new.test');
      expect(
        host.inheritedFields,
        containsAll(['username', 'port', 'protocol']),
      );
      await tester.runAsync(
        () =>
            repo.setHostGroupDefaults('', {'username': 'updated'}, repo.epoch),
      );
      expect(repo.host(host.id).username, 'updated');
      expect(repo.host(host.id).port, 22);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
