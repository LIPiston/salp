import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'android_documents.dart';

typedef SaveFileOperation = Future<Uri?> Function({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
});

/// The OS picker temporarily covers our Activity. Keep that one operation
/// alive; an actual screen lock still invalidates it through PlatformLock.
class PlatformFiles {
  static int _pending = 0;
  static bool get active => _pending != 0;

  @visibleForTesting
  static SaveFileOperation? saveFileOverrideForTesting;

  static Future<T> _pick<T>(Future<T> Function() operation) async {
    _pending++;
    try {
      return await operation();
    } finally {
      _pending--;
    }
  }

  static Future<List<PlatformFile>> pickFiles() => _pick(FilePicker.pickFiles);
  static Future<PlatformFile?> pickFile() => _pick(FilePicker.pickFile);
  static Future<Uri?> pickDirectory() => _pick(FilePicker.pickDirectory);
  static Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) => _pick(
    () =>
        saveFileOverrideForTesting?.call(
          fileName: fileName,
          bytes: bytes,
          mimeType: mimeType,
        ) ??
        FilePicker.saveFile(
          fileName: fileName,
          bytes: bytes,
          mimeType: mimeType,
        ),
  );
  static Future<String?> chooseAndroidDirectory() =>
      _pick(AndroidDocuments.chooseDirectory);
}
