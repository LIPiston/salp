import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/l10n/localization.dart';

void main() {
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  group(
    'SFTP directory navigation',
    skip: fixture == null ? 'Run tool/verify_ssh.py' : false,
    () {
      late SftpSession files;
      late Directory root;
      late Directory vault;
      setUp(() async {
        final config = jsonDecode(
          await File('$fixture/public.json').readAsString(),
        ) as Map;
        root = await Directory(fixture!).createTemp('browser-');
        vault = await Directory(fixture).createTemp('browser-vault-');
        await Directory('${root.path}/子目录').create();
        await File('${root.path}/readme.txt').writeAsString('test');
        final host = Host(
          id: 'browser',
          name: 'Browser',
          address: '127.0.0.1',
          port: config['port'] as int,
          username: config['username'] as String,
        );
        final repo = Repository(vault, Uint8List(32));
        repo.credentials[host.id] = Credential(
          privateKey: await File('$fixture/client_key').readAsString(),
        );
        repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
        files = SftpSession(host);
        await files.open(repo, (_, _, _, _) async => false, (_) async => null);
        await files.list(Uint8List.fromList(utf8.encode(root.path)));
      });
      tearDown(() async {
        await files.close();
        await root.delete(recursive: true);
        await vault.delete(recursive: true);
      });

      test(
        'failed directory navigation preserves the visible directory and files',
        () async {
          await files.list(
            Uint8List.fromList(utf8.encode('${root.path}/missing')),
          );
          expect(files.error, isNotNull);
          expect(utf8.decode(files.path), root.path);
          expect(
            files.entries.map((e) => e.filename),
            containsAll(['readme.txt', '子目录']),
          );
          expect(files.loading, isFalse);
        },
      );
      test('failed local download explains the destination failure', () async {
        final done = Completer<void>();
        files.addListener(() {
          if (!done.isCompleted &&
              files.jobs.isNotEmpty &&
              files.jobs.single.state == TransferState.failed) {
            done.complete();
          }
        });
        files.download(
          files.entries.singleWhere((e) => e.filename == 'readme.txt'),
          '${root.path}/missing-local',
          (_) async => ConflictChoice.skip,
        );
        await done.future.timeout(const Duration(seconds: 5));
        expect(files.jobs.single.errorText, appStrings.filesTransferLocalIo);
        expect(await File('${root.path}/readme.txt').readAsString(), 'test');
      });

      test(
        'download completion receives the committed conflict path only',
        () async {
          final local = await Directory('${root.path}/downloads').create();
          await File('${local.path}/readme.txt').writeAsString('keep existing');
          final opened = Completer<String>();
          files.download(
            files.entries.singleWhere((e) => e.filename == 'readme.txt'),
            local.path,
            (_) async => ConflictChoice.keepBoth,
            onComplete: (path) async {
              expect(await File(path).readAsString(), 'test');
              expect(
                local.listSync().where((f) => f.path.endsWith('.part')),
                isEmpty,
              );
              opened.complete(path);
            },
          );
          final path = await opened.future.timeout(const Duration(seconds: 5));
          expect(path, startsWith('${local.path}/readme.txt.copy-'));
          expect(
            await File('${local.path}/readme.txt').readAsString(),
            'keep existing',
          );
          final failed = Completer<void>();
          var called = false;
          files.addListener(() {
            if (!failed.isCompleted &&
                files.jobs.last.state == TransferState.failed) {
              failed.complete();
            }
          });
          files.download(
            files.entries.singleWhere((e) => e.filename == 'readme.txt'),
            '${local.path}/missing',
            (_) async => ConflictChoice.skip,
            onComplete: (_) async {
              called = true;
            },
          );
          await failed.future.timeout(const Duration(seconds: 5));
          expect(called, isFalse);
        },
      );

      test(
        'returning to a directory never revives an old picker authorization',
        () async {
          final oldAction = files.captureAction();
          await files.list(Uint8List.fromList(utf8.encode('${root.path}/子目录')));
          await files.parent();
          expect(utf8.decode(files.path), root.path);
          expect(oldAction, throwsStateError);
          expect(files.captureAction(), returnsNormally);
        },
      );

      test('same-directory refresh keeps a pending picker valid', () async {
        final action = files.captureAction();
        await files.list(files.path);
        expect(action, returnsNormally);
      });
      test(
        'relative navigation and history ignore failed visits and refresh',
        () async {
          await files.goTo('子目录/../子目录');
          expect(utf8.decode(files.path), '${root.path}/子目录');
          await files.goBack();
          expect(utf8.decode(files.path), root.path);
          expect(files.canGoForward, isTrue);
          await files.goTo('missing');
          expect(utf8.decode(files.path), root.path);
          expect(files.canGoForward, isTrue);
          await files.goForward();
          expect(utf8.decode(files.path), '${root.path}/子目录');
          await files.goBack();
          await files.list(files.path);
          expect(
            files.canGoForward,
            isTrue,
            reason: 'refresh must not create history',
          );
          await files.goTo('..');
          expect(
            files.canGoForward,
            isFalse,
            reason: 'new visits discard the forward branch',
          );
          expect(utf8.decode(files.path), fixture);
        },
      );
      test('only the newest listing wins concurrent navigation', () async {
        await Future.wait([files.goTo('子目录'), files.goTo(root.path)]);
        expect(utf8.decode(files.path), root.path);
        expect(files.entries.any((e) => e.filename == 'readme.txt'), isTrue);
        expect(files.loading, isFalse);
      });
      test(
        'lock during navigation cannot update the directory or history',
        () async {
          final path = List<int>.from(files.path);
          final pending = files.goTo('子目录');
          files.setLocked(true);
          files.setLocked(false);
          await pending;
          expect(files.path, path);
          expect(files.canGoForward, isFalse);
          expect(files.loading, isFalse);
        },
      );
      test(
        'preview cannot appear after leaving and returning to its directory',
        () async {
          final entry = files.entries.singleWhere(
            (e) => e.filename == 'readme.txt',
          );
          final pending = files.preview(entry);
          final rejected = expectLater(pending, throwsStateError);
          await files.goTo('子目录');
          await files.goBack();
          await rejected;
        },
      );
    },
  );
}
