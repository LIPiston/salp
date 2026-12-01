import 'package:flutter/services.dart';

import '../l10n/localization.dart';

/// A [PlatformException] whose [message] follows the active app language while
/// its [code] is preserved for callers that branch on it.
class LocalizedPlatformException extends PlatformException
    implements LocalizedException {
  LocalizedPlatformException(
    this._message, {
    required String code,
    dynamic details,
    String? stacktrace,
  }) : super(
         code: code,
         message: '',
         details: details,
         stacktrace: stacktrace,
       );

  final String Function(AppLocalizations) _message;

  @override
  String? get message => _message(appStrings);
}

/// Android SAF streams. A content URI is never treated as a filesystem path.
class AndroidDocuments {
  static const channel = MethodChannel('dev.salp/documents');

  /// Replaces the native prose with deferred text but keeps the stable code:
  /// `sftp_session` catches `conflict` to offer skip/keep-both.
  static PlatformException _localized(PlatformException error) {
    String Function(AppLocalizations) message;
    switch (error.code) {
      case 'conflict':
        message = (l10n) => l10n.storageDocumentsConflict;
        break;
      case 'busy':
        message = (l10n) => l10n.storageDocumentsPickerBusy;
        break;
      case 'unavailable':
        message = (l10n) => l10n.storageDocumentsPickerUnavailable;
        break;
      case 'permission':
        message = (l10n) => l10n.storageDocumentsPermission;
        break;
      case 'closed':
        message = (l10n) => l10n.storageDocumentsClosed;
        break;
      case 'document_io':
        message = (l10n) => l10n.storageDocumentsIoFailed;
        break;
      default:
        message = (l10n) => l10n.storageDocumentsFailed;
    }
    return LocalizedPlatformException(
      message,
      code: error.code,
      details: error.details,
      stacktrace: error.stacktrace,
    );
  }

  static Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw _localized(error);
    }
  }

  static Future<Map<String, int>> recoveryStatus() async {
    try {
      return await channel.invokeMapMethod<String, int>('recovery') ?? {};
    } on PlatformException catch (error) {
      throw _localized(error);
    }
  }

  static Future<String?> chooseDirectory() => _invoke<String>('chooseDirectory');

  static Future<String> create(
    String directory,
    String name, {
    bool keepBoth = false,
  }) async {
    final id = await _invoke<String>('create', {
      'directory': directory,
      'name': name,
      'keepBoth': keepBoth,
    });
    if (id == null) {
      throw LocalizedStateError((l10n) => l10n.storageDocumentCreateFailed);
    }
    return id;
  }

  static Future<void> write(String id, Uint8List bytes) async {
    for (var offset = 0; offset < bytes.length; offset += 65536) {
      await _invoke<void>('write', {
        'id': id,
        'bytes': Uint8List.sublistView(
          bytes,
          offset,
          (offset + 65536).clamp(0, bytes.length),
        ),
      });
    }
  }

  static Future<void> finish(String id) => _invoke<void>('finish', {'id': id});

  static Future<void> abort(String id) => _invoke<void>('abort', {'id': id});
}
