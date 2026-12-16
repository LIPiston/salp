import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/media_preview.dart';

import 'support/media_fixture.dart';

void main() {
  late Directory root;
  late MediaPreviewSession session;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('salp-media-test-');
    session = MediaPreviewSession(platform: 'linux', temporaryRoot: root);
  });
  tearDown(() async {
    await session.close();
    await root.delete(recursive: true);
  });

  Matcher failsWith(MediaPreviewFailure failure) => throwsA(
    isA<MediaPreviewException>().having((e) => e.failure, 'failure', failure),
  );

  test(
    'rejects empty, oversized, unknown and non-desktop input before writing',
    () async {
      await expectLater(
        session.prepare('a.pdf', Uint8List(0)),
        failsWith(MediaPreviewFailure.empty),
      );
      await expectLater(
        session.prepare('a.mp4', Uint8List(mediaPreviewMaxBytes + 1)),
        failsWith(MediaPreviewFailure.tooLarge),
      );
      await expectLater(
        session.prepare('a.html', Uint8List(1)),
        failsWith(MediaPreviewFailure.unsupported),
      );
      expect(await root.list().toList(), isEmpty);
      final mobile = MediaPreviewSession(
        platform: 'android',
        temporaryRoot: root,
      );
      await expectLater(
        mobile.prepare('a.pdf', Uint8List(1)),
        failsWith(MediaPreviewFailure.unavailable),
      );
      await mobile.close();
    },
  );

  test('classifies both path styles and rejects files without extensions', () {
    expect(mediaPreviewKind(r'C:\tmp\sound.WAV'), MediaPreviewKind.audio);
    expect(mediaPreviewKind('/tmp/movie.WEBM'), MediaPreviewKind.video);
    expect(mediaPreviewKind('pdf'), isNull);
    expect(mediaPreviewKind('file.pdf.exe'), isNull);
  });

  test(
    'renders real PDF pages and preserves working session after invalid page',
    () async {
      await session.prepare('../../untrusted;name.PDF', previewPdfFixture());
      final first = await session.renderPage(1);
      expect(first.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final second = await session.renderPage(2);
      expect(second, isNot(orderedEquals(first)));
      await expectLater(
        session.renderPage(3),
        failsWith(MediaPreviewFailure.failed),
      );
      expect(await session.renderPage(1), orderedEquals(first));
      final files = await root.list(recursive: true).toList();
      expect(
        files.whereType<File>().map((f) => f.uri.pathSegments.last).toSet(),
        {'preview.pdf', 'page.png'},
      );
      await session.close();
      expect(await root.list().toList(), isEmpty);
      await session.close();
    },
    skip: !File('/usr/bin/pdftoppm').existsSync(),
  );

  test(
    'real native audio playback exits and cleans up using a local WAV',
    () async {
      await session.close();
      session = MediaPreviewSession(
        platform: 'linux',
        temporaryRoot: root,
        startProcess: (executable, arguments) {
          expect(executable, '/usr/bin/ffplay');
          expect(
            arguments,
            containsAllInOrder(['-protocol_whitelist', 'file,pipe', '-nodisp']),
          );
          return Process.start(
            executable,
            arguments,
            environment: {
              'SDL_AUDIODRIVER': 'dummy',
              'SDL_VIDEODRIVER': 'dummy',
            },
          );
        },
      );
      await session.prepare('sound.wav', previewWavFixture());
      await session.play().timeout(const Duration(seconds: 10));
      await session.close();
      expect(await root.list().toList(), isEmpty);
    },
    skip: !File('/usr/bin/ffplay').existsSync(),
  );

  test(
    'missing native tool reports unavailable and cleanup still completes',
    () async {
      await session.close();
      session = MediaPreviewSession(
        platform: 'linux',
        temporaryRoot: root,
        startProcess: (executable, arguments) async =>
            throw ProcessException(executable, arguments),
      );
      await session.prepare('movie.mp4', Uint8List(1));
      await expectLater(
        session.play(),
        failsWith(MediaPreviewFailure.unavailable),
      );
      await session.close();
      expect(await root.list().toList(), isEmpty);
    },
  );

  test('stop terminates child without reporting a playback failure', () async {
    await session.close();
    final started = Completer<Process>();
    session = MediaPreviewSession(
      platform: 'linux',
      temporaryRoot: root,
      startProcess: (_, _) async {
        final process = await Process.start('/bin/sleep', ['30']);
        started.complete(process);
        return process;
      },
    );
    await session.prepare('movie.mp4', Uint8List(1));
    final playback = session.play();
    final process = await started.future;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await session.stop();
    await playback;
    expect(await process.exitCode, isNot(0));
    await session.close();
    expect(await root.list().toList(), isEmpty);
  }, skip: !Platform.isLinux);

  test('close during process startup waits for child termination and removes files', () async {
    await session.close();
    final launch = Completer<Process>();
    final starting = Completer<void>();
    session = MediaPreviewSession(
      platform: 'linux',
      temporaryRoot: root,
      startProcess: (_, _) {
        starting.complete();
        return launch.future;
      },
    );
    await session.prepare('movie.mp4', Uint8List(1));
    final playback = expectLater(
      session.play(),
      failsWith(MediaPreviewFailure.failed),
    );
    await starting.future;
    final closing = session.close();
    final process = await Process.start('/bin/sleep', ['30']);
    launch.complete(process);
    await closing.timeout(const Duration(seconds: 5));
    await playback;
    expect(await process.exitCode, isNot(0));
    expect(await root.list().toList(), isEmpty);
  }, skip: !Platform.isLinux);

  test('close during preparation removes newly created directory', () async {
    final preparation = expectLater(
      session.prepare('file.pdf', previewPdfFixture()),
      failsWith(MediaPreviewFailure.failed),
    );
    await session.close();
    await preparation;
    expect(await root.list().toList(), isEmpty);
  });
}
