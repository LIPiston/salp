import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/known_hosts_import.dart';

const _ed25519Blob =
    'AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const _otherEd25519Blob =
    'AAAAC3NzaC1lZDI1NTE5AAAAIAEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEB';
const _ed25519Fingerprint =
    'SHA256:kmYcvdi2GkPeWxB6XLjrZB8JHsy2Hm8luHMFp9GMvqk';

void main() {
  test('parses plain and non-default-port host columns with SHA256 pins', () {
    final result = KnownHostsImport.parse('''
# managed by ssh-keyscan
example.test ssh-ed25519 $_ed25519Blob comment
[example.test]:2222 ssh-ed25519 $_ed25519Blob
alpha.test,beta.test ssh-ed25519 $_ed25519Blob
''');

    expect(result.entries.map((entry) => entry.endpoint).toList(), [
      '[example.test]:22',
      '[example.test]:2222',
      '[alpha.test]:22',
      '[beta.test]:22',
    ]);
    expect(result.entries.map((entry) => entry.pin).toSet(), {
      'ssh-ed25519 $_ed25519Fingerprint',
    });
    expect(result.skipped, 1);
  });

  test(
    'reports endpoint conflicts without silently replacing existing pins',
    () {
      final current = KnownHostsImport.parse('''
example.test ssh-ed25519 $_ed25519Blob
''');
      final conflict = KnownHostsImport.parse('''
example.test ssh-ed25519 $_otherEd25519Blob
''');

      expect(current.entries.single.endpoint, '[example.test]:22');
      expect(conflict.entries.single.endpoint, '[example.test]:22');
      expect(conflict.entries.single.pin, isNot(current.entries.single.pin));
    },
  );

  test('rejects malformed key blobs and unsafe hostname patterns', () {
    final result = KnownHostsImport.parse('''
*.example.test ssh-ed25519 $_ed25519Blob
|1|hashed-host ssh-ed25519 $_ed25519Blob
@cert-authority example.test ssh-ed25519 $_ed25519Blob
bad.example.test ssh-ed25519 not-base64
bad.example.test unsupported-algorithm $_ed25519Blob
''');

    expect(result.entries, isEmpty);
    expect(result.skipped, 5);
  });

  test('reads a bounded UTF-8 known_hosts file', () async {
    final directory = await Directory.systemTemp.createTemp('salp-known-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/known_hosts');
    await file.writeAsString('example.test ssh-ed25519 $_ed25519Blob\n');

    final result = await KnownHostsImport.read(file.openRead());
    expect(result.entries.single.endpoint, '[example.test]:22');
    await expectLater(
      KnownHostsImport.read(
        Stream<List<int>>.value(List.filled(KnownHostsImport.maxBytes + 1, 65)),
      ),
      throwsFormatException,
    );
  });

  test(
    'absolute DNS endpoints preserve the resolver dot across export and import',
    () {
      final entry = KnownHostsImport.parse(
        'localhost. ssh-ed25519 $_ed25519Blob',
      ).entries.single;
      final exported = KnownHostsExport.create(
        [entry.endpoint],
        {entry.endpoint: entry.pin},
        {entry.endpoint: entry.publicKey},
      );
      expect(exported.skipped, 0);
      expect(
        KnownHostsImport.parse(exported.text).entries.single.endpoint,
        '[localhost.]:22',
      );
    },
  );
}
