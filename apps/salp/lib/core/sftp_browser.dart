import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import '../l10n/localization.dart';
import 'sftp_session.dart';
import 'sftp_browser_state.dart';

export 'sftp_browser_state.dart' show SftpSort;

String sftpEntryKey(SftpName entry) => base64.encode(entry.filenameBytes);

bool canDownloadEntry(SftpName entry) =>
    !entry.attr.isDirectory &&
    !entry.attr.isSymbolicLink &&
    (entry.attr.mode == null || entry.attr.isFile);

List<SftpName> browseSftpEntries(
  List<SftpName> entries, {
  String query = '',
  bool showHidden = true,
  SftpSort sort = SftpSort.name,
  bool ascending = true,
}) {
  final needle = query.toLowerCase();
  final result = entries
      .where(
        (entry) =>
            (showHidden || entry.filenameBytes.firstOrNull != 46) &&
            remoteLabel(entry.filenameBytes).toLowerCase().contains(needle),
      )
      .toList();
  result.sort((a, b) {
    if (a.attr.isDirectory != b.attr.isDirectory) {
      return a.attr.isDirectory ? -1 : 1;
    }
    var order = switch (sort) {
      SftpSort.name => remoteLabel(
        a.filenameBytes,
      ).toLowerCase().compareTo(remoteLabel(b.filenameBytes).toLowerCase()),
      SftpSort.size => (a.attr.size ?? -1).compareTo(b.attr.size ?? -1),
      SftpSort.modified => (a.attr.modifyTime ?? -1).compareTo(
        b.attr.modifyTime ?? -1,
      ),
    };
    if (order == 0) {
      order = remoteLabel(a.filenameBytes)
          .compareTo(remoteLabel(b.filenameBytes));
    }
    if (order == 0) order = sftpEntryKey(a).compareTo(sftpEntryKey(b));
    return ascending ? order : -order;
  });
  return result;
}

String fileSizeLabel(int? bytes) {
  if (bytes == null) return appStrings.filesUnknownSize;
  if (bytes < 1024) return '$bytes B';
  var value = bytes.toDouble();
  var unit = 0;
  const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value < 10 ? 1 : 0)} ${units[unit]}';
}

String fileModifiedLabel(int? seconds) {
  if (seconds == null) return '';
  final time = DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}
