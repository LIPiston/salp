import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';

import 'connection.dart';
import 'host.dart';
import 'repository.dart';
import 'local_commit.dart';
import 'android_documents.dart';
import 'sftp_browser_state.dart';

import 'package:flutter/services.dart';

enum ConflictChoice { skip, keepBoth }

enum TransferState { queued, running, complete, cancelled, failed }

typedef ConflictPrompt = Future<ConflictChoice> Function(String name);

Uint8List remoteChild(Uint8List directory, List<int> name) {
  if (name.isEmpty ||
      name.contains(0) ||
      name.contains(47) ||
      listEquals(name, [46]) ||
      listEquals(name, [46, 46])) {
    throw const FormatException('无效远端文件名');
  }
  return Uint8List.fromList([
    ...directory,
    if (directory.isEmpty || directory.last != 47) 47,
    ...name,
  ]);
}

String remoteLabel(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } catch (_) {
    return bytes
        .map(
          (b) => b >= 32 && b < 127
              ? String.fromCharCode(b)
              : '\\x${b.toRadixString(16).padLeft(2, '0')}',
        )
        .join();
  }
}

class TransferJob {
  TransferJob(this.name, this.upload, this.run);
  final String name;
  final bool upload;
  final Future<void> Function(TransferJob) run;
  TransferState state = TransferState.queued;
  int bytes = 0;
  int? total;
  String? error;
  bool cancelled = false;
  bool interrupted = false;
  bool _active = false;
  void check() {
    if (cancelled) throw const _Cancelled();
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

class _ChangedHostRoute implements Exception {}

class SftpSession extends ChangeNotifier {
  SftpSession(this.host);
  final Host host;
  final browser = SftpBrowserState();
  SshConnection? connection;
  SftpClient? client;
  Uint8List path = Uint8List.fromList([46]);
  List<SftpName> entries = [];
  final jobs = <TransferJob>[];
  String status = '连接中';
  String? error;
  bool loading = false, closed = false, locked = false, _running = false;
  bool connecting = false;
  bool directoryReady = false;
  int _transport = 0;
  List<String>? _route;
  int _listing = 0;
  int _authority = 0;
  int _navigation = 0;
  final _history = <Uint8List>[];
  int _historyIndex = -1;
  Uint8List? _initialPath;

  bool get available =>
      client != null && !client!.isClosed && !closed && !locked;
  bool get canGoBack =>
      available && !connecting && !loading && _historyIndex > 0;
  bool get canGoForward =>
      available &&
      !connecting &&
      !loading &&
      _historyIndex + 1 < _history.length;

  List<String> _routeFor(Repository repo) {
    final current =
        repo.hosts.where((h) => h.id == host.id).firstOrNull ?? host;
    return [
      for (final h in [...current.jumpIds.map(repo.host), current])
        '${h.id}\x00${h.endpoint}\x00${h.username}\x00${h.protocol.name}',
    ];
  }

  Future<void> open(
    Repository repo,
    VerifyHost verify,
    PromptAuth prompt,
  ) async {
    if (closed || locked || repo.locked || connecting || available) return;
    connecting = true;
    directoryReady = false;
    final restore = _initialPath != null;
    final target = Uint8List.fromList(path);
    final oldClient = client;
    final oldConnection = connection;
    client = null;
    connection = null;
    final transport = ++_transport;
    _listing++;
    _interruptTransfers();
    status = restore ? '重新连接中' : '连接中';
    error = null;
    final authority = repo.epoch;
    final generation = ++_authority;
    void check() {
      repo.checkAuthority(authority);
      if (closed ||
          locked ||
          generation != _authority ||
          transport != _transport) {
        throw StateError('文件连接上下文已失效');
      }
    }

    SshConnection? opened;
    SftpClient? subsystem;
    notifyListeners();
    try {
      await _quietClose(oldClient, oldConnection);
      check();
      final route = _routeFor(repo);
      if (_route != null && !listEquals(route, _route)) {
        throw _ChangedHostRoute();
      }
      _route ??= route;
      opened = await SshConnection.connect(
        repo,
        host,
        verify,
        prompt,
        authorize: check,
      );
      check();
      subsystem = await opened.client.sftp(
        authorize: () {
          if (closed || locked || repo.locked || transport != _transport) {
            throw StateError('文件连接上下文已失效');
          }
        },
        captureAuthorization: () {
          final epoch = _authority;
          return () {
            if (closed ||
                locked ||
                repo.locked ||
                transport != _transport ||
                epoch != _authority ||
                (connecting && epoch != generation)) {
              throw StateError('文件操作上下文已失效');
            }
          };
        },
      );
      check();
      final home = await subsystem.absoluteBytes('.');
      check();
      if (subsystem.isClosed) throw StateError('文件连接已经结束');
      connection = opened;
      client = subsystem;
      final observed = subsystem;
      void disconnected() => _transportEnded(transport, observed);
      unawaited(subsystem.done.then((_) => disconnected()));
      unawaited(
        opened.client.done.then(
          (_) => disconnected(),
          onError: (Object _) => disconnected(),
        ),
      );
      _initialPath = Uint8List.fromList(home);
      if (!restore) path = Uint8List.fromList(home);
      status = '已连接';
      await list(restore ? target : home);
    } catch (e) {
      await _quietClose(subsystem, opened);
      if (!closed && transport == _transport) {
        client = null;
        connection = null;
        directoryReady = false;
        status = '连接失败';
        error = e is TrustSaved
            ? e.toString()
            : e is _ChangedHostRoute
            ? '主机连接配置已更改，请从主机总览重新打开文件传输。'
            : 'SFTP 连接失败，请检查网络、凭据和主机密钥后重试。';
      }
    } finally {
      if (transport == _transport) {
        connecting = false;
        notifyListeners();
      }
    }
  }

  Future<void> _quietClose(
    SftpClient? subsystem,
    SshConnection? transport,
  ) async {
    try {
      await subsystem?.close();
    } catch (_) {}
    try {
      await transport?.close();
    } catch (_) {}
  }

  void _transportEnded(int generation, SftpClient observed) {
    if (closed || generation != _transport || !identical(client, observed)) {
      return;
    }
    client = null;
    _authority++;
    _listing++;
    loading = false;
    directoryReady = false;
    status = '已断开';
    error = '连接已断开，列表尚未刷新。重新连接后可继续浏览；未完成的传输需要手动重试。';
    _interruptTransfers();
    unawaited(_quietClose(observed, connection));
    notifyListeners();
  }

  void _interruptTransfers() {
    for (final job in jobs) {
      if (job.state == TransferState.running ||
          job.state == TransferState.queued) {
        job.interrupted = true;
        job.cancelled = true;
        job.state = TransferState.failed;
        job.error = '连接已中断，传输结果未确认。请检查目标文件，再决定是否重试。';
      }
    }
  }

  void guard() {
    if (!available) throw StateError('文件会话不可用');
  }

  void _guardDirectory() {
    guard();
    if (!directoryReady || connecting) throw StateError('请先重新读取目录');
  }

  /// Captures the session and directory a user action was started in. A picker
  /// or confirmation from before a lock/navigation must not authorize new work.
  void Function() captureAction() {
    _guardDirectory();
    return captureNavigation();
  }

  /// Navigating to a readable directory remains possible after restoring a
  /// connection whose previous directory is no longer accessible.
  void Function() captureNavigation() {
    guard();
    final authority = _authority;
    final navigation = _navigation;
    final directory = Uint8List.fromList(path);
    return () {
      guard();
      if (authority != _authority ||
          navigation != _navigation ||
          !listEquals(path, directory)) {
        throw StateError('文件操作上下文已变化，请重新选择');
      }
    };
  }

  Future<void> list(Uint8List target) => _list(target);

  Future<void> goTo(String target) async {
    if (target.isEmpty || target.contains('\x00')) {
      throw const FormatException('请输入有效的远端路径');
    }
    await list(Uint8List.fromList(utf8.encode(target)));
  }

  Future<void> goBack() async {
    if (canGoBack) {
      await _list(_history[_historyIndex - 1], historyIndex: _historyIndex - 1);
    }
  }

  Future<void> goForward() async {
    if (canGoForward) {
      await _list(_history[_historyIndex + 1], historyIndex: _historyIndex + 1);
    }
  }

  Future<void> goHome() async {
    if (_initialPath != null) await list(_initialPath!);
  }

  Future<void> _list(Uint8List target, {int? historyIndex}) async {
    guard();
    if (!listEquals(target, path)) _navigation++;
    final request = ++_listing;
    final requested = target.isNotEmpty && target.first == 47
        ? Uint8List.fromList(target)
        : Uint8List.fromList([
            ...path,
            if (path.lastOrNull != 47) 47,
            ...target,
          ]);
    loading = true;
    error = null;
    notifyListeners();
    try {
      final resolved = await client!.absoluteBytes(requested);
      if (closed || locked || request != _listing) return;
      final found = <SftpName>[];
      await for (final batch in client!.readdir(resolved)) {
        if (closed || locked || request != _listing) return;
        found.addAll(
          batch.where(
            (e) =>
                !listEquals(e.filenameBytes, [46]) &&
                !listEquals(e.filenameBytes, [46, 46]),
          ),
        );
        if (found.length > 10000) throw StateError('目录超过 10000 项上限，请进入较小的子目录');
      }
      found.sort((a, b) {
        if (a.attr.isDirectory != b.attr.isDirectory) {
          return a.attr.isDirectory ? -1 : 1;
        }
        return remoteLabel(a.filenameBytes)
            .compareTo(remoteLabel(b.filenameBytes));
      });
      if (request == _listing && !closed && !locked) {
        entries = found;
        directoryReady = true;
        path = Uint8List.fromList(resolved);
        if (historyIndex != null) {
          _historyIndex = historyIndex;
        } else if (_historyIndex < 0 ||
            !listEquals(_history[_historyIndex], path)) {
          _history.removeRange(_historyIndex + 1, _history.length);
          _history.add(Uint8List.fromList(path));
          if (_history.length > 100) _history.removeAt(0);
          _historyIndex = _history.length - 1;
        }
      }
    } catch (_) {
      if (request == _listing && !closed && !locked) {
        error = '无法读取目标目录，请检查路径与权限（最多 10000 项）。已保留当前列表。';
      }
    } finally {
      if (request == _listing) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> parent() async {
    final slash = path.lastIndexOf(47, path.length > 1 ? path.length - 2 : 0);
    await list(Uint8List.fromList(slash <= 0 ? [47] : path.sublist(0, slash)));
  }

  Future<Uint8List> preview(SftpName entry) async {
    final check = captureAction();
    if (entry.attr.isSymbolicLink) throw StateError('预览不跟随符号链接');
    final file = await client!.open(remoteChild(path, entry.filenameBytes));
    try {
      check();
      if (((await file.stat()).size ?? 0) > 1048576) {
        throw StateError('预览上限为 1 MiB');
      }
      check();
      final bytes = await file.readBytes(length: 1048577);
      if (bytes.length > 1048576) throw StateError('预览上限为 1 MiB');
      check();
      return bytes;
    } finally {
      await file.close();
    }
  }

  Future<void> mkdir(String name) async {
    final check = captureAction();
    await client!.mkdir(remoteChild(path, utf8.encode(name)));
    check();
    await list(path);
  }

  Future<void> rename(SftpName entry, String name) async {
    final check = captureAction();
    await client!.renameNoReplace(
      remoteChild(path, entry.filenameBytes),
      remoteChild(path, utf8.encode(name)),
    );
    check();
    await list(path);
  }

  Future<void> remove(SftpName entry) async {
    final check = captureAction();
    final target = remoteChild(path, entry.filenameBytes);
    if (entry.attr.isDirectory && !entry.attr.isSymbolicLink) {
      await client!.rmdir(target);
    } else {
      await client!.remove(target);
    }
    check();
    await list(path);
  }

  void enqueue(TransferJob job) {
    _guardDirectory();
    if (jobs
            .where(
              (j) =>
                  j.state == TransferState.queued ||
                  j.state == TransferState.running,
            )
            .length >=
        128) {
      throw StateError('传输队列已满');
    }
    jobs.add(job);
    notifyListeners();
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (_running) return;
    _running = true;
    try {
      while (available && !connecting) {
        final queued = jobs
            .where((j) => j.state == TransferState.queued)
            .firstOrNull;
        if (queued == null) break;
        queued.state = TransferState.running;
        queued._active = true;
        notifyListeners();
        try {
          queued.check();
          await queued.run(queued);
          queued.check();
          queued.state = TransferState.complete;
        } on _Cancelled {
          queued.state = queued.interrupted
              ? TransferState.failed
              : TransferState.cancelled;
        } catch (error) {
          queued.state = TransferState.failed;
          if (!queued.interrupted) queued.error = _transferFailure(error);
        } finally {
          queued._active = false;
        }
        notifyListeners();
      }
    } finally {
      _running = false;
    }
  }

  void cancel(TransferJob job) {
    job.cancelled = true;
    if (job.state == TransferState.queued) job.state = TransferState.cancelled;
    notifyListeners();
  }

  void retry(TransferJob job) {
    _guardDirectory();
    if (!canRetry(job)) {
      throw StateError("此任务不能重试");
    }
    job.cancelled = false;
    job.interrupted = false;
    job.bytes = 0;
    job.error = null;
    job.state = TransferState.queued;
    unawaited(_drain());
    notifyListeners();
  }

  bool canRetry(TransferJob job) =>
      available &&
      directoryReady &&
      !connecting &&
      !job._active &&
      jobs.contains(job) &&
      (job.state == TransferState.failed ||
          job.state == TransferState.cancelled);

  void clearCompleted() {
    jobs.removeWhere((job) => job.state == TransferState.complete);
    notifyListeners();
  }

  String _transferFailure(Object error) {
    if (error is FileSystemException) {
      return '无法读写本地文件，请检查保存位置、权限或可用空间。现有目标文件未覆盖。';
    }
    if (error is SftpStatusError) {
      if (error.code == 2) return '远端文件或目录不存在，请刷新目录后重试。';
      if (error.code == 3) return '远端拒绝访问，请检查文件和目录权限。';
    }
    if (error is TimeoutException) return '传输等待超时，请检查连接后重试。';
    return '传输未完成，请检查连接与文件权限后重试。现有目标文件未覆盖。';
  }

  (SftpClient, void Function()) _transferContext(TransferJob job) {
    _guardDirectory();
    final owner = client!;
    final authority = _authority;
    void check() {
      job.check();
      guard();
      if (authority != _authority || !identical(client, owner)) {
        throw const _Cancelled();
      }
    }

    return (owner, check);
  }

  Future<bool> _exists(SftpClient owner, Uint8List target) async {
    try {
      await owner.stat(target, followLink: false);
      return true;
    } on SftpStatusError catch (e) {
      if (e.code == 2) return false;
      rethrow;
    }
  }

  void upload(PlatformFile local, ConflictPrompt conflict) {
    final directory = Uint8List.fromList(path);
    enqueue(
      TransferJob(local.name, true, (job) async {
        final (owner, check) = _transferContext(job);
        job.total = await local.length();
        check();
        var target = remoteChild(directory, utf8.encode(local.name));
        if (await _exists(owner, target)) {
          check();
          if (await conflict(local.name) == ConflictChoice.skip) {
            throw const _Cancelled();
          }
          target = remoteChild(
            directory,
            utf8.encode('${local.name}.copy-${Host.newId()}'),
          );
        }
        check();
        final temporary = remoteChild(
          directory,
          utf8.encode('.salp-${Host.newId()}.part'),
        );
        final output = await owner.open(
          temporary,
          mode:
              SftpFileOpenMode.write |
              SftpFileOpenMode.create |
              SftpFileOpenMode.exclusive,
        );
        var committed = false;
        try {
          await for (final chunk in local.readAsByteStream()) {
            check();
            await output.writeBytes(
              chunk,
              offset: job.bytes,
              maxPendingRequests: 2,
            );
            job.bytes += chunk.length;
            notifyListeners();
          }
          await output.close();
          check();
          await owner.renameNoReplace(temporary, target);
          committed = true;
        } finally {
          try {
            await output.close();
          } catch (_) {}
          if (!committed) {
            try {
              await owner.remove(temporary);
            } catch (_) {}
          }
        }
        check();
        if (listEquals(path, directory)) await list(path);
      }),
    );
  }

  void download(SftpName entry, String directory, ConflictPrompt conflict) {
    final remote = remoteChild(path, entry.filenameBytes);
    final name = remoteLabel(entry.filenameBytes)
        .replaceAll(RegExp(r'[/\\\x00]'), '_');
    enqueue(
      TransferJob(name, false, (job) async {
        final (owner, check) = _transferContext(job);
        if (entry.attr.isSymbolicLink) throw StateError('下载不跟随符号链接');
        var target = File('$directory/$name');
        if (await target.exists()) {
          check();
          if (await conflict(name) == ConflictChoice.skip) {
            throw const _Cancelled();
          }
          target = File('$directory/$name.copy-${Host.newId()}');
        }
        check();
        final temporary = File('$directory/.salp-${Host.newId()}.part');
        await temporary.create(exclusive: true);
        final output = await temporary.open(mode: FileMode.writeOnly);
        SftpFile? source;
        var outputClosed = false;
        var committed = false;
        try {
          check();
          source = await owner.open(remote);
          check();
          job.total = (await source.stat()).size;
          await for (final chunk in source.read(maxPendingRequests: 2)) {
            check();
            await output.writeFrom(chunk);
            job.bytes += chunk.length;
            notifyListeners();
          }
          await output.flush();
          await output.close();
          outputClosed = true;
          check();
          await commitNoReplace(temporary, target);
          committed = true;
        } finally {
          try {
            await source?.close();
          } catch (_) {}
          if (!outputClosed) await output.close();
          if (!committed && await temporary.exists()) await temporary.delete();
        }
      }),
    );
  }

  void downloadAndroid(
    SftpName entry,
    String directory,
    ConflictPrompt conflict,
  ) {
    final remote = remoteChild(path, entry.filenameBytes);
    final name = remoteLabel(entry.filenameBytes)
        .replaceAll(RegExp(r'[/\\\x00]'), '_');
    enqueue(
      TransferJob(name, false, (job) async {
        final (owner, check) = _transferContext(job);
        check();
        if (entry.attr.isSymbolicLink) throw StateError('下载不跟随符号链接');
        String? document;
        SftpFile? source;
        var committed = false;
        try {
          try {
            document = await AndroidDocuments.create(directory, name);
          } on PlatformException catch (e) {
            if (e.code != 'conflict') rethrow;
            if (await conflict(name) == ConflictChoice.skip) {
              throw const _Cancelled();
            }
            check();
            document = await AndroidDocuments.create(
              directory,
              name,
              keepBoth: true,
            );
          }
          check();
          source = await owner.open(remote);
          check();
          job.total = (await source.stat()).size;
          await for (final chunk in source.read(maxPendingRequests: 2)) {
            check();
            await AndroidDocuments.write(document, chunk);
            job.bytes += chunk.length;
            notifyListeners();
          }
          check();
          await AndroidDocuments.finish(document);
          committed = true;
        } finally {
          try {
            await source?.close();
          } catch (_) {}
          if (document != null && !committed) {
            await AndroidDocuments.abort(document);
          }
        }
      }),
    );
  }

  void setLocked(bool value) {
    _authority++;
    locked = value;
    if (value) {
      browser.clear();
      _listing++;
      loading = false;
      for (final job in jobs) {
        if (job.state == TransferState.running ||
            job.state == TransferState.queued) {
          cancel(job);
        }
      }
    }
    notifyListeners();
  }

  Future<void> close() async {
    _authority++;
    _transport++;
    _listing++;
    connecting = false;
    directoryReady = false;
    loading = false;
    browser.clear();
    for (final job in jobs) {
      cancel(job);
    }
    closed = true;
    await _quietClose(client, connection);
    client = null;
    status = '已关闭';
    notifyListeners();
  }
}
