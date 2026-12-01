import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../l10n/localization.dart';
import 'background.dart';
import 'bounded_read.dart';
import 'host.dart';
import 'repository.dart';

class BackgroundService {
  BackgroundService(this.repository) : authority = repository.epoch;
  final Repository repository;
  final int authority;
  int _generation = 0;
  HttpClient? _client;
  static const maxBytes = 10 * 1024 * 1024;
  void invalidate() {
    _generation++;
    _client?.close(force: true);
    _client = null;
  }

  void _check(int generation) {
    repository.checkAuthority(authority);
    if (generation != _generation) {
      throw LocalizedStateError(
        (l10n) => l10n.storageBackgroundRequestCancelled,
      );
    }
  }

  File file(String name) =>
      File('${repository.directory.path}/backgrounds/$name');
  Future<void> fromUrl(String input) async {
    invalidate();
    final generation = _generation;
    _check(generation);
    final url = Uri.tryParse(input.trim());
    if (url == null ||
        !['http', 'https'].contains(url.scheme) ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty) {
      throw LocalizedFormatException(
        (l10n) => l10n.storageBackgroundUrlScheme,
      );
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    _client = client;
    try {
      final bytes = await (() async {
        var target = url;
        for (var redirects = 0; redirects <= 3; redirects++) {
          _check(generation);
          final request = await client.getUrl(target);
          request.followRedirects = false;
          final response = await request.close();
          _check(generation);
          if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
            final location = response.headers.value(HttpHeaders.locationHeader);
            if (location == null || redirects == 3) {
              throw LocalizedFormatException(
                (l10n) => l10n.storageBackgroundTooManyRedirects,
              );
            }
            target = target.resolve(location);
            if (!['http', 'https'].contains(target.scheme) ||
                target.userInfo.isNotEmpty) {
              throw LocalizedFormatException(
                (l10n) => l10n.storageBackgroundRedirectInvalid,
              );
            }
            continue;
          }
          if (response.statusCode != 200) {
            throw LocalizedFormatException(
              (l10n) => l10n.storageBackgroundHttpFailure,
            );
          }
          if (response.contentLength > maxBytes) {
            throw LocalizedFormatException(
              (l10n) => l10n.storageBackgroundTooLarge,
            );
          }
          return readBounded(
            response,
            maxBytes: maxBytes,
            authorize: () => _check(generation),
          );
        }
        throw LocalizedFormatException(
          (l10n) => l10n.storageBackgroundFetchFailed,
        );
      })().timeout(const Duration(seconds: 15));
      await _commit(bytes, generation, url: url.toString());
    } finally {
      client.close(force: true);
      if (identical(_client, client)) _client = null;
    }
  }

  Future<void> fromStream(Stream<List<int>> stream) async {
    invalidate();
    final generation = _generation;
    final bytes = await readBounded(
      stream,
      maxBytes: maxBytes,
      authorize: () => _check(generation),
    );
    await _commit(bytes, generation);
  }

  Future<void> _commit(Uint8List bytes, int generation, {String? url}) async {
    _check(generation);
    bool prefix(List<int> magic) =>
        bytes.length >= magic.length &&
        List.generate(
          magic.length,
          (i) => bytes[i] == magic[i],
        ).every((v) => v);
    final webp =
        bytes.length >= 12 &&
        String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
    if (!prefix([137, 80, 78, 71, 13, 10, 26, 10]) &&
        !prefix([255, 216, 255]) &&
        !webp) {
      throw LocalizedFormatException(
        (l10n) => l10n.storageBackgroundUnsupportedImage,
      );
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (descriptor.width * descriptor.height > 25000000) {
          throw LocalizedFormatException(
            (l10n) => l10n.storageBackgroundTooManyPixels,
          );
        }
        final codec = await descriptor.instantiateCodec();
        try {
          if (codec.frameCount != 1) {
            throw LocalizedFormatException(
              (l10n) => l10n.storageBackgroundAnimated,
            );
          }
          final frame = await codec.getNextFrame();
          frame.image.dispose();
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
    _check(generation);
    final name = '${Host.newId().replaceAll('=', '')}.image';
    final target = file(name);
    await target.parent.create(recursive: true);
    try {
      await target.writeAsBytes(bytes, flush: true);
      _check(generation);
      String? old;
      await repository.update(
        (draft) {
          final previous = draft.appearance.value.background;
          old = previous.file;
          draft.appearance.value = draft.appearance.value.copyWith(
            background: BackgroundSettings(
              file: name,
              url: url,
              opacity: previous.opacity,
              blur: previous.blur,
              scope: previous.scope,
              fit: previous.fit,
            ),
          );
        },
        authority: authority,
        authorize: () => _check(generation),
      );
      if (old != null) await _removeUnused(old!);
    } catch (_) {
      await _removeUnused(name);
      rethrow;
    }
  }

  Future<void> _removeUnused(String name) async {
    if (repository.appearance.value.background.file == name) return;
    try {
      if (await file(name).exists()) await file(name).delete();
    } catch (_) {
      /* Cache cleanup may retry on next replacement. */
    }
  }

  Future<void> clear() async {
    invalidate();
    final generation = _generation;
    final old = repository.appearance.value.background.file;
    await repository.update(
      (draft) => draft.appearance.value = draft.appearance.value.copyWith(
        background: const BackgroundSettings(),
      ),
      authority: authority,
      authorize: () => _check(generation),
    );
    if (old != null) await _removeUnused(old);
  }

  Future<void> configure(BackgroundSettings settings) => configurePatch(
    opacity: settings.opacity,
    blur: settings.blur,
    scope: settings.scope,
    fit: settings.fit,
  );

  /// Applies only the supplied fields against the draft at commit time, so a
  /// queued slider write cannot carry an older scope or fit over a dropdown
  /// change that is already queued. A promised value still commits after the
  /// panel is disposed; lock/epoch invalidation remains through authority.
  Future<void> configurePatch({
    double? opacity,
    double? blur,
    BackgroundScope? scope,
    BackgroundFit? fit,
  }) async {
    await repository.update((draft) {
      final appearance = draft.appearance.value;
      draft.appearance.value = appearance.copyWith(
        background: appearance.background.copyWith(
          opacity: opacity,
          blur: blur,
          scope: scope,
          fit: fit,
        ),
      );
    }, authority: authority);
  }
}
