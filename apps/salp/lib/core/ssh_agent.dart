import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../l10n/localization.dart';
import 'windows_agent_pipe.dart';

/// OpenSSH agent protocol, one bounded request per local socket connection.
/// Agent forwarding is intentionally separate; this only signs local auth.
class DesktopSshAgent {
  DesktopSshAgent(this.path, this.authorize);
  final String path;
  final void Function() authorize;
  static const _limit = 256 * 1024;

  Future<Uint8List> _request(Uint8List payload) async {
    authorize();
    if (Platform.isAndroid) throw UnsupportedError(appStrings.transportErrorAgentAndroid);
    if (payload.isEmpty || payload.length > _limit) {
      throw LocalizedStateError(
        (l10n) => l10n.transportErrorAgentLength,
      );
    }
    if (Platform.isWindows) {
      return windowsAgentRequest(path, payload, authorize);
    }
    if (path.isEmpty) {
      throw LocalizedStateError(
        (l10n) => l10n.transportErrorAgentSocket,
      );
    }
    final socket = await Socket.connect(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
      timeout: const Duration(seconds: 5),
    );
    final reader = StreamIterator<Uint8List>(socket);
    var buffered = Uint8List(0);
    Future<bool> next() async {
      authorize();
      final revoked = Completer<bool>();
      final timer = Timer.periodic(const Duration(milliseconds: 20), (_) {
        try {
          authorize();
        } catch (error, stack) {
          if (!revoked.isCompleted) revoked.completeError(error, stack);
        }
      });
      try {
        return await Future.any([
          reader.moveNext().timeout(const Duration(seconds: 15)),
          revoked.future,
        ]);
      } finally {
        timer.cancel();
      }
    }

    Future<Uint8List> read(int count) async {
      while (buffered.length < count) {
        if (!await next()) {
          throw LocalizedStateError(
            (l10n) => l10n.transportErrorAgentIncomplete,
          );
        }
        if (buffered.length + reader.current.length > _limit + 4) {
          throw LocalizedStateError(
            (l10n) => l10n.transportErrorAgentResponseTooLarge,
          );
        }
        buffered = Uint8List.fromList([...buffered, ...reader.current]);
      }
      final result = Uint8List.fromList(buffered.sublist(0, count));
      buffered = Uint8List.fromList(buffered.sublist(count));
      return result;
    }

    try {
      authorize();
      socket.add(_uint32(payload.length));
      socket.add(payload);
      await socket.flush();
      final length = ByteData.sublistView(await read(4)).getUint32(0);
      if (length < 1 || length > _limit) {
        throw LocalizedStateError(
          (l10n) => l10n.transportErrorAgentResponseLength,
        );
      }
      final reply = await read(length);
      authorize();
      return reply;
    } finally {
      socket.destroy();
      await reader.cancel();
    }
  }

  Future<List<SSHIdentity>> identities() async {
    final reader = _AgentReader(await _request(Uint8List.fromList([11])));
    if (reader.byte() != 12) {
      throw LocalizedStateError(
        (l10n) => l10n.transportErrorAgentListRejected,
      );
    }
    final count = reader.uint32();
    if (count > 128) {
      throw LocalizedStateError(
        (l10n) => l10n.transportErrorAgentTooManyKeys,
      );
    }
    final result = <SSHIdentity>[];
    for (var i = 0; i < count; i++) {
      final key = reader.string();
      reader.string(); // Comments are not needed for authentication or logged.
      final type = SSHHostKey.getType(key);
      final algorithm = type == 'ssh-rsa' ? 'rsa-sha2-512' : type;
      if (![
        'ssh-ed25519',
        'rsa-sha2-512',
        'ecdsa-sha2-nistp256',
        'ecdsa-sha2-nistp384',
        'ecdsa-sha2-nistp521',
      ].contains(algorithm)) {
        continue;
      }
      result.add(
        SSHIdentity.custom(
          type: algorithm,
          publicKey: SSHRawHostKey(key),
          shouldProbe: true,
          signer: (data) async {
            authorize();
            final answer = _AgentReader(
              await _request(
                Uint8List.fromList([
                  13,
                  ..._string(key),
                  ..._string(data),
                  ..._uint32(type == 'ssh-rsa' ? 4 : 0),
                ]),
              ),
            );
            if (answer.byte() != 14) {
              throw LocalizedStateError(
                (l10n) => l10n.transportErrorAgentSignRejected,
              );
            }
            final signature = answer.string();
            if (SSHSignature.getType(signature) != algorithm) {
              throw LocalizedStateError(
                (l10n) => l10n.transportErrorAgentAlgorithmMismatch,
              );
            }
            return SSHRawSignature(signature);
          },
        ),
      );
    }
    if (result.isEmpty) {
      throw LocalizedStateError(
        (l10n) => l10n.transportErrorAgentNoKeys,
      );
    }
    return result;
  }
}

Uint8List _uint32(int value) =>
    (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
List<int> _string(Uint8List value) => [..._uint32(value.length), ...value];

class _AgentReader {
  _AgentReader(this.bytes);
  final Uint8List bytes;
  int offset = 0;
  int byte() {
    if (offset >= bytes.length) {
      throw LocalizedFormatException(
        (l10n) => l10n.transportErrorAgentTruncated,
      );
    }
    return bytes[offset++];
  }

  int uint32() {
    if (bytes.length - offset < 4) {
      throw LocalizedFormatException(
        (l10n) => l10n.transportErrorAgentTruncated,
      );
    }
    final value = ByteData.sublistView(bytes, offset, offset + 4).getUint32(0);
    offset += 4;
    return value;
  }

  Uint8List string() {
    final length = uint32();
    if (length > bytes.length - offset) {
      throw LocalizedFormatException(
        (l10n) => l10n.transportErrorAgentFieldTruncated,
      );
    }
    final value = Uint8List.fromList(bytes.sublist(offset, offset + length));
    offset += length;
    return value;
  }
}
