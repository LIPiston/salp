import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/background.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/background_settings.dart';
import 'package:salp/ui/background_surface.dart';

import 'support/localized_app.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

class CountingRepository extends Repository {
  CountingRepository(super.directory, super.key);

  int updateCalls = 0;
  final List<Future<void>> _pending = [];

  @override
  Future<void> update(
    void Function(Repository) change, {
    int? authority,
    void Function()? authorize,
  }) {
    updateCalls++;
    final future = super.update(
      change,
      authority: authority,
      authorize: authorize,
    );
    _pending.add(future);
    return future;
  }

  void resetCounters() {
    updateCalls = 0;
    _pending.clear();
  }

  Future<void> drain() async {
    while (_pending.isNotEmpty) {
      final batch = List<Future<void>>.of(_pending);
      _pending.clear();
      await Future.wait(batch);
    }
  }
}

class GatedRepository extends Repository {
  GatedRepository(super.directory, super.key);

  bool holdWrites = false;
  int updateCalls = 0;
  final List<Completer<void>> _gates = [];
  final List<Future<void>> _futures = [];

  @override
  Future<void> update(
    void Function(Repository) change, {
    int? authority,
    void Function()? authorize,
  }) {
    updateCalls++;
    if (!holdWrites) {
      return super.update(change, authority: authority, authorize: authorize);
    }
    final gate = Completer<void>();
    _gates.add(gate);
    final future = gate.future.then(
      (_) => super.update(change, authority: authority, authorize: authorize),
    );
    _futures.add(future);
    return future;
  }

  void release(int index) => _gates[index].complete();

  Future<void> waitFor(int index) => _futures[index];
}

class FlakyRepository extends Repository {
  FlakyRepository(super.directory, super.key);

  bool failNext = false;
  final List<Future<void>> _pending = [];

  @override
  Future<void> update(
    void Function(Repository) change, {
    int? authority,
    void Function()? authorize,
  }) {
    final future = failNext
        ? Future<void>.error(const FileSystemException('simulated write fail'))
        : super.update(change, authority: authority, authorize: authorize);
    failNext = false;
    _pending.add(future);
    return future;
  }

  Future<void> settle() async {
    while (_pending.isNotEmpty) {
      final batch = List<Future<void>>.of(_pending);
      _pending.clear();
      await Future.wait(
        batch.map(
          (future) =>
              future.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        ),
      );
    }
  }
}

class _Fixture {
  _Fixture(this.directory, this.repository, this.vaultBytes);

  final Directory directory;
  final Repository repository;
  final int vaultBytes;
}

Future<_Fixture> _buildFixture(Repository repository) async {
  for (var i = 0; i < 800; i++) {
    repository.hosts.add(
      Host(
        id: 'host-$i',
        name: 'Workstation $i',
        address: '192.0.2.${i % 254}',
        username: 'operator-$i',
        group: 'group-${i % 12}',
      ),
    );
  }
  for (var i = 0; i < 200; i++) {
    repository.credentials['host-$i'] = Credential(
      password: 'password-$i-${'p' * 48}',
      privateKey:
          '-----BEGIN PRIVATE KEY-----\n${'k' * 1800}\n-----END PRIVATE KEY-----',
      passphrase: 'passphrase-$i',
    );
  }
  for (var i = 0; i < 100; i++) {
    repository.snippets['snippet-$i'] = 'command-$i ' * 40;
  }
  repository.appearance.value = repository.appearance.value.copyWith(
    background: const BackgroundSettings(
      file: 'fixture.image',
      opacity: .2,
      blur: 8,
    ),
  );
  final backgrounds = Directory('${repository.directory.path}/backgrounds')
    ..createSync(recursive: true);
  File('${backgrounds.path}/fixture.image')
      .writeAsBytesSync(base64.decode(_pngBase64));
  await repository.save();
  final vaultBytes = File('${repository.directory.path}/vault.salp')
      .lengthSync();
  return _Fixture(repository.directory, repository, vaultBytes);
}

Future<void> _pumpPanel(WidgetTester tester, Repository repository) async {
  await tester.pumpWidget(
    localizedTestApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BackgroundSettingsPanel(repository: repository),
        ),
      ),
    ),
  );
  // The preview loads a real image; pumpAndSettle would wait for its file I/O
  // outside the fake clock. Layout is ready after the first frame.
  await tester.pump();
  await tester.pump();
  // The widget's FileImage reads fixture.image asynchronously. Let that read
  // finish before the test ends: Windows keeps the file handle open while the
  // load is in flight, so the tearDown directory delete would fail with
  // errno 32. Resolving the same cache key lets us wait for the real read to
  // close; the loop pumps the fake zone while yielding to actual file I/O.
  final file = repository.appearance.value.background.file;
  if (file == null) return;
  final stream = FileImage(
    File('${repository.directory.path}/backgrounds/$file'),
  ).resolve(ImageConfiguration.empty);
  var loaded = false;
  Object? failure;
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (_, _) => loaded = true,
    onError: (Object error, StackTrace? _) {
      failure = error;
      loaded = true;
    },
  );
  stream.addListener(listener);
  try {
    for (var i = 0; i < 200 && !loaded; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
  } finally {
    stream.removeListener(listener);
  }
  if (!loaded) {
    throw StateError('preview image did not finish loading');
  }
  if (failure != null) throw failure!;
}

Slider _slider(WidgetTester tester, int index) =>
    tester.widget<Slider>(find.byType(Slider).at(index));

void main() {
  testWidgets(
    'dragging both sliders previews 20 events each and persists once per release',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = CountingRepository(
        Directory.systemTemp.createTempSync('salp-bg-slider-'),
        Uint8List(32),
      );
      final fixture = (await tester.runAsync(() => _buildFixture(repo)))!;
      addTearDown(() {
        if (fixture.directory.existsSync()) {
          fixture.directory.deleteSync(recursive: true);
        }
      });
      repo.resetCounters();
      await _pumpPanel(tester, repo);

      final initial = repo.appearance.value.background;
      final initialRevision = repo.revision.value;
      const opacityValues = <double>[
        .30, .31, .32, .33, .34, .35, .36, .37, .38, .39, //
        .40, .41, .42, .43, .44, .45, .46, .47, .48, .49,
      ];
      const blurValues = <double>[
        5, 6, 7, 8, 9, 10, 11, 12, 13, 14, //
        15, 16, 17, 18, 19, 20, 21, 22, 23, 24,
      ];

      final opacityControl = _slider(tester, 0);
      final blurControl = _slider(tester, 1);
      final dragWatch = Stopwatch()..start();
      await tester.runAsync(() async {
        for (final value in opacityValues) {
          opacityControl.onChanged!(value);
        }
        for (final value in blurValues) {
          blurControl.onChanged!(value);
        }
      });
      dragWatch.stop();

      final updatesDuringDrag = repo.updateCalls;
      final persistedDuringDrag = repo.appearance.value.background;
      await tester.pump();
      final opacitySlider = _slider(tester, 0).value;
      final blurSlider = _slider(tester, 1).value;
      final previewedOpacity = find.text('不透明度 49%').evaluate().isNotEmpty;
      final previewedBlur = find.text('模糊 24 px').evaluate().isNotEmpty;
      final previewSurface = tester.widget<BackgroundSurface>(
        find.byType(BackgroundSurface),
      );

      final persistWatch = Stopwatch()..start();
      await tester.runAsync(() async {
        opacityControl.onChangeEnd?.call(opacityValues.last);
        blurControl.onChangeEnd?.call(blurValues.last);
        await repo.drain();
      });
      await tester.pump();
      await tester.pump();
      persistWatch.stop();

      final persisted = repo.appearance.value.background;
      // ignore: avoid_print
      print(
        'BG_SLIDER_BENCHMARK vaultBytes=${fixture.vaultBytes} '
        'dragEvents=${opacityValues.length + blurValues.length} '
        'updatesDuringDrag=$updatesDuringDrag '
        'updatesTotal=${repo.updateCalls} '
        'dragMs=${dragWatch.elapsedMilliseconds} '
        'persistMs=${persistWatch.elapsedMilliseconds} '
        'totalMs=${dragWatch.elapsedMilliseconds + persistWatch.elapsedMilliseconds} '
        'sliderOpacity=$opacitySlider sliderBlur=$blurSlider '
        'previewedOpacity=$previewedOpacity previewedBlur=$previewedBlur '
        'persistedDuringDrag=${persistedDuringDrag.opacity}/'
        '${persistedDuringDrag.blur} '
        'persistedOpacity=${persisted.opacity} '
        'persistedBlur=${persisted.blur} '
        'revisionDelta=${repo.revision.value - initialRevision}',
      );

      expect(fixture.vaultBytes, greaterThan(300000));
      expect(updatesDuringDrag, 0);
      expect(repo.updateCalls, 2);
      expect(opacitySlider, opacityValues.last);
      expect(blurSlider, blurValues.last);
      expect(previewedOpacity, isTrue);
      expect(previewedBlur, isTrue);
      expect(previewSurface.settings?.opacity, opacityValues.last);
      expect(previewSurface.settings?.blur, blurValues.last);
      expect(persistedDuringDrag, initial);
      expect(persisted.opacity, opacityValues.last);
      expect(persisted.blur, blurValues.last);
      expect(repo.revision.value - initialRevision, 2);
    },
  );

  testWidgets('a stale write cannot replace a newer slider draft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = GatedRepository(
      Directory.systemTemp.createTempSync('salp-bg-slider-gated-'),
      Uint8List(32),
    );
    final fixture = (await tester.runAsync(() => _buildFixture(repo)))!;
    addTearDown(() {
      if (fixture.directory.existsSync()) {
        fixture.directory.deleteSync(recursive: true);
      }
    });
    repo.updateCalls = 0;
    repo.holdWrites = true;
    await _pumpPanel(tester, repo);

    await tester.runAsync(() async {
      _slider(tester, 0).onChanged!(.40);
      _slider(tester, 0).onChangeEnd?.call(.40);
    });
    await tester.pump();
    expect(repo.updateCalls, 1);

    await tester.runAsync(() async {
      _slider(tester, 0).onChanged!(.70);
      _slider(tester, 0).onChangeEnd?.call(.70);
    });
    await tester.pump();
    expect(repo.updateCalls, 2);
    expect(_slider(tester, 0).value, .70);

    await tester.runAsync(() async {
      repo.release(0);
      await repo.waitFor(0);
    });
    await tester.pump();
    expect(repo.appearance.value.background.opacity, .40);
    expect(_slider(tester, 0).value, .70);
    expect(find.text('不透明度 70%'), findsOneWidget);

    await tester.runAsync(() async {
      repo.release(1);
      await repo.waitFor(1);
    });
    await tester.pump();
    await tester.pump();
    expect(repo.appearance.value.background.opacity, .70);
    expect(_slider(tester, 0).value, .70);
    expect(find.text('不透明度 70%'), findsOneWidget);
  });

  testWidgets(
    'a gated scope/fit change is not rolled back by a queued slider save',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = GatedRepository(
        Directory.systemTemp.createTempSync('salp-bg-slider-interleave-'),
        Uint8List(32),
      );
      final fixture = (await tester.runAsync(() => _buildFixture(repo)))!;
      addTearDown(() {
        if (fixture.directory.existsSync()) {
          fixture.directory.deleteSync(recursive: true);
        }
      });
      repo.updateCalls = 0;
      repo.holdWrites = true;
      await _pumpPanel(tester, repo);

      await tester.runAsync(() async {
        tester
            .widget<DropdownButtonFormField<BackgroundScope>>(
              find.byType(DropdownButtonFormField<BackgroundScope>),
            )
            .onChanged!(BackgroundScope.terminal);
      });
      await tester.pump();
      expect(repo.updateCalls, 1);

      await tester.runAsync(() async {
        tester
            .widget<DropdownButtonFormField<BackgroundFit>>(
              find.byType(DropdownButtonFormField<BackgroundFit>),
            )
            .onChanged!(BackgroundFit.contain);
      });
      await tester.pump();
      expect(repo.updateCalls, 2);

      await tester.runAsync(() async {
        _slider(tester, 0).onChanged!(.70);
        _slider(tester, 0).onChangeEnd?.call(.70);
      });
      await tester.pump();
      expect(repo.updateCalls, 3);
      expect(_slider(tester, 0).value, .70);

      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() async {
          repo.release(i);
          await repo.waitFor(i);
        });
        await tester.pump();
      }
      await tester.pump();

      expect(repo.appearance.value.background.scope, BackgroundScope.terminal);
      expect(repo.appearance.value.background.fit, BackgroundFit.contain);
      expect(repo.appearance.value.background.opacity, .70);
      expect(_slider(tester, 0).value, .70);
      expect(
        tester
            .widget<DropdownButtonFormField<BackgroundScope>>(
              find.byType(DropdownButtonFormField<BackgroundScope>),
            )
            .initialValue,
        BackgroundScope.terminal,
      );
      expect(
        tester
            .widget<DropdownButtonFormField<BackgroundFit>>(
              find.byType(DropdownButtonFormField<BackgroundFit>),
            )
            .initialValue,
        BackgroundFit.contain,
      );
    },
  );

  testWidgets(
    'a failed save shows an error and a retry only succeeds after commit',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = FlakyRepository(
        Directory.systemTemp.createTempSync('salp-bg-slider-failure-'),
        Uint8List(32),
      );
      final fixture = (await tester.runAsync(() => _buildFixture(repo)))!;
      addTearDown(() {
        if (fixture.directory.existsSync()) {
          fixture.directory.deleteSync(recursive: true);
        }
      });
      await _pumpPanel(tester, repo);

      await tester.runAsync(() async {
        _slider(tester, 0).onChanged!(.55);
      });
      await tester.pump();
      repo.failNext = true;
      await tester.runAsync(() async {
        _slider(tester, 0).onChangeEnd?.call(.55);
        await repo.settle();
      });
      await tester.pump();
      await tester.pump();

      expect(find.text('背景未更新，已保留原图片'), findsOneWidget);
      expect(repo.appearance.value.background.opacity, .2);
      expect(_slider(tester, 0).value, .55);
      expect(find.text('不透明度 55%'), findsOneWidget);

      await tester.runAsync(() async {
        _slider(tester, 0).onChangeEnd?.call(.55);
        await repo.settle();
      });
      await tester.pump();
      await tester.pump();

      expect(find.text('背景未更新，已保留原图片'), findsNothing);
      expect(repo.appearance.value.background.opacity, .55);
      expect(find.text('不透明度 55%'), findsOneWidget);
    },
  );

  testWidgets('leaving the panel does not drop a committed slider value', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = GatedRepository(
      Directory.systemTemp.createTempSync('salp-bg-slider-dispose-'),
      Uint8List(32),
    );
    final fixture = (await tester.runAsync(() => _buildFixture(repo)))!;
    addTearDown(() {
      if (fixture.directory.existsSync()) {
        fixture.directory.deleteSync(recursive: true);
      }
    });
    repo.updateCalls = 0;
    repo.holdWrites = true;
    await _pumpPanel(tester, repo);

    await tester.runAsync(() async {
      _slider(tester, 0).onChanged!(.66);
      _slider(tester, 0).onChangeEnd?.call(.66);
    });
    await tester.pump();
    expect(repo.updateCalls, 1);

    await tester.pumpWidget(const SizedBox());
    Object? failure;
    await tester.runAsync(() async {
      repo.release(0);
      try {
        await repo.waitFor(0);
      } catch (error) {
        failure = error;
      }
    });
    await tester.pump();

    expect(failure, isNull);
    expect(repo.appearance.value.background.opacity, .66);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an accessibility increase persists the final slider value', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = CountingRepository(
      Directory.systemTemp.createTempSync('salp-bg-slider-semantics-'),
      Uint8List(32),
    );
    final fixture = (await tester.runAsync(() => _buildFixture(repo)))!;
    addTearDown(() {
      if (fixture.directory.existsSync()) {
        fixture.directory.deleteSync(recursive: true);
      }
    });
    repo.resetCounters();
    await _pumpPanel(tester, repo);
    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();

      final slider = find.semantics.byValue('20%');
      expect(slider.evaluate(), hasLength(1));
      await tester.runAsync(() async {
        tester.semantics.increase(slider);
        await repo.drain();
      });
      await tester.pump();

      expect(repo.appearance.value.background.opacity, closeTo(.25, 1e-9));
      expect(_slider(tester, 0).value, closeTo(.25, 1e-9));
      expect(repo.updateCalls, 1);
    } finally {
      semantics.dispose();
    }
  });
}
