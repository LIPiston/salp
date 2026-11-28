import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/ssh_channel.dart';
import 'package:dartssh2/src/ssh_message.dart';
import 'package:dartssh2/src/message/msg_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a queued packet retains its authorization across lock and unlock',
    () async {
      var epoch = 0;
      final captured = Completer<void>();
      var captures = 0;
      final sent = <SSHMessage>[];
      final channel = SSHChannelController(
        localId: 0,
        localMaximumPacketSize: 32768,
        localInitialWindowSize: 65536,
        remoteId: 1,
        remoteInitialWindowSize: 9,
        remoteMaximumPacketSize: 32768,
        sendMessage: sent.add,
      );
      final client = SftpClient(
        channel.channel,
        captureAuthorization: () {
          final generation = epoch;
          if (++captures == 2) captured.complete();
          return () {
            if (generation != epoch) throw StateError('revoked');
          };
        },
      );
      channel.handleMessage(
        SSH_Message_Channel_Data(
          recipientChannel: 0,
          data: Uint8List.fromList([0, 0, 0, 5, 2, 0, 0, 0, 3]),
        ),
      );
      final rejected = expectLater(
        client.stat('/old-packet'),
        throwsStateError,
      );
      await captured.future;
      epoch++;
      channel.handleMessage(
        SSH_Message_Channel_Window_Adjust(
          recipientChannel: 0,
          bytesToAdd: 65536,
        ),
      );
      await rejected;
      await client.done.timeout(const Duration(seconds: 1));
      expect(client.isClosed, isTrue);
      expect(
        sent.whereType<SSH_Message_Channel_Data>(),
        hasLength(1),
        reason: 'Only INIT was sent; old STAT must never leave after unlock',
      );
      await client.close();
    },
  );

  test(
    'request timeout reports subsystem termination without waiting for SSH',
    () async {
      final channel = SSHChannelController(
        localId: 0,
        localMaximumPacketSize: 32768,
        localInitialWindowSize: 65536,
        remoteId: 1,
        remoteInitialWindowSize: 65536,
        remoteMaximumPacketSize: 32768,
        sendMessage: (_) {},
      );
      final client = SftpClient(
        channel.channel,
        requestTimeout: const Duration(milliseconds: 40),
      );
      await client.done.timeout(const Duration(seconds: 1));
      expect(client.isClosed, isTrue);
      await expectLater(client.stat('/late'), throwsA(isA<TimeoutException>()));
      await client.close();
    },
  );
}
