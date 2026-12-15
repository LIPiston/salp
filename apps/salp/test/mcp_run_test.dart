import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/connection.dart';
import 'package:salp/core/mcp_error.dart';
import 'package:salp/core/mcp_identity.dart';
import 'package:salp/core/mcp_operations.dart';

// Control only the low-level channel boundary; exercise the real aggregator.
class ChannelFixture extends McpOperations {
  ChannelFixture({
    this.known = false,
    this.exitCode,
    this.exitSignal,
    this.fail,
  });

  final bool known;
  final int? exitCode;
  final String? exitSignal;
  final String? fail;

  @override
  Future<Map<String, dynamic>> call(
    String tool,
    Map<String, dynamic> args,
    TerminalSession terminal,
    int authority,
    void Function() authorize, {
    McpClientIdentity? identity,
    void Function(String)? onSubmissionState,
  }) async {
    authorize();
    if (tool == 'exec_start') {
      if (fail == 'preflight') {
        throw McpRemoteError('COMMAND_CHANNEL_LIMIT', 'No channel available');
      }
      onSubmissionState?.call('unknown');
      if (fail == 'start') throw TimeoutException('Channel setup timed out');
      onSubmissionState?.call('submitted');
      if (fail == 'after_submit') {
        throw McpRemoteError('SESSION_CONTEXT_CHANGED', 'Context changed');
      }
      return {'commandId': 'command', 'untrusted': true};
    }
    return {
      'version': 1,
      'stdout': base64.encode(utf8.encode('x' * 5001)),
      'stderr': '',
      'stdoutEncoding': 'base64',
      'stderrEncoding': 'base64',
      'stdoutOffset': 0,
      'stderrOffset': 0,
      'nextStdoutOffset': 5001,
      'nextStderrOffset': 0,
      'stdoutBytes': 5001,
      'stderrBytes': 0,
      'running': !known,
      'hasMore': false,
      'remoteStatusKnown': known,
      'exitCode': exitCode,
      'exitSignal': exitSignal,
      'truncated': false,
      'failed': false,
      'untrusted': true,
    };
  }
}

void main() {
  late TerminalSession terminal;
  setUp(() => terminal = TerminalSession('run'));
  tearDown(() => terminal.close());

  for (final (known, exitCode, signal) in [
    (true, 0, null),
    (true, 7, null),
    (true, null, 'TERM'),
    (false, null, null),
  ]) {
    test(
      'truncation guidance follows known=$known exit=$exitCode/$signal',
      () async {
        final result = await ChannelFixture(
          known: known,
          exitCode: exitCode,
          exitSignal: signal,
        ).run({'command': 'large', 'maxOutputBytes': 128}, terminal, 0, () {});
        expect(result['status'], 'OUTPUT_TRUNCATED');
        expect(result['ok'], false);
        expect(result['stdoutBytes'], 128);
        expect(result['nextStdoutOffset'], 5001);
        expect(result['remoteStatusKnown'], known);
        expect(result['exitCode'], exitCode);
        expect(result['exitSignal'], signal);
        final action = result['nextAction'] as String;
        expect(action, contains('不要重放'));
        if (known) {
          expect(action, contains('已结束'));
          expect(action, isNot(contains('可能仍在运行')));
        } else {
          expect(action, contains('可能仍在运行'));
        }
        expect(action, contains('不能续读'));
      },
    );
  }

  for (final (failure, state, status) in [
    ('preflight', 'not_submitted', 'FAILED_TO_START'),
    ('start', 'unknown', 'UNKNOWN'),
    ('after_submit', 'submitted', 'UNKNOWN'),
  ]) {
    test(
      'a missing commandId does not imply no submission: $failure',
      () async {
        final result = await ChannelFixture(
          fail: failure,
        ).run({'command': 'write once', 'timeoutMs': 100}, terminal, 0, () {});
        expect(result['commandId'], isNull);
        expect(result['phase'], 'command_start');
        expect(result['submissionState'], state);
        expect(result['status'], status);
        expect(result['remoteStatusKnown'], false);
        expect(result['error']['retryable'], false);
        if (failure == 'start') {
          expect(result['timedOut'], true);
          expect(result['timeoutMs'], 100);
        }
      },
    );
  }
}
