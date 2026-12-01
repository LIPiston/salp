import 'dart:typed_data';

import '../l10n/localization.dart';

/// Bound allocation before appending a file-picker chunk and recheck the modal's
/// authority across every asynchronous boundary, including end of stream.
Future<Uint8List> readBounded(
  Stream<List<int>> stream, {
  required int maxBytes,
  required void Function() authorize,
}) async {
  authorize();
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    authorize();
    if (chunk.length > maxBytes - bytes.length) {
      throw LocalizedFormatException((l10n) => l10n.storageFileTooLarge);
    }
    bytes.add(chunk);
  }
  authorize();
  return bytes.takeBytes();
}
