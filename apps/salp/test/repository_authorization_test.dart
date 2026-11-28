import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/repository.dart';

void main() {
  for (final cancellation in ['queue', 'flush']) {
    test(
      'repository rejects revoked $cancellation authorization before commit',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'salp-repo-auth-',
        );
        final repo = Repository(directory, Uint8List(32));
        await repo.save();
        var allowed = true;
        final write = repo.update(
          (draft) {
            draft.knownHosts['endpoint'] = 'must-not-commit';
            if (cancellation == 'flush') allowed = false;
          },
          authorize: () {
            if (!allowed) throw StateError('closed tab');
          },
        );
        if (cancellation == 'queue') allowed = false;
        try {
          await expectLater(write, throwsStateError);
          final reopened = Repository(directory, Uint8List(32));
          await reopened.load();
          expect(repo.knownHosts, isEmpty);
          expect(reopened.knownHosts, isEmpty);
          expect(await File('${directory.path}/vault.pending').exists(), false);
        } finally {
          await directory.delete(recursive: true);
        }
      },
    );
  }
}
