import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Limits apply before copying input or decoding a rendered PDF page.
const mediaPreviewMaxBytes = 32 * 1024 * 1024;
const _maxPageBytes = 16 * 1024 * 1024;

enum MediaPreviewKind { pdf, audio, video }

enum MediaPreviewFailure { empty, tooLarge, unsupported, unavailable, failed }

class MediaPreviewException implements Exception {
  const MediaPreviewException(this.failure);
  final MediaPreviewFailure failure;
}

MediaPreviewKind? mediaPreviewKind(String filename) {
  final extension = filename
      .split(RegExp(r'[/\\]'))
      .last
      .split('.')
      .last
      .toLowerCase();
  if (!filename.split(RegExp(r'[/\\]')).last.contains('.')) return null;
  if (extension == 'pdf') return MediaPreviewKind.pdf;
  if (const {
    'mp3',
    'wav',
    'flac',
    'ogg',
    'oga',
    'm4a',
    'aac',
    'opus',
  }.contains(extension)) {
    return MediaPreviewKind.audio;
  }
  if (const {
    'mp4',
    'm4v',
    'mkv',
    'webm',
    'mov',
    'avi',
    'ogv',
  }.contains(extension)) {
    return MediaPreviewKind.video;
  }
  return null;
}

typedef MediaProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments,
);

/// A preview owns its private directory and foreground child process. Neither
/// the supplied filename nor PATH is ever used to select an executable.
class MediaPreviewSession {
  MediaPreviewSession({
    MediaProcessStarter? startProcess,
    String? platform,
    this.temporaryRoot,
  }) : _startProcess = startProcess ?? _start,
       _platform = platform ?? Platform.operatingSystem;

  static Future<Process> _start(String executable, List<String> arguments) =>
      Process.start(executable, arguments, runInShell: false);

  final MediaProcessStarter _startProcess;
  final String _platform;
  final Directory? temporaryRoot;
  Directory? _directory;
  File? _input;
  Process? _process;
  Future<void>? _pending;
  Future<void>? _closing;
  bool _closed = false;
  bool _stopping = false;
  late MediaPreviewKind kind;
  bool get nativePreview =>
      _platform == 'macos' || kind != MediaPreviewKind.pdf;

  void _check() {
    if (_closed) throw const MediaPreviewException(MediaPreviewFailure.failed);
  }

  Future<T> _operation<T>(Future<T> Function() action) {
    if (_closed || _pending != null) {
      return Future.error(
        const MediaPreviewException(MediaPreviewFailure.failed),
      );
    }
    final result = action();
    final settled = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _pending = settled;
    return result.whenComplete(() {
      if (identical(_pending, settled)) _pending = null;
    });
  }

  Future<void> prepare(String filename, Uint8List bytes) =>
      _operation(() async {
        if (bytes.isEmpty) {
          throw const MediaPreviewException(MediaPreviewFailure.empty);
        }
        if (bytes.length > mediaPreviewMaxBytes) {
          throw const MediaPreviewException(MediaPreviewFailure.tooLarge);
        }
        final detected = mediaPreviewKind(filename);
        if (detected == null) {
          throw const MediaPreviewException(MediaPreviewFailure.unsupported);
        }
        if (_platform != 'linux' && _platform != 'macos') {
          throw const MediaPreviewException(MediaPreviewFailure.unavailable);
        }
        kind = detected;
        _directory = await (temporaryRoot ?? Directory.systemTemp).createTemp(
          'salp-preview-',
        );
        _check();
        // Fixed, harmless suffixes also prevent option and path injection.
        final extension = filename.split('.').last.toLowerCase();
        _input = File('${_directory!.path}/preview.$extension');
        await _input!.writeAsBytes(bytes, flush: true);
        _check();
      });

  Future<Process> _launch(String executable, List<String> arguments) async {
    _check();
    try {
      final process = await _startProcess(executable, arguments);
      _process = process;
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      await process.stdin.close();
      if (_closed) {
        await _stop();
        _check();
      }
      return process;
    } on ProcessException {
      throw const MediaPreviewException(MediaPreviewFailure.unavailable);
    }
  }

  Future<Uint8List> renderPage(int page) => _operation(() async {
    _check();
    if (_input == null ||
        kind != MediaPreviewKind.pdf ||
        _platform != 'linux' ||
        page < 1 ||
        page > 10000) {
      throw const MediaPreviewException(MediaPreviewFailure.failed);
    }
    final prefix = '${_directory!.path}/page';
    final output = File('$prefix.png');
    if (await output.exists()) await output.delete();
    final process = await _launch('/usr/bin/pdftoppm', [
      '-f',
      '$page',
      '-l',
      '$page',
      '-singlefile',
      '-scale-to',
      '1600',
      '-png',
      _input!.path,
      prefix,
    ]);
    int code;
    try {
      code = await process.exitCode.timeout(const Duration(seconds: 20));
    } on TimeoutException {
      await _stop();
      throw const MediaPreviewException(MediaPreviewFailure.failed);
    } finally {
      if (identical(_process, process)) _process = null;
    }
    _check();
    if (code != 0 ||
        !await output.exists() ||
        await output.length() > _maxPageBytes) {
      throw const MediaPreviewException(MediaPreviewFailure.failed);
    }
    return output.readAsBytes();
  });

  /// Completes when the native window exits. Closing the dialog stops it too.
  Future<void> play() => _operation(() async {
    _check();
    if (_input == null || !nativePreview) {
      throw const MediaPreviewException(MediaPreviewFailure.failed);
    }
    _stopping = false;
    final process = await _launch(
      _platform == 'macos' ? '/usr/bin/qlmanage' : '/usr/bin/ffplay',
      _platform == 'macos'
          ? ['-p', _input!.path]
          : [
              '-autoexit',
              '-loglevel',
              'error',
              '-protocol_whitelist',
              'file,pipe',
              if (kind == MediaPreviewKind.audio) '-nodisp',
              '-window_title',
              'Salp',
              '-i',
              _input!.path,
            ],
    );
    final code = await process.exitCode;
    if (identical(_process, process)) _process = null;
    if (!_closed && !_stopping && code != 0) {
      throw const MediaPreviewException(MediaPreviewFailure.failed);
    }
  });

  Future<void> _stop() async {
    final process = _process;
    if (process == null) return;
    process.kill();
    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      await process.exitCode;
    }
    if (identical(_process, process)) _process = null;
  }

  Future<void> stop() {
    _stopping = true;
    return _stop();
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    _closed = true;
    await _stop();
    await _pending;
    // A process start or directory creation may have completed during close.
    await _stop();
    final directory = _directory;
    if (directory != null && await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}
