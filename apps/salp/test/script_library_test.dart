import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/core/script_library.dart';

void main() {
  test(
    'legacy scripts and annotations survive encrypted transactions',
    () async {
      final dir = Directory.systemTemp.createTempSync('salp-library-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = Repository(dir, Uint8List(32));
      repo.snippets['legacy'] = 'uptime';
      await repo.save();
      await repo.update((draft) {
        draft.scriptDetails['legacy'] = const ScriptDetails(
          folder: 'ops/linux',
          notes: 'Local note',
        );
      });
      final reopened = Repository(dir, Uint8List(32));
      await reopened.load();
      expect(reopened.snippets, {'legacy': 'uptime'});
      expect(reopened.scriptDetails['legacy']!.folder, 'ops/linux');
      expect(reopened.scriptDetails['legacy']!.notes, 'Local note');
      expect(reopened.syncEntries()['snippet:legacy'], 'uptime');
      final exported = ScriptLibrary.encode(
        reopened.snippets,
        reopened.scriptDetails,
      );
      final imported = ScriptLibrary.decode(exported)['legacy']!;
      expect(imported.body, 'uptime');
      expect(
        imported.details.toJson(),
        reopened.scriptDetails['legacy']!.toJson(),
      );
    },
  );

  test('parameter expansion is literal, ordered and one pass', () {
    const body = 'echo {{host}} {{path}} {{host}}';
    expect(ScriptLibrary.parameters(body), ['host', 'path']);
    expect(
      ScriptLibrary.render(body, {'host': '{{path}}', 'path': r'$HOME'}),
      r'echo {{path}} $HOME {{path}}',
    );
    expect(ScriptLibrary.render(body, {}), body);
  });

  test('imports reject duplicates, traversal, unsupported versions and oversized bodies', () {
    for (final text in [
      '{"version":2,"scripts":[]}',
      '{"version":1,"scripts":[{"name":"a","body":"x"},{"name":"a","body":"y"}]}',
      '{"version":1,"scripts":[{"name":"a","body":"x","folder":"ops/../root"}]}',
      ScriptLibrary.encode({'a': List.filled(22000, '中').join()}, {}),
    ]) {
      expect(() => ScriptLibrary.decode(text), throwsFormatException);
    }
  });
}
