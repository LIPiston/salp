import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/l10n/localization.dart';

import 'support/sftp_fixture.dart';

final class PausedUpload extends PlatformFile {
  PausedUpload(this.resume);
  final Completer<void> resume;
  @override
  String get name => 'paused.txt';
  @override
  Uri get uri => Uri.file('/fixture/paused.txt');
  @override
  int? lengthSync() => 10;
  @override
  Future<int?> length() async => 10;
  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield Uint8List.fromList(utf8.encode('first'));
    await resume.future;
    yield Uint8List.fromList(utf8.encode('last!'));
  }

  @override
  Future<Uint8List> readAsBytes() async =>
      Uint8List.fromList(utf8.encode('firstlast!'));
  @override
  Never get xFile => throw UnimplementedError();
}

Future<void> waitFor(bool Function() ready) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!ready() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ready(), isTrue);
}

void main() {
  final fixture = Platform.environment['SALP_SSH_FIXTURE'];
  group(
    'SFTP connection recovery',
    skip: fixture == null ? 'Run tool/verify_ssh.py' : false,
    () {
      late SftpFixture env;
      late SftpSession files;
      Future<void> connect() =>
          files.open(env.repo, (_, _, _, _) async => false, (_) async => null);
      setUp(() async {
        env = await SftpFixture.create(fixture!);
        files = SftpSession(env.host);
        await connect();
        await files.goTo(env.remote);
      });
      tearDown(() async {
        await files.close();
        await env.close();
      });

      test(
        'idle socket loss disables actions and retains the last directory',
        () async {
          final oldAction = files.captureAction();
          env.gate.disconnect();
          await waitFor(() => !files.available);
          expect(files.phase, SftpPhase.disconnected);
          expect(utf8.decode(files.path), env.remote);
          expect(files.entries.single.filename, 'readme.txt');
          expect(oldAction, throwsStateError);
        },
      );

      test(
        'subsystem closure is detected even while SSH remains alive',
        () async {
          await files.client!.close();
          await waitFor(() => !files.available);
          expect(files.phase, SftpPhase.disconnected);
        },
      );

      test('reconnecting rereads the original directory and invalidates old actions', () async {
        final oldAction = files.captureAction();
        env.gate.disconnect();
        await files.connection!.client.done;
        await File('${env.remote}/fresh.txt').writeAsString('fresh');
        files.browser.query = 'read';
        await connect();
        expect(files.available, isTrue);
        expect(utf8.decode(files.path), env.remote);
        expect(
          files.entries.map((entry) => entry.filename),
          contains('fresh.txt'),
        );
        expect(files.browser.query, 'read');
        expect(oldAction, throwsStateError);
      });

      test(
        'simultaneous reconnect requests open only one new transport',
        () async {
          env.gate.disconnect();
          await files.connection!.client.done;
          final accepted = env.gate.accepted;
          await Future.wait([connect(), connect()]);
          expect(env.gate.accepted - accepted, 1);
          expect(files.available, isTrue);
        },
      );

      test(
        'an initial connection failure can be retried in the same session',
        () async {
          await files.close();
          files = SftpSession(env.host);
          env.gate.rejectConnections = true;
          await connect();
          expect(files.available, isFalse);
          expect(files.phase, SftpPhase.connectFailed);
          expect(files.connecting, isFalse);
          env.gate.rejectConnections = false;
          await connect();
          expect(files.available, isTrue);
          expect(files.directoryReady, isTrue);
          expect(files.phase, SftpPhase.connected);
        },
      );

      test('an unreadable restored directory stays read-only until navigation succeeds', () async {
        env.gate.disconnect();
        await files.connection!.client.done;
        await Directory(env.remote).delete(recursive: true);
        await connect();
        expect(files.available, isTrue);
        expect(utf8.decode(files.path), env.remote);
        expect(files.error, isNotNull);
        expect(files.captureAction, throwsStateError);
        await files.goHome();
        expect(files.error, isNull);
        expect(files.captureAction(), returnsNormally);
      });

      test('changed host destination cannot receive old file tasks', () async {
        env.gate.disconnect();
        await files.connection!.client.done;
        final accepted = env.gate.accepted;
        env.repo.hosts[0] = Host.fromJson({
          ...env.host.toJson(),
          'address': 'changed.invalid',
        });
        await connect();
        expect(files.available, isFalse);
        expect(env.gate.accepted, accepted);
        expect(
          files.errorText,
          contains(appStrings.filesErrorHostConfigChanged),
        );
      });

      test('an upload paused in its local source cannot commit through a new connection', () async {
        final release = Completer<void>();
        addTearDown(() {
          if (!release.isCompleted) release.complete();
        });
        files.upload(PausedUpload(release), (_) async => ConflictChoice.skip);
        await waitFor(() => files.jobs.single.bytes == 5);
        env.gate.disconnect();
        await files.connection!.client.done;
        await connect();
        release.complete();
        await waitFor(() => files.canRetry(files.jobs.single));
        expect(await File('${env.remote}/paused.txt').exists(), isFalse);
        files.retry(files.jobs.single);
        await waitFor(() => files.jobs.single.state == TransferState.complete);
        expect(
          await File('${env.remote}/paused.txt').readAsString(),
          'firstlast!',
        );
      });

      test('a broken download cleans its local partial and retries only on request', () async {
        final content = List<int>.generate(262144, (i) => i % 251);
        await File('${env.remote}/large.bin').writeAsBytes(content);
        await files.goTo(env.remote);
        var interrupted = false;
        void disconnect() {
          if (!interrupted &&
              files.jobs.isNotEmpty &&
              files.jobs.single.bytes > 0) {
            interrupted = true;
            env.gate.disconnect();
          }
        }

        files.addListener(disconnect);
        files.download(
          files.entries.singleWhere((e) => e.filename == 'large.bin'),
          env.local,
          (_) async => ConflictChoice.skip,
        );
        await waitFor(() => interrupted && !files.available);
        files.removeListener(disconnect);
        await connect();
        await waitFor(() => files.canRetry(files.jobs.single));
        expect(await Directory(env.local).list().length, 0);
        files.retry(files.jobs.single);
        await waitFor(() => files.jobs.single.state == TransferState.complete);
        expect(await File('${env.local}/large.bin').readAsBytes(), content);
      });

      test(
        'ten outages preserve the directory and reject every previous action',
        () async {
          for (var i = 0; i < 10; i++) {
            final action = files.captureAction();
            env.gate.disconnect();
            await files.connection!.client.done;
            await connect();
            expect(files.available, isTrue);
            expect(utf8.decode(files.path), env.remote);
            expect(action, throwsStateError);
          }
          expect(env.gate.accepted, 11);
        },
      );

      test(
        'local upload uses the remote directory captured when queued',
        () async {
          final local = await Directory('${env.root.path}/upload-source')
              .create();
          await File('${local.path}/capture.txt').writeAsString('capture');
          await files.local.open(local.path);
          final source = files.local.entries.singleWhere(
            (entry) => entry.name == 'capture.txt',
          );
          final other = await Directory('${env.root.path}/remote-two').create();
          await files.goTo(env.remote);
          files.uploadLocal(source, (_) async => ConflictChoice.skip);
          await files.goTo(other.path);
          await waitFor(
            () => files.jobs.any(
              (job) =>
                  job.name == 'capture.txt' &&
                  job.state == TransferState.complete,
            ),
          );
          expect(
            await File('${env.remote}/capture.txt').readAsString(),
            'capture',
          );
          expect(await File('${other.path}/capture.txt').exists(), isFalse);
        },
      );

      test(
        'an upload source replaced by a symlink fails before execution',
        () async {
          final local = await Directory('${env.root.path}/symlink-source')
              .create();
          final sourceFile = File('${local.path}/symlink-source.txt');
          await sourceFile.writeAsString('original');
          await files.local.open(local.path);
          final source = files.local.entries.singleWhere(
            (entry) => entry.name == 'symlink-source.txt',
          );
          final release = Completer<void>();
          addTearDown(() {
            if (!release.isCompleted) release.complete();
          });
          files.upload(PausedUpload(release), (_) async => ConflictChoice.skip);
          await waitFor(() => files.jobs.any((job) => job.bytes == 5));
          files.uploadLocal(source, (_) async => ConflictChoice.skip);
          final secret = File('${env.root.path}/secret.txt');
          await secret.writeAsString('secret');
          await sourceFile.delete();
          await Link(source.path).create(secret.path);
          release.complete();
          await waitFor(
            () => files.jobs.any(
              (job) =>
                  job.name == 'symlink-source.txt' &&
                  job.state != TransferState.queued &&
                  job.state != TransferState.running,
            ),
          );
          final job = files.jobs.singleWhere(
            (job) => job.name == 'symlink-source.txt',
          );
          expect(job.state, TransferState.failed);
          expect(
            await File('${env.remote}/symlink-source.txt').exists(),
            isFalse,
          );
        },
      );

      test(
        'download writes into the local directory captured when queued',
        () async {
          final first = await Directory('${env.root.path}/download-target-a')
              .create();
          final second = await Directory('${env.root.path}/download-target-b')
              .create();
          await File('${first.path}/readme.txt').writeAsString('keep-local');
          await files.goTo(env.remote);
          final entry = files.entries.singleWhere(
            (entry) => remoteLabel(entry.filenameBytes) == 'readme.txt',
          );
          final release = Completer<ConflictChoice>();
          final prompted = Completer<void>();
          files.download(entry, first.path, (_) {
            prompted.complete();
            return release.future;
          });
          await prompted.future;
          await files.local.open(second.path);
          release.complete(ConflictChoice.keepBoth);
          await waitFor(
            () => files.jobs.any(
              (job) =>
                  job.name == 'readme.txt' &&
                  job.state == TransferState.complete,
            ),
          );
          expect(
            await File('${first.path}/readme.txt').readAsString(),
            'keep-local',
          );
          expect(
            Directory(first.path)
                .listSync()
                .whereType<File>()
                .where((file) => file.path.contains('.copy-')),
            hasLength(1),
          );
          expect(await Directory(second.path).list().isEmpty, isTrue);
        },
      );

      test(
        'queued downloads never restart automatically after reconnection',
        () async {
          final release = Completer<ConflictChoice>();
          final prompted = Completer<void>();
          final entry = files.entries.single;
          await File('${env.local}/readme.txt').writeAsString('keep-local');
          files.download(entry, env.local, (_) {
            prompted.complete();
            return release.future;
          });
          await prompted.future;
          files.download(
            entry,
            env.local,
            (_) async => ConflictChoice.keepBoth,
          );
          env.gate.disconnect();
          await files.connection!.client.done;
          await connect();
          release.complete(ConflictChoice.keepBoth);
          await waitFor(
            () => files.jobs.every(
              (job) =>
                  job.state != TransferState.queued &&
                  job.state != TransferState.running,
            ),
          );
          expect(await Directory(env.local).list().length, 1);
          expect(
            await File('${env.local}/readme.txt').readAsString(),
            'keep-local',
          );
          expect(
            files.jobs.every((job) => job.state == TransferState.failed),
            isTrue,
          );
          files.retry(files.jobs.last);
          await waitFor(() => files.jobs.last.state == TransferState.complete);
          expect(await Directory(env.local).list().length, 2);
        },
      );

      for (final interruption in ['lock', 'close']) {
        test(
          '$interruption during reconnect cannot install a new connection',
          () async {
            env.gate.disconnect();
            await files.connection!.client.done;
            final connecting = connect();
            if (interruption == 'lock') {
              files.setLocked(true);
              files.setLocked(false);
            } else {
              await files.close();
            }
            await connecting;
            expect(files.available, isFalse);
          },
        );
      }
    },
  );
}
