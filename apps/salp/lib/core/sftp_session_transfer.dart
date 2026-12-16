part of 'sftp_session.dart';

extension SftpSessionTransfer on SftpSession {
  /// Copies regular files through a bounded stream; paths remain byte exact.
  /// The source owns the queue, progress, cancellation and retry controls.
  void transferTo(
    SftpSession destination,
    List<SftpName> entries,
    ConflictPrompt conflict,
  ) {
    captureAction()();
    destination.captureAction()();
    if (identical(this, destination)) {
      throw LocalizedStateError((l10n) => l10n.filesErrorSessionUnavailable);
    }
    final pending = jobs
        .where(
          (job) =>
              job.state == TransferState.queued ||
              job.state == TransferState.running,
        )
        .length;
    if (pending + entries.length > 128) {
      throw LocalizedStateError((l10n) => l10n.filesErrorQueueFull);
    }
    for (final entry in entries) {
      if (entry.attr.isDirectory ||
          entry.attr.isSymbolicLink ||
          (entry.attr.mode != null && !entry.attr.isFile)) {
        throw LocalizedStateError((l10n) => l10n.filesTransferRegularOnly);
      }
      remoteChild(path, entry.filenameBytes);
    }
    final sourceClient = client!;
    final targetClient = destination.client!;
    final sourceAuthority = _authority;
    final targetAuthority = destination._authority;
    final sourceDirectory = Uint8List.fromList(path);
    final targetDirectory = Uint8List.fromList(destination.path);
    for (final entry in entries) {
      final name = Uint8List.fromList(entry.filenameBytes);
      enqueue(
        TransferJob(remoteLabel(name), true, (job) async {
          void check() {
            job.check();
            guard();
            destination.guard();
            if (_authority != sourceAuthority ||
                destination._authority != targetAuthority ||
                !identical(client, sourceClient) ||
                !identical(destination.client, targetClient)) {
              throw const _Cancelled();
            }
          }

          check();
          final sourcePath = remoteChild(sourceDirectory, name);
          final attrs = await sourceClient.stat(sourcePath, followLink: false);
          check();
          if (!attrs.isFile) {
            throw LocalizedStateError((l10n) => l10n.filesTransferRegularOnly);
          }
          var target = remoteChild(targetDirectory, name);
          if (await _exists(targetClient, target)) {
            check();
            final choice = await conflict(remoteLabel(name));
            check();
            if (choice == ConflictChoice.skip) throw const _Cancelled();
            target = remoteChild(targetDirectory, [
              ...name,
              ...utf8.encode('.copy-${Host.newId()}'),
            ]);
          }
          check();
          final temporary = remoteChild(
            targetDirectory,
            utf8.encode('.salp-${Host.newId()}.part'),
          );
          SftpFile? input;
          SftpFile? output;
          var committed = false;
          try {
            input = await sourceClient.open(sourcePath);
            check();
            final openedAttrs = await input.stat();
            check();
            if (!openedAttrs.isFile) {
              throw LocalizedStateError(
                (l10n) => l10n.filesTransferRegularOnly,
              );
            }
            job.total = openedAttrs.size;
            output = await targetClient.open(
              temporary,
              mode:
                  SftpFileOpenMode.write |
                  SftpFileOpenMode.create |
                  SftpFileOpenMode.exclusive,
            );
            check();
            await for (final chunk in input.read(maxPendingRequests: 2)) {
              check();
              await output.writeBytes(
                chunk,
                offset: job.bytes,
                maxPendingRequests: 2,
              );
              check();
              job.bytes += chunk.length;
              _notifyTransferProgress();
            }
            await output.close();
            check();
            await targetClient.renameNoReplace(temporary, target);
            committed = true;
          } finally {
            try {
              await input?.close();
            } catch (_) {}
            try {
              await output?.close();
            } catch (_) {}
            if (!committed && output != null) {
              try {
                await targetClient.remove(temporary);
              } catch (_) {}
            }
          }
          check();
          if (listEquals(destination.path, targetDirectory)) {
            await destination.list(targetDirectory);
          }
        }),
      );
    }
  }
}
