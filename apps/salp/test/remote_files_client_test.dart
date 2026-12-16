import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/remote_files.dart';

void main() {
  for (final (protocol, url, listing) in [
    (
      RemoteFileProtocol.ftp,
      'ftp://demo.invalid/data',
      'type=cdir; .\ntype=file;size=45; hello world.txt\r\n',
    ),
    (
      RemoteFileProtocol.smb,
      'smb://demo.invalid/data',
      '  hello world.txt        A     45 Wed Dec 16 12:13:00 2026',
    ),
    (
      RemoteFileProtocol.webdav,
      'https://demo.invalid/data',
      '''<multistatus xmlns="DAV:"><response><href>/data/hello%20world.txt</href><propstat><prop><getcontentlength>45</getcontentlength></prop><status>HTTP/1.1 200 OK</status></propstat></response></multistatus>''',
    ),
  ]) {
    test(
      '$protocol reads directory entries and keeps authentication out of arguments',
      () async {
        final client = ProcessRemoteFileClient(
          RemoteFileConnection(protocol, url, 'tester', 'fixture-pass'),
          runner: (exe, args, input) async {
            expect(args.join(' '), isNot(contains('fixture-pass')));
            expect(input, contains('fixture-pass'));
            return ProcessResult(1, 0, listing, '');
          },
        );
        final entry = (await client.list([])).single;
        expect(entry.name, 'hello world.txt');
        expect(entry.size, 45);
        expect(entry.directory, isFalse);
        await expectLater(client.list(['..']), throwsA(isA<FormatException>()));
      },
      skip: Platform.isWindows && protocol == RemoteFileProtocol.smb,
    );
  }
}
