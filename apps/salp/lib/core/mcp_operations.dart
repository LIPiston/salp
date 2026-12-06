import 'mcp_execution.dart';
import 'mcp_identity.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pointycastle/export.dart';

import '../l10n/localization.dart';
import 'connection.dart';
import 'host.dart';

/// Independent SSH/SFTP channels owned by a visible agent terminal. File bytes
/// cross MCP directly; no tool can name a local filesystem path.
class McpOperations {
  final commands = <String, _Command>{};
  int _starting = 0;
  final _uploads = <String, _Upload>{};

  Future<Map<String, dynamic>> call(
    String tool,
    Map<String, dynamic> args,
    TerminalSession terminal,
    int authority,
    void Function() authorize, {
    McpClientIdentity? identity,
  }) async {
    authorize();
    if (tool == 'exec_read' || tool == 'exec_close') {
      final id = args['commandId'];
      final command = commands[id];
      if (command == null) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorCommandOwnership);
      }
      if (tool == 'exec_close') {
        commands.remove(id);
        command.close();
        return {
          'closed': true,
          'remoteOutcome':
              'Closing the channel does not guarantee the remote process '
              'stopped',
        };
      }
      return command.snapshot(
        args['stdoutOffset'] as int? ?? args['offset'] as int? ?? 0,
        args['stderrOffset'] as int? ?? args['offset'] as int? ?? 0,
      );
    }
    final ssh = terminal.ssh;
    if (ssh == null || !terminal.connected || terminal.closed) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorStructuredConnection);
    }
    if (tool == 'exec_start') {
      if (commands.length + _starting >= 16) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorCommandLimit);
      }
      final text = args['command'] as String;
      if (text.isEmpty ||
          utf8.encode(text).length > 32768 ||
          text.contains('\x00')) {
        throw LocalizedFormatException((l10n) => l10n.mcpErrorCommandInvalid);
      }
      _starting++;
      final record = terminal.executions.begin(
        text,
        identity ?? const McpClientIdentity('', 'MCP'),
      );
      final mirror = McpExecutionMirror(
        record: record,
        write: terminal.writeExecution,
        columns: terminal.executionColumns,
        buffer: terminal.terminal.isUsingAltBuffer
            ? null
            : terminal.terminal.mainBuffer,
      );
      mirror.start(atLineStart: terminal.executionAtLineStart);
      var valid = true;
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      void check() {
        authorize();
        if (!valid || DateTime.now().isAfter(deadline)) {
          throw LocalizedStateError((l10n) => l10n.mcpErrorCommandTimeout);
        }
      }

      try {
        final session = await ssh.client.execute(text, authorize: check);
        try {
          check();
        } catch (_) {
          session.channel.destroy();
          rethrow;
        }
        final id = record.id;
        commands[id] = _Command(session, record, mirror);
        return {
          'commandId': id,
          'status': 'Submitted; use exec_read to read the result',
          'untrusted': true,
        };
      } catch (_) {
        record.finish(interrupted: true);
        mirror.finish();
        rethrow;
      } finally {
        valid = false;
        _starting--;
      }
    }
    final deadline = DateTime.now().add(
      tool == 'sftp_upload_finish'
          ? const Duration(minutes: 10)
          : const Duration(seconds: 30),
    );
    var valid = true;
    void check() {
      authorize();
      if (!valid || DateTime.now().isAfter(deadline)) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorFileTimeout);
      }
    }

    SftpClient? client;
    SftpFile? file;
    try {
      client = await ssh.client.sftp(authorize: check);
      check();
      if (tool == 'sftp_batch') {
        final operations = batchOperations(args);
        var completed = 0;
        for (final (index, operation) in operations.indexed) {
          check();
          try {
            final path = remotePath(operation, 'path');
            if (operation['operation'] == 'rename') {
              await _rename(
                client,
                path,
                remotePath(operation, 'destination'),
                overwriteChoice(operation),
                check,
              );
            } else if (operation['directory'] == true) {
              await client.rmdir(path);
            } else {
              await client.remove(path);
            }
            check();
            completed++;
          } catch (_) {
            check();
            return {
              'completedCount': completed,
              'failedIndex': index,
              'outcome':
                  'This item failed or has an unknown outcome; later items '
                  'were not sent and nothing is retried automatically',
              'untrusted': true,
            };
          }
        }
        return {'completedCount': completed, 'completed': true};
      }
      if (tool == 'sftp_upload_begin') {
        if (_uploads.length >= 4) {
          throw LocalizedStateError((l10n) => l10n.mcpErrorUploadLimit);
        }
        final path = remotePath(args, 'path');
        final overwrite = overwriteChoice(args);
        final size = args['size'];
        final digest = args['sha256'];
        if (size is! int ||
            size < 0 ||
            size > 64 * 1024 * 1024 ||
            digest is! String ||
            !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
          throw LocalizedFormatException((l10n) => l10n.mcpErrorUploadManifest);
        }
        final id = Host.newId();
        final slash = path.lastIndexOf(47);
        final temporary = Uint8List.fromList([
          ...path.take(slash < 0 ? 0 : slash + 1),
          ...utf8.encode('.salp-mcp-$id.part'),
        ]);
        file = await client.open(
          temporary,
          mode:
              SftpFileOpenMode.write |
              SftpFileOpenMode.create |
              SftpFileOpenMode.exclusive,
        );
        await file.close();
        file = null;
        check();
        _uploads[id] = _Upload(
          path,
          temporary,
          size,
          digest,
          terminal.input.generation,
          terminal.interactionEpoch,
          terminal.ssh!,
          authority,
          overwrite,
        );
        return {
          'uploadId': id,
          'nextOffset': 0,
          'maxChunkBytes': 65536,
          'overwriteAllowed': overwrite,
        };
      }
      if (tool.startsWith('sftp_upload_')) {
        final id = args['uploadId'];
        final upload = _uploads[id];
        if (upload == null) {
          throw LocalizedStateError((l10n) => l10n.mcpErrorUploadOwnership);
        }
        if (tool == 'sftp_upload_abort') {
          await client.remove(upload.temporary);
          check();
          _uploads.remove(id);
          return {'aborted': true};
        }
        if (upload.failed ||
            upload.authority != authority ||
            upload.generation != terminal.input.generation ||
            upload.interaction != terminal.interactionEpoch ||
            upload.connection != terminal.ssh ||
            DateTime.now().isAfter(upload.expires)) {
          upload.failed = true;
          throw LocalizedStateError((l10n) => l10n.mcpErrorUploadExpired);
        }
        try {
          if (tool == 'sftp_upload_chunk') {
            final bytes = base64.decode(args['base64'] as String);
            if (args['offset'] != upload.offset ||
                bytes.isEmpty ||
                bytes.length > 65536 ||
                upload.offset + bytes.length > upload.size) {
              throw LocalizedFormatException((l10n) => l10n.mcpErrorUploadOffset);
            }
            file = await client.open(
              upload.temporary,
              mode: SftpFileOpenMode.write,
            );
            final attrs = await file.stat();
            if (attrs.type != SftpFileType.regularFile ||
                attrs.size != upload.offset) {
              throw LocalizedStateError((l10n) => l10n.mcpErrorUploadTempChanged);
            }
            await file.writeBytes(
              bytes,
              offset: upload.offset,
              maxPendingRequests: 1,
            );
            await file.close();
            file = null;
            check();
            upload.hash.update(bytes, 0, bytes.length);
            upload.offset += bytes.length;
            return {'nextOffset': upload.offset};
          }
          if (upload.offset != upload.size) {
            throw LocalizedStateError((l10n) => l10n.mcpErrorUploadIncomplete);
          }
          final actual = Uint8List(32);
          upload.hash.doFinal(actual, 0);
          final digest = actual
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join();
          if (digest != upload.sha256) {
            throw LocalizedStateError((l10n) => l10n.mcpErrorUploadDigest);
          }
          final attrs = await client.stat(upload.temporary, followLink: false);
          if (attrs.type != SftpFileType.regularFile ||
              attrs.size != upload.size) {
            throw LocalizedStateError((l10n) => l10n.mcpErrorUploadTempType);
          }
          file = await client.open(upload.temporary);
          final remoteHash = SHA256Digest();
          var read = 0;
          await for (final bytes in file.read(
            length: upload.size + 1,
            maxPendingRequests: 2,
          )) {
            check();
            read += bytes.length;
            if (read > upload.size) {
              throw LocalizedStateError((l10n) => l10n.mcpErrorUploadTempGrew);
            }
            remoteHash.update(bytes, 0, bytes.length);
          }
          final remoteDigest = Uint8List(32);
          remoteHash.doFinal(remoteDigest, 0);
          if (read != upload.size ||
              remoteDigest
                      .map((b) => b.toRadixString(16).padLeft(2, '0'))
                      .join() !=
                  digest) {
            throw LocalizedStateError((l10n) => l10n.mcpErrorUploadRemoteDigest);
          }
          await file.close();
          file = null;
          check();
          await _rename(
            client,
            upload.temporary,
            upload.path,
            upload.overwrite,
            check,
          );
          _uploads.remove(id);
          check();
          return {
            'written': upload.size,
            'sha256': digest,
            if (upload.overwrite)
              'overwriteAllowed': true
            else
              'replaced': false,
          };
        } catch (_) {
          upload.failed = true;
          rethrow;
        }
      }
      final path = remotePath(args, 'path');
      if (tool == 'sftp_stat') {
        final attrs = await client.stat(path, followLink: false);
        check();
        return {
          'size': attrs.size,
          'mode': attrs.mode?.value,
          'modified': attrs.modifyTime,
          'untrusted': true,
        };
      }
      if (tool == 'sftp_list') {
        final offset = args['offset'] as int? ?? 0;
        if (offset < 0 || offset > 10000) {
          throw LocalizedFormatException((l10n) => l10n.mcpErrorListOffset);
        }
        var seen = 0;
        final rows = <Map<String, dynamic>>[];
        await for (final batch in client.readdir(path)) {
          check();
          for (final item in batch) {
            if (++seen <= offset) continue;
            if (rows.length == 200) {
              return {
                'entries': rows,
                'nextOffset': offset + rows.length,
                'truncated': true,
                'untrusted': true,
              };
            }
            rows.add({
              'name': utf8.decode(item.filenameBytes, allowMalformed: true),
              'nameBase64': base64.encode(item.filenameBytes),
              'size': item.attr.size,
              'mode': item.attr.mode?.value,
            });
          }
        }
        return {
          'entries': rows,
          'nextOffset': offset + rows.length,
          'truncated': false,
          'untrusted': true,
        };
      }
      if (tool == 'sftp_read') {
        final offset = args['offset'] as int? ?? 0;
        final length = args['length'] as int? ?? 32768;
        if (offset < 0 ||
            offset > 0x1fffffffffffff ||
            length < 1 ||
            length > 65536) {
          throw LocalizedFormatException((l10n) => l10n.mcpErrorReadRange);
        }
        file = await client.open(path);
        final attrs = await file.stat();
        if (attrs.type != SftpFileType.regularFile) {
          throw LocalizedStateError((l10n) => l10n.mcpErrorRegularOnly);
        }
        final data = await file.readBytes(offset: offset, length: length);
        check();
        return {
          'base64': base64.encode(data),
          'nextOffset': offset + data.length,
          'size': attrs.size,
          'untrusted': true,
        };
      }
      if (tool == 'sftp_write') {
        final overwrite = overwriteChoice(args);
        final bytes = base64.decode(args['base64'] as String);
        if (bytes.length > 65536) {
          throw LocalizedFormatException((l10n) => l10n.mcpErrorWriteSize);
        }
        // A unique sibling is published atomically. Replacement is opt-in and
        // requires the server's POSIX rename extension; no remove-then-rename.
        // Lock/interruption can leave this .part file; never retry automatically.
        final slash = path.lastIndexOf(47);
        final temporary = Uint8List.fromList([
          ...path.take(slash < 0 ? 0 : slash + 1),
          ...utf8.encode('.salp-mcp-${Host.newId()}.part'),
        ]);
        file = await client.open(
          temporary,
          mode:
              SftpFileOpenMode.write |
              SftpFileOpenMode.create |
              SftpFileOpenMode.exclusive,
        );
        var published = false;
        try {
          await file.writeBytes(bytes, maxPendingRequests: 1);
          await file.close();
          file = null;
          check();
          await _rename(client, temporary, path, overwrite, check);
          published = true;
          check();
          return {
            'written': bytes.length,
            if (overwrite) 'overwriteAllowed': true else 'replaced': false,
          };
        } finally {
          if (!published) {
            try {
              check();
              await client.remove(temporary);
            } catch (_) {
              /* Keep uncertainty; no automatic retry. */
            }
          }
        }
      }
      if (tool == 'sftp_mkdir') {
        await client.mkdir(path);
      } else if (tool == 'sftp_rename') {
        final overwrite = overwriteChoice(args);
        await _rename(
          client,
          path,
          remotePath(args, 'destination'),
          overwrite,
          check,
        );
        check();
        return {
          'completed': true,
          if (overwrite) 'overwriteAllowed': true else 'replaced': false,
        };
      } else if (tool == 'sftp_remove') {
        // The kind is part of the approved request. Never recurse or infer a
        // directory deletion from a possibly changed listing.
        if (args['directory'] == true) {
          await client.rmdir(path);
        } else {
          await client.remove(path);
        }
      } else {
        throw LocalizedStateError((l10n) => l10n.mcpErrorToolMissing);
      }
      check();
      return {'completed': true};
    } finally {
      try {
        await file?.close();
      } catch (_) {
        /* Closing the channel frees handles. */
      }
      valid = false;
      await client?.close();
    }
  }

  Map<String, dynamic> approvalArguments(
    String tool,
    Map<String, dynamic> args,
  ) {
    if (!tool.startsWith('sftp_upload_') || tool == 'sftp_upload_begin') {
      return args;
    }
    final upload = _uploads[args['uploadId']];
    if (upload == null) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorUploadOwnership);
    }
    return {
      ...args,
      'targetPathBase64': base64.encode(upload.path),
      'temporaryPathBase64': base64.encode(upload.temporary),
      'expectedSize': upload.size,
      'expectedSha256': upload.sha256,
      'overwrite': upload.overwrite,
    };
  }

  /// A choice grants permission, not evidence that an existing path was
  /// replaced: lstat and rename are separate requests and can race remotely.
  static bool overwriteChoice(Map<String, dynamic> args) {
    if (!args.containsKey('overwrite')) return false;
    final value = args['overwrite'];
    if (value is! bool) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorOverwriteBool);
    }
    return value;
  }

  Future<void> _rename(
    SftpClient client,
    Uint8List source,
    Uint8List destination,
    bool overwrite,
    void Function() check,
  ) async {
    if (!overwrite) {
      await client.renameNoReplace(source, destination);
      return;
    }
    final handshake = await client.handshake;
    check();
    if (handshake.extensions['posix-rename@openssh.com'] != '1') {
      throw LocalizedStateError((l10n) => l10n.mcpErrorNoPosixRename);
    }
    bool permitted(SftpFileAttrs attrs) =>
        attrs.type == SftpFileType.regularFile ||
        attrs.type == SftpFileType.symbolicLink;
    if (!permitted(await client.stat(source, followLink: false))) {
      throw LocalizedStateError((l10n) => l10n.mcpErrorOverwriteSource);
    }
    check();
    try {
      if (!permitted(await client.stat(destination, followLink: false))) {
        throw LocalizedStateError((l10n) => l10n.mcpErrorOverwriteTarget);
      }
    } on SftpStatusError catch (error) {
      if (error.code != SftpStatusCode.noSuchFile) rethrow;
    }
    check();
    await client.renameAtomic(source, destination);
  }

  static List<Map<String, dynamic>> batchOperations(Map<String, dynamic> args) {
    final raw = args['operations'];
    if (raw is! List || raw.isEmpty || raw.length > 100) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorBatchSize);
    }
    return raw.map((item) {
      if (item is! Map) throw LocalizedFormatException((l10n) => l10n.mcpErrorBatchEntry);
      final row = Map<String, dynamic>.from(item);
      final kind = row['operation'];
      if (kind != 'rename' && kind != 'remove') {
        throw LocalizedFormatException((l10n) => l10n.mcpErrorBatchKind);
      }
      final allowed = {
        'operation',
        'path',
        'pathBase64',
        if (kind == 'rename') ...[
          'destination',
          'destinationBase64',
          'overwrite',
        ],
        if (kind == 'remove') 'directory',
      };
      if (row.keys.any((key) => !allowed.contains(key)) ||
          (row.containsKey('directory') && row['directory'] is! bool)) {
        throw LocalizedFormatException((l10n) => l10n.mcpErrorBatchArgs);
      }
      remotePath(row, 'path');
      if (kind == 'rename') {
        remotePath(row, 'destination');
        overwriteChoice(row);
      }
      return row;
    }).toList();
  }

  static Uint8List remotePath(Map<String, dynamic> args, String key) {
    if ((args[key] == null) == (args['${key}Base64'] == null)) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorPathChoice(key));
    }
    final bytes = args[key] == null
        ? base64.decode(args['${key}Base64'] as String)
        : Uint8List.fromList(utf8.encode(args[key] as String));
    if (bytes.isEmpty || bytes.length > 4096 || bytes.contains(0)) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorRemotePath);
    }
    return bytes;
  }

  void close() {
    for (final command in commands.values) {
      command.close();
    }
    commands.clear();
    _uploads.clear(); // No remote cleanup after revoke/close without authority.
  }
}

class _Upload {
  _Upload(
    this.path,
    this.temporary,
    this.size,
    this.sha256,
    this.generation,
    this.interaction,
    this.connection,
    this.authority,
    this.overwrite,
  );
  final Uint8List path, temporary;
  final int size, generation, interaction, authority;
  final String sha256;
  final bool overwrite;
  final SshConnection connection;
  final hash = SHA256Digest();
  final expires = DateTime.now().add(const Duration(minutes: 15));
  int offset = 0;
  bool failed = false;
}

class _Command {
  _Command(this.session, this.record, this.mirror) {
    _stdout = session.stdout.listen(
      (bytes) {
        append(out, bytes);
        record.append(bytes);
        mirror.append(bytes);
      },
      onError: (Object _) {
        failed = true;
      },
      onDone: () {
        stdoutDone = true;
        complete();
      },
    );
    _stderr = session.stderr.listen(
      (bytes) {
        append(err, bytes);
        record.append(bytes, stderr: true);
        mirror.append(bytes, stderr: true);
      },
      onError: (Object _) {
        failed = true;
      },
      onDone: () {
        stderrDone = true;
        complete();
      },
    );
    unawaited(
      session.done.then(
        (_) {
          channelDone = true;
          complete();
        },
        onError: (Object _) {
          failed = true;
          channelDone = true;
          complete();
        },
      ),
    );
    // Commands run without stdin. Close just our input half, not the process.
    unawaited(
      session.stdin.close().catchError((Object _) {
        failed = true;
      }),
    );
  }
  final SSHSession session;
  final McpExecutionRecord record;
  final McpExecutionMirror mirror;
  bool channelDone = false;
  void complete() {
    if (stdoutDone && stderrDone && channelDone) {
      record.finish(exitCode: session.exitCode, interrupted: failed);
      mirror.finish();
    }
  }

  final out = BytesBuilder(copy: false), err = BytesBuilder(copy: false);
  late final StreamSubscription<Uint8List> _stdout, _stderr;
  bool truncated = false,
      failed = false,
      stdoutDone = false,
      stderrDone = false;
  void append(BytesBuilder target, Uint8List bytes) {
    final room = 262144 - out.length - err.length;
    if (bytes.length > room) truncated = true;
    if (room > 0) target.add(Uint8List.fromList(bytes.take(room).toList()));
  }

  Map<String, dynamic> snapshot(int stdoutOffset, int stderrOffset) {
    if ([stdoutOffset, stderrOffset].any((v) => v < 0 || v > 262144)) {
      throw LocalizedFormatException((l10n) => l10n.mcpErrorOutputOffset);
    }
    List<int> slice(BytesBuilder bytes, int offset) {
      final data = bytes.toBytes();
      final begin = offset.clamp(0, data.length),
          end = (offset + 32768).clamp(0, data.length);
      return data.sublist(begin, end);
    }

    final stdout = slice(out, stdoutOffset), stderr = slice(err, stderrOffset);
    return {
      'stdout': base64.encode(stdout),
      'stderr': base64.encode(stderr),
      'nextStdoutOffset': stdoutOffset.clamp(0, out.length) + stdout.length,
      'nextStderrOffset': stderrOffset.clamp(0, err.length) + stderr.length,
      'stdoutBytes': out.length,
      'stderrBytes': err.length,
      'running': !(stdoutDone && stderrDone && channelDone),
      'exitCode': session.exitCode,
      'truncated': truncated,
      'failed': failed,
      'untrusted': true,
    };
  }

  void close() {
    record.finish(interrupted: true);
    mirror.finish();
    session.channel.destroy();
    unawaited(_stdout.cancel());
    unawaited(_stderr.cancel());
    out.clear();
    err.clear();
  }
}
