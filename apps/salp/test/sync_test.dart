import 'webdav_fixture.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:salp/core/sync.dart';

void main() {
  setUp(() => HttpOverrides.global = null);
  test('put refuses a server that ignores conditional writes before creating any revision', () async {
    final server = await startWebDavFixture(ignoreConditions: true);
    final client = WebDavClient(
      Uri.parse('http://127.0.0.1:${server.port}/vault'),
      'u',
      'p',
    );
    try {
      await expectLater(
        client.put(Uint8List.fromList([1, 2, 3]), etag: null),
        throwsA(isA<SyncException>()),
      );
      expect(await client.fetch(), isNull);
    } finally {
      client.close();
      await server.close(force: true);
    }
  });
  test('conditional-write capability rejects a server that ignores preconditions without touching vault', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final objects = <String, List<int>>{
      '/vault': [9, 8, 7],
    };
    server.listen((request) async {
      if (request.method == 'PUT') {
        objects[request.uri.path] = await request.fold<List<int>>(
          [],
          (a, b) => a..addAll(b),
        );
        request.response.statusCode = 201;
        request.response.headers.set('etag', '"1"');
      } else if (request.method == 'DELETE') {
        objects.remove(request.uri.path);
        request.response.statusCode = 204;
      }
      await request.response.close();
    });
    final client = WebDavClient(
      Uri.parse('http://127.0.0.1:${server.port}/vault'),
      'u',
      'p',
    );
    try {
      await expectLater(
        client.verifyConditionalWrites(),
        throwsA(isA<SyncException>()),
      );
      expect(objects, {
        '/vault': [9, 8, 7],
      });
    } finally {
      client.close();
      await server.close(force: true);
    }
  });

  test(
    'independent edits merge while edit/delete and concurrent edits survive',
    () {
      final plan = SyncMerge(
        base: {
          'a': {'name': 'old'},
          'b': 'old',
          'deleted': 'old',
        },
        local: {
          'a': {'name': 'local'},
          'b': 'old',
          'local-only': 'one',
        },
        remote: {
          'a': {'name': 'remote'},
          'b': 'remote',
          'deleted': 'edited',
          'remote-only': 'two',
        },
      );
      expect(plan.merged['b'], 'remote');
      expect(plan.merged['local-only'], 'one');
      expect(plan.merged['remote-only'], 'two');
      expect(plan.conflicts.map((c) => c.key).toSet(), {'a', 'deleted'});
      final deletion = plan.conflicts.singleWhere((c) => c.key == 'deleted');
      expect(deletion.local, isNull);
      expect(deletion.remote, 'edited');
      expect(() => plan.resolve({}), throwsStateError);
      final resolved = plan.resolve({
        'a': SyncChoice.remote,
        'deleted': SyncChoice.local,
      });
      expect(resolved['a'], {'name': 'remote'});
      expect(resolved.containsKey('deleted'), false);
    },
  );

  test('sync envelope keeps credentials encrypted and authenticates password and corruption', () async {
    const content = {
      'host:a': {'password': 'secret-never-in-clear'},
    };
    final first = await SyncVault.create(content, 'master-password');
    expect(utf8.decode(first.bytes).contains('secret-never-in-clear'), false);
    final opened = await SyncVault.open(first.bytes, 'master-password');
    expect(opened.entries, content);
    await expectLater(
      SyncVault.open(first.bytes, 'wrong-password'),
      throwsA(anything),
    );
    final corrupted =
        jsonDecode(utf8.decode(first.bytes)) as Map<String, dynamic>;
    final payload = base64.decode(corrupted['payload'] as String);
    payload.last ^= 1;
    corrupted['payload'] = base64.encode(payload);
    await expectLater(
      SyncVault.open(
        Uint8List.fromList(utf8.encode(jsonEncode(corrupted))),
        'master-password',
      ),
      throwsA(anything),
    );
    final rewrapped = await opened.seal(content, 'new-password');
    final next = await SyncVault.open(rewrapped.bytes, 'new-password');
    expect(next.dataKey, opened.dataKey);
    expect(next.openRelated(first.bytes).entries, content);
    expect(
      () => next.openRelated(
        Uint8List.fromList(utf8.encode(jsonEncode(corrupted))),
      ),
      throwsA(isA<SyncException>()),
    );
    final unrelated = await SyncVault.create(content, 'new-password');
    expect(
      () => next.openRelated(unrelated.bytes),
      throwsA(isA<SyncException>()),
    );
    await expectLater(
      SyncVault.open(rewrapped.bytes, 'master-password'),
      throwsA(anything),
    );
  });

  test(
    'sync data key pin is stable, domain separated and survives rotation',
    () async {
      const password = 'master-password';
      final first = await SyncVault.create({
        'snippet:a': 'b',
      }, password);
      final opened = await SyncVault.open(first.bytes, password);
      expect(first.keyPin, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(opened.keyPin, first.keyPin);
      expect(SyncVault.pinFor(first.dataKey), first.keyPin);
      final plainDigest = SHA256Digest()
          .process(first.dataKey)
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      expect(
        first.keyPin,
        isNot(plainDigest),
        reason: 'the pin must be domain separated from a bare data-key hash',
      );
      final independent = await SyncVault.create({
        'snippet:a': 'b',
      }, password);
      expect(
        independent.keyPin,
        isNot(first.keyPin),
        reason: 'the same password must not imply the same random data key',
      );
      final rotated = await opened.seal(opened.entries, 'new-password');
      expect(rotated.keyPin, first.keyPin);
      final next = await SyncVault.open(rotated.bytes, 'new-password');
      expect(next.keyPin, first.keyPin);
      final envelope = utf8.decode(rotated.bytes).toLowerCase();
      expect(envelope, isNot(contains(first.keyPin)));
      expect(envelope, isNot(contains(base64.encode(first.dataKey))));
      expect(
        envelope,
        isNot(
          contains(
            first.dataKey
                .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
                .join(),
          ),
        ),
      );
    },
  );

  test('WebDAV uses conditional creation/replacement and preserves competing update', () async {
    final server = await startWebDavFixture();
    final client = WebDavClient(
      Uri.parse('http://127.0.0.1:${server.port}/vault'),
      'user',
      'pass',
    );
    try {
      expect(await client.fetch(), isNull);
      await client.put(Uint8List.fromList([1, 2, 3]), etag: null);
      final first = (await client.fetch())!;
      expect(first.bytes, [1, 2, 3]);
      await client.put(Uint8List.fromList([4]), etag: first.etag);
      await expectLater(
        client.put(Uint8List.fromList([5]), etag: first.etag),
        throwsA(isA<SyncRemoteChanged>()),
      );
      expect((await client.fetch())!.bytes, [4]);
    } finally {
      client.close();
      await server.close(force: true);
    }
  });

  test(
    'WebDAV refuses redirects, weak ETags, server errors and oversized data',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var status = 302;
      var weak = false;
      var reached = false;
      server.listen((request) async {
        if (request.uri.path == '/leak') reached = true;
        request.response.statusCode = status;
        request.response.headers.set(HttpHeaders.locationHeader, '/leak');
        request.response.headers.set(
          HttpHeaders.etagHeader,
          weak ? 'W/"1"' : '"1"',
        );
        if (status == 200 && !weak) {
          request.response.add(Uint8List(WebDavClient.maxBytes + 1));
        }
        await request.response.close().catchError((Object _) {});
      });
      final client = WebDavClient(
        Uri.parse('http://127.0.0.1:${server.port}/vault'),
        'user',
        'pass',
      );
      try {
        await expectLater(client.fetch(), throwsA(isA<SyncException>()));
        expect(reached, false);
        status = 500;
        await expectLater(client.fetch(), throwsA(isA<SyncException>()));
        status = 200;
        weak = true;
        await expectLater(client.fetch(), throwsA(isA<SyncException>()));
        weak = false;
        await expectLater(client.fetch(), throwsA(isA<SyncException>()));
        expect(
          () => WebDavClient(Uri.parse('http://example.com/vault'), 'u', 'p'),
          throwsFormatException,
        );
      } finally {
        client.close();
        await server.close(force: true);
      }
    },
  );
}
