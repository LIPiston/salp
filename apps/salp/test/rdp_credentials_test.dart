import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/rdp.dart';
import 'package:salp/core/repository.dart';

void main() {
  late Directory folder;
  late Repository repo;
  late RdpSession session;
  var certificates = 0;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('salp-rdp-credentials-');
    repo = Repository(folder, Uint8List(32));
    certificates = 0;
  });
  tearDown(() async {
    await session.close();
    await folder.delete(recursive: true);
  });

  RdpSession create({String username = 'windows-user'}) => RdpSession(
    Host(
      id: 'rdp',
      name: 'Windows',
      address: '127.0.0.1',
      port: 3389,
      username: username,
      protocol: Protocol.rdp,
    ),
    verifyCertificate: (_) async {
      certificates++;
      return true;
    },
  );

  test(
    'missing RDP password is requested before connecting; cancel stops open',
    () async {
      session = create();
      var prompts = 0;
      await session.open(repo, (_, _, _, _) async => false, (request) async {
        prompts++;
        expect(request.prompts, hasLength(1));
        expect(request.prompts.single.echo, false);
        return null;
      });
      expect(prompts, 1);
      expect(certificates, 0);
      expect(session.connected, false);
      expect(session.error, contains('取消'));
      expect(await Directory('${folder.path}/rdp').exists(), false);
      expect(repo.credentials, isEmpty);
    },
  );

  test(
    'missing username and password request visible user and hidden secret',
    () async {
      session = create(username: '');
      var prompts = 0;
      await session.open(repo, (_, _, _, _) async => false, (request) async {
        prompts++;
        expect(request.prompts.map((p) => p.echo), [true, false]);
        return null;
      });
      expect(prompts, 1);
      expect(certificates, 0);
    },
  );

  test(
    'locking during the credential prompt cannot start an RDP connection',
    () async {
      session = create();
      final answer = Completer<List<String>?>();
      final requested = Completer<void>();
      final opening = session.open(repo, (_, _, _, _) async => false, (_) {
        requested.complete();
        return answer.future;
      });
      await requested.future.timeout(const Duration(seconds: 2));
      session.setLocked(true);
      answer.complete(['transient-password']);
      await opening;
      expect(certificates, 0);
      expect(session.connected, false);
      expect(await Directory('${folder.path}/rdp').exists(), false);
      expect(repo.credentials, isEmpty);
    },
  );
}
