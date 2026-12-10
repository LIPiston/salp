import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/host_search.dart';
import 'package:salp/core/repository.dart';

void main() {
  Map<String, dynamic> record(Object? tags) => {
    'id': 'api',
    'name': 'API',
    'address': 'api.test',
    'port': 22,
    'username': 'deploy',
    'group': 'East',
    'tags': tags,
  };

  test(
    'host tags normalize case duplicates and preserve labels across JSON',
    () {
      final host = Host.fromJson(
        record([' Production ', '数据库', 'production', '']),
      );
      expect(host.toJson()['tags'], ['Production', '数据库']);
      expect(matchesWords(hostSearchText(host), 'production 数据库'), isTrue);
      final old = record(null)..remove('tags');
      expect(Host.fromJson(old).toJson()['tags'], isEmpty);
      final source = <String>['original'];
      final copied = Host.fromJson(record(source));
      source.add('late mutation');
      expect(copied.toJson()['tags'], ['original']);
      expect(() => copied.tags.add('mutation'), throwsUnsupportedError);
      expect(Host.parseTags(' Production, 数据库，production '), [
        'Production',
        '数据库',
      ]);
      expect(
        Host(tags: ['😀' * 40], id: 'edge', name: '', address: 'edge').tags,
        ['😀' * 40],
      );
    },
  );

  test('invalid tag shape and unbounded labels cannot enter host metadata', () {
    for (final tags in <Object>[
      'production',
      [1],
      ['a\x00b'],
      ['a,b'],
      ['a，b'],
      ['x' * 41],
      List.generate(21, (i) => 'tag$i'),
    ]) {
      expect(
        () => Host.fromJson(record(tags)),
        throwsFormatException,
        reason: '$tags',
      );
    }
  });

  test(
    'tags survive encrypted reload and validated sync metadata round trip',
    () async {
      final dir = await Directory.systemTemp.createTemp('salp-tags-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      final host = Host.fromJson(record(['customer-confidential', '数据库']));
      await repo.upsert(host, const Credential(password: 'secret-sentinel'));
      final bytes = await File('${dir.path}/vault.salp').readAsBytes();
      expect(latin1.decode(bytes), isNot(contains('customer-confidential')));
      final reopened = Repository(dir, Uint8List(32));
      await reopened.load();
      expect(reopened.hosts.single.toJson()['tags'], [
        'customer-confidential',
        '数据库',
      ]);
      final entries = jsonDecode(
        jsonEncode(reopened.syncEntries()),
      ) as Map<String, dynamic>;
      Repository.validateSyncEntries(entries);
      expect((entries['host:api']['host'] as Map)['tags'], [
        'customer-confidential',
        '数据库',
      ]);
      entries['host:api']['host']['tags'] = ['invalid\nlabel'];
      expect(
        () => Repository.validateSyncEntries(entries),
        throwsFormatException,
      );
    },
  );
}
