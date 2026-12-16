import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/core/sftp_trash.dart';

import 'support/sftp_fixture.dart';

class HookStore implements SftpTrashStore {
  HookStore(this.inner);
  final SftpTrashStore inner;
  void Function()? afterStat;
  Future<void> Function(Uint8List, Uint8List)? beforeMove;
  int moves = 0;
  @override
  Future<SftpFileAttrs?> stat(Uint8List path) async {
    final result = await inner.stat(path);
    afterStat?.call();
    return result;
  }

  @override
  Future<List<SftpName>> list(Uint8List path) => inner.list(path);
  @override
  Future<void> mkdir(Uint8List path) => inner.mkdir(path);
  @override
  Future<void> move(Uint8List source, Uint8List target) async {
    moves++;
    await beforeMove?.call(source, target);
    await inner.move(source, target);
  }

  @override
  Future<void> rmdir(Uint8List path) => inner.rmdir(path);
}

void main() {
  final fixturePath = Platform.environment['SALP_SSH_FIXTURE'];
  group(
    'recoverable SFTP trash (loopback OpenSSH)',
    skip: fixturePath == null
        ? 'Run python3 tool/verify_ssh.py test/sftp_trash_test.dart'
        : false,
    () {
      late SftpFixture fixture;
      late SftpSession session;
      late SftpTrash trash;
      setUp(() async {
        fixture = await SftpFixture.create(fixturePath!);
        session = SftpSession(fixture.host);
        await session.open(
          fixture.repo,
          (_, _, _, _) async => false,
          (_) async => null,
        );
        expect(session.available, isTrue, reason: session.errorText);
        await session.goTo(fixture.remote);
        trash = sftpTrashFor(session);
      });
      tearDown(() async {
        await session.close();
        session.dispose();
        await fixture.close();
      });

      test('persists across controllers and restores populated directories and symlinks', () async {
        final tree = await Directory('${fixture.remote}/tree').create();
        await File('${tree.path}/child.txt').writeAsString('nested data');
        await Link('${fixture.remote}/shortcut')
            .create('${tree.path}/child.txt');
        await session.list(session.path);
        for (final entry in session.entries) {
          await trash.trash(entry);
        }
        expect(await File('${fixture.remote}/readme.txt').exists(), isFalse);
        expect(await tree.exists(), isFalse);
        final recovered = sftpTrashFor(
          session,
        ); // No in-memory manifest dependency.
        final items = await recovered.browse();
        expect(items, hasLength(3));
        for (final item in items) {
          await recovered.restore(item);
        }
        expect(
          await File('${tree.path}/child.txt').readAsString(),
          'nested data',
        );
        expect(
          await Link('${fixture.remote}/shortcut').target(),
          '${tree.path}/child.txt',
        );
        expect(
          await File('${fixture.remote}/readme.txt').readAsString(),
          'remote-original',
        );
        expect(await recovered.browse(), isEmpty);
      });

      test('repeated names get distinct slots; restore conflicts retain both versions', () async {
        await trash.trash(session.entries.single);
        await File('${fixture.remote}/readme.txt').writeAsString('new version');
        await session.list(session.path);
        await trash.trash(
          session.entries.firstWhere((e) => e.filename == 'readme.txt'),
        );
        final items = await trash.browse();
        expect(items.map((e) => e.slot).toSet(), hasLength(2));
        await trash.restore(items.first);
        await expectLater(trash.restore(items.last), throwsStateError);
        expect(await trash.browse(), hasLength(1));
        await trash.restore(items.last, name: 'readme-restored.txt');
        final contents = {
          await File('${fixture.remote}/readme.txt').readAsString(),
          await File('${fixture.remote}/readme-restored.txt').readAsString(),
        };
        expect(contents, {'remote-original', 'new version'});
      });

      test('destination appearing after stat is never replaced', () async {
        await trash.trash(session.entries.single);
        final item = (await trash.browse()).single;
        final store = HookStore(SftpClientTrashStore(session.client!));
        store.beforeMove = (_, target) async {
          await File(utf8.decode(target)).writeAsString('racing writer');
        };
        final racing = SftpTrash(
          store: store,
          directory: session.path,
          check: session.captureAction(),
        );
        await expectLater(
          racing.restore(item),
          throwsA(isA<SftpStatusError>()),
        );
        expect(
          await File('${fixture.remote}/readme.txt').readAsString(),
          'racing writer',
        );
        expect(await trash.browse(), hasLength(1));
      });

      test('lock and unlock during an await revoke move and restore', () async {
        final entry = session.entries.single;
        var store = HookStore(SftpClientTrashStore(session.client!));
        var action = SftpTrash(
          store: store,
          directory: session.path,
          check: session.captureAction(),
        );
        store.afterStat = () {
          session.setLocked(true);
          session.setLocked(false);
        };
        await expectLater(action.trash(entry), throwsStateError);
        expect(store.moves, 0);
        expect(await File('${fixture.remote}/readme.txt').exists(), isTrue);
        trash = sftpTrashFor(session);
        await trash.trash(entry);
        final item = (await trash.browse()).single;
        store = HookStore(SftpClientTrashStore(session.client!));
        action = SftpTrash(
          store: store,
          directory: session.path,
          check: session.captureAction(),
        );
        store.afterStat = () {
          session.setLocked(true);
          session.setLocked(false);
        };
        await expectLater(action.restore(item), throwsStateError);
        expect(store.moves, 0);
        expect(await sftpTrashFor(session).browse(), hasLength(1));
      });

      test('navigation invalidates old controls before any mutation', () async {
        final entry = session.entries.single;
        await session.parent();
        await expectLater(trash.trash(entry), throwsStateError);
        expect(await File('${fixture.remote}/readme.txt').exists(), isTrue);
      });

      test(
        'rejects symlink and public recovery roots without moving source',
        () async {
          final other = await Directory('${fixture.root.path}/other').create();
          final link = await Link('${fixture.remote}/${SftpTrash.folder}')
              .create(other.path);
          await expectLater(
            trash.trash(session.entries.single),
            throwsStateError,
          );
          expect(await other.list().toList(), isEmpty);
          await link.delete();
          final root = await Directory(link.path).create();
          await Process.run('chmod', ['777', root.path]);
          await expectLater(
            trash.trash(session.entries.single),
            throwsStateError,
          );
          expect(
            await File('${fixture.remote}/readme.txt').readAsString(),
            'remote-original',
          );
        },
      );

      test(
        'never trashes recovery area or restores traversal/reserved names',
        () async {
          await trash.trash(session.entries.single);
          final item = (await trash.browse()).single;
          for (final name in [
            '../escaped',
            '.',
            '..',
            '',
            '.salp-trash',
            'a/b',
            'a\x00b',
          ]) {
            await expectLater(
              trash.restore(item, name: name),
              throwsA(anything),
            );
          }
          await session.list(session.path);
          await expectLater(
            trash.trash(session.entries.single),
            throwsStateError,
          );
          await session.goTo('${fixture.remote}/.salp-trash');
          final nested = sftpTrashFor(session);
          await expectLater(nested.browse(), throwsStateError);
          expect(await File('${fixture.remote}/readme.txt').exists(), isFalse);
        },
      );

      test(
        'raw filename bytes survive recovery without UTF-8 conversion',
        () async {
          final name = Uint8List.fromList([0x66, 0x80, 0xff]);
          final path = remoteChild(session.path, name);
          final file = await session.client!.open(
            path,
            mode: SftpFileOpenMode.create | SftpFileOpenMode.write,
          );
          await file.writeBytes(Uint8List.fromList([1, 2, 3]));
          await file.close();
          await session.list(session.path);
          final entry = session.entries.firstWhere(
            (e) => e.filenameBytes.contains(0xff),
          );
          await trash.trash(entry);
          final item = (await trash.browse()).single;
          expect(item.entry.filenameBytes, name);
          await trash.restore(item);
          expect((await session.client!.stat(path)).size, 3);
        },
      );

      test('failed server rename keeps source intact and leaves an empty safe slot', () async {
        final store = HookStore(SftpClientTrashStore(session.client!));
        store.beforeMove = (_, _) async =>
            throw StateError('simulated failure');
        final action = SftpTrash(
          store: store,
          directory: session.path,
          check: session.captureAction(),
        );
        await expectLater(
          action.trash(session.entries.single),
          throwsStateError,
        );
        expect(
          await File('${fixture.remote}/readme.txt').readAsString(),
          'remote-original',
        );
        expect(await trash.browse(), isEmpty);
      });
    },
  );
}
