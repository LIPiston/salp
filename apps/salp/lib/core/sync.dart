import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:xml/xml.dart';

import 'master_password.dart';
import 'vault_cipher.dart';

class SyncException implements Exception {
  const SyncException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SyncRemoteChanged extends SyncException {
  const SyncRemoteChanged() : super('远端已被其他设备修改；请重新拉取并处理冲突');
}

class SyncQuotaExceeded extends SyncException {
  const SyncQuotaExceeded() : super('同步历史已达到容量限制；完整版本均保留。请迁移到同一服务器的新文件地址以继续同步');
}

enum SyncChoice { local, remote }

class SyncConflict {
  const SyncConflict(this.key, this.local, this.remote);
  final String key;
  final Object? local, remote;
}

/// A missing entry is a deletion only relative to the last successful sync.
/// The complete snapshots stay intact until every conflicting key is resolved.
class SyncMerge {
  SyncMerge({
    required Map<String, dynamic> base,
    required Map<String, dynamic> local,
    required Map<String, dynamic> remote,
  }) {
    const equality = DeepCollectionEquality();
    for (final key in {...base.keys, ...local.keys, ...remote.keys}) {
      final b = base[key], l = local[key], r = remote[key];
      Object? chosen;
      if (equality.equals(l, r) || equality.equals(r, b)) {
        chosen = l;
      } else if (equality.equals(l, b)) {
        chosen = r;
      } else {
        conflicts.add(SyncConflict(key, l, r));
        continue;
      }
      if (chosen != null) merged[key] = chosen;
    }
  }
  final merged = <String, dynamic>{};
  final conflicts = <SyncConflict>[];
  Map<String, dynamic> resolve(Map<String, SyncChoice> choices) {
    final result = {...merged};
    for (final conflict in conflicts) {
      final choice = choices[conflict.key];
      if (choice == null) throw StateError('请为每个冲突选择保留版本');
      final value = choice == SyncChoice.local
          ? conflict.local
          : conflict.remote;
      if (value != null) result[conflict.key] = value;
    }
    return result;
  }
}

/// Random data key, wrapped with a password-derived key; no clear host metadata.
/// KDF parameters are fixed by the format, never taken from an untrusted server.
class SyncVault {
  SyncVault._(this.entries, this.dataKey, this.bytes);
  final Map<String, dynamic> entries;
  final Uint8List dataKey, bytes;

  /// Binds this device's sync history to the vault data key, never the
  /// password. Domain separation keeps the pin from being a bare key hash.
  String get keyPin => pinFor(dataKey);

  static String pinFor(Uint8List dataKey) => SHA256Digest()
      .process(
        Uint8List.fromList([
          ...utf8.encode('salp-sync-key-pin-v1\u0000'),
          ...dataKey,
        ]),
      )
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  static Future<SyncVault> create(
    Map<String, dynamic> entries,
    String password,
  ) => SyncVault._(
    {},
    VaultCipher.randomBytes(32),
    Uint8List(0),
  ).seal(entries, password);

  Future<SyncVault> seal(Map<String, dynamic> entries, String password) async {
    if (password.length < 8) throw const FormatException('主密码至少需要 8 个字符');
    final salt = VaultCipher.randomBytes(16);
    final key = await MasterPassword.deriveKey(password, salt);
    try {
      final cipher = VaultCipher();
      final bytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 'salp-sync-1',
            'kdf': 'argon2id-v1',
            'salt': base64.encode(salt),
            'wrappedKey': base64.encode(cipher.seal(dataKey, key)),
            'payload': base64.encode(
              cipher.seal(
                Uint8List.fromList(utf8.encode(jsonEncode(entries))),
                dataKey,
              ),
            ),
          }),
        ),
      );
      if (bytes.length > WebDavClient.maxBytes) {
        throw const SyncException('同步保险库超过 16 MiB 上限');
      }
      return SyncVault._(entries, dataKey, bytes);
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  /// Password rotation only rewraps the data key. Authenticate an ancestor's
  /// payload with the already opened descendant key, without its old password.
  SyncVault openRelated(Uint8List bytes) {
    if (bytes.length > WebDavClient.maxBytes) {
      throw const SyncException('同步保险库过大');
    }
    try {
      final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (envelope['format'] != 'salp-sync-1' ||
          envelope['kdf'] != 'argon2id-v1') {
        throw const FormatException('不支持的同步保险库版本');
      }
      final data = jsonDecode(
        utf8.decode(
          VaultCipher().open(
            base64.decode(envelope['payload'] as String),
            dataKey,
          ),
        ),
      );
      return SyncVault._(Map<String, dynamic>.from(data as Map), dataKey, bytes);
    } catch (_) {
      throw const SyncException('主密码不正确或远端保险库损坏；本地数据未修改');
    }
  }

  static Future<SyncVault> open(Uint8List bytes, String password) async {
    if (bytes.length > WebDavClient.maxBytes) {
      throw const SyncException('同步保险库过大');
    }
    try {
      final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (envelope['format'] != 'salp-sync-1' ||
          envelope['kdf'] != 'argon2id-v1') {
        throw const FormatException('不支持的同步保险库版本');
      }
      final salt = base64.decode(envelope['salt'] as String);
      if (salt.length != 16) throw const FormatException('盐长度错误');
      final key = await MasterPassword.deriveKey(password, salt);
      try {
        final cipher = VaultCipher();
        final dataKey = cipher.open(
          base64.decode(envelope['wrappedKey'] as String),
          key,
        );
        final data = jsonDecode(
          utf8.decode(
            cipher.open(base64.decode(envelope['payload'] as String), dataKey),
          ),
        );
        return SyncVault._(
          Map<String, dynamic>.from(data as Map),
          dataKey,
          bytes,
        );
      } finally {
        key.fillRange(0, key.length, 0);
      }
    } catch (_) {
      throw const SyncException('主密码不正确或远端保险库损坏；本地数据未修改');
    }
  }
}

class RemoteBranch {
  const RemoteBranch(this.id, this.bytes);
  final String id;
  final Uint8List bytes;
}

class RemoteVault {
  const RemoteVault(
    this.bytes,
    this.etag, [
    this.branches = const [],
    this.mergeBase,
  ]);
  final Uint8List? mergeBase;
  final List<RemoteBranch> branches;
  final Uint8List bytes;
  final String etag;
}

class WebDavClient {
  WebDavClient(this.uri, String username, String password)
    : _authorization =
          'Basic ${base64.encode(utf8.encode('$username:$password'))}' {
    final loopback = InternetAddress.tryParse(uri.host)?.isLoopback == true;
    if ((uri.scheme != 'https' && !(uri.scheme == 'http' && loopback)) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        username.contains(':')) {
      throw const FormatException('请使用不含账号信息的 HTTPS 文件地址（本机测试可用 HTTP）');
    }
    _client.connectionTimeout = const Duration(seconds: 15);
    _client.autoUncompress = false;
  }
  static const maxBytes = 16 * 1024 * 1024;
  static const _timeout = Duration(seconds: 30);
  final Uri uri;
  final String _authorization;
  final _client = HttpClient();

  Future<HttpClientRequest> _request(String method, [Uri? target]) async {
    final request = await _client
        .openUrl(method, target ?? uri)
        .timeout(_timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, _authorization);
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    return request;
  }

  String _etag(HttpClientResponse response) {
    final tag = response.headers.value(HttpHeaders.etagHeader);
    if (tag == null || !RegExp(r'^"[^"\x00-\x20\x7f]*"$').hasMatch(tag)) {
      throw const SyncException('服务器未提供强 ETag，已停止同步以防覆盖冲突');
    }
    return tag;
  }

  Future<void> _cancelResponse(HttpClientResponse response) async {
    await response.listen((_) {}).cancel();
  }

  // Probe only a fresh random sibling object, never the user's vault.
  // A server which ignores preconditions must be rejected before a real PUT.
  Future<void> verifyConditionalWrites() async {
    final suffix = base64Url.encode(VaultCipher.randomBytes(18));
    final probe = uri.replace(path: '${uri.path}.salp-check-$suffix');
    var created = false;
    String? tag;
    try {
      Future<int> put(String header, String value) async {
        final request = await _request('PUT', probe);
        request.headers.set(header, value);
        final bytes = VaultCipher.randomBytes(32);
        request.contentLength = bytes.length;
        request.add(bytes);
        final response = await request.close().timeout(_timeout);
        try {
          if ([200, 201, 204].contains(response.statusCode)) {
            created = true;
            tag = _etag(response);
          }
          return response.statusCode;
        } finally {
          await _cancelResponse(response);
        }
      }

      if (![
            200,
            201,
            204,
          ].contains(await put(HttpHeaders.ifNoneMatchHeader, '*')) ||
          await put(HttpHeaders.ifNoneMatchHeader, '*') != 412 ||
          await put(HttpHeaders.ifMatchHeader, '"salp-impossible-$suffix"') !=
              412) {
        throw const SyncException('服务器未遵守条件写入，已停止同步；不会覆盖保险库');
      }
    } finally {
      if (created) {
        final request = await _request('DELETE', probe);
        if (tag != null) request.headers.set(HttpHeaders.ifMatchHeader, tag!);
        final response = await request.close().timeout(_timeout);
        final status = response.statusCode;
        await _cancelResponse(response);
        if (![200, 204, 404].contains(status)) {
          throw const SyncException('同步检查文件清理失败；已停止同步，请检查 WebDAV 写入和删除权限');
        }
      }
    }
  }

  Future<RemoteVault?> _get(Uri target, {int limit = maxBytes}) async {
    final request = await _request('GET', target);
    try {
      final response = await request.close().timeout(_timeout);
      if (response.statusCode == 404) {
        await _cancelResponse(response);
        return null;
      }
      if (response.statusCode != 200) {
        await _cancelResponse(response);
        throw SyncException('拉取失败（HTTP ${response.statusCode}），本地数据未修改');
      }
      String etag;
      try {
        etag = _etag(response);
        if (response.contentLength > limit) {
          throw const SyncException('远端保险库超过 16 MiB 上限');
        }
      } catch (_) {
        await _cancelResponse(response);
        rethrow;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(_timeout)) {
        if (builder.length + chunk.length > limit) {
          throw const SyncException('远端保险库超过 16 MiB 上限');
        }
        builder.add(chunk);
      }
      return RemoteVault(builder.takeBytes(), etag);
    } catch (_) {
      request.abort();
      rethrow;
    }
  }

  // Never overwrite a published payload. HTTP preconditions and LOCK are
  // checked before streaming on common DAV servers, so neither can fence an
  // already running request after its lease expires. Content-addressed objects
  // make those late requests harmless; multiple heads remain explicit branches.
  static const maxRevisions = 512;
  static const maxRemoteBytes = 64 * 1024 * 1024;
  static const _recordLimit = maxBytes * 4 ~/ 3 + 64 * 1024;
  Uri get _journal => uri.replace(path: '${uri.path}.salp-revisions/');
  Uri _revision(String id) => _journal.replace(path: '${_journal.path}r-$id');
  String _digest(List<int> bytes) => SHA256Digest()
      .process(Uint8List.fromList(bytes))
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();

  Future<int> _status(String method, Uri target, {String? token}) async {
    final request = await _request(method, target);
    if (token != null) request.headers.set('Lock-Token', token);
    final response = await request.close().timeout(_timeout);
    final status = response.statusCode;
    await _cancelResponse(response);
    return status;
  }

  Future<({List<String> ids, Set<String> committed})> _list() async {
    final request = await _request('PROPFIND', _journal);
    request.headers.set('Depth', '1');
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/xml');
    final query = utf8.encode(
      '<?xml version="1.0"?><propfind xmlns="DAV:"><prop><resourcetype/></prop></propfind>',
    );
    request.contentLength = query.length;
    request.add(query);
    final response = await request.close().timeout(_timeout);
    if (response.statusCode == 404) {
      await _cancelResponse(response);
      return (ids: <String>[], committed: <String>{});
    }
    if (response.statusCode != 207) {
      await _cancelResponse(response);
      throw SyncException(
        '服务器不支持安全同步所需 PROPFIND（HTTP ${response.statusCode}）；本地与远端版本保留',
      );
    }
    final body = BytesBuilder();
    await for (final chunk in response.timeout(_timeout)) {
      if (body.length + chunk.length > 1024 * 1024) {
        throw const SyncQuotaExceeded();
      }
      body.add(chunk);
    }
    final doc = XmlDocument.parse(utf8.decode(body.takeBytes()));
    final ids = <String>{};
    final committed = <String>{};
    var entries = 0;
    for (final node in doc.descendants.whereType<XmlElement>().where(
      (n) => n.name.local == 'response' && n.name.namespaceUri == 'DAV:',
    )) {
      if (++entries > maxRevisions * 2 + 1) {
        throw const SyncQuotaExceeded();
      }
      final href = node.descendants
          .whereType<XmlElement>()
          .where((n) => n.name.local == 'href' && n.name.namespaceUri == 'DAV:')
          .firstOrNull;
      if (href == null) throw const SyncException('WebDAV 目录响应损坏');
      final target = _journal.resolve(href.innerText);
      if (target.origin != _journal.origin) {
        throw const SyncException('WebDAV 返回了不安全的版本地址');
      }
      if (target.path == _journal.path || '${target.path}/' == _journal.path) {
        continue;
      }
      final tail = target.path.substring(target.path.lastIndexOf('/') + 1);
      if (!target.path.startsWith(_journal.path) ||
          target.path.substring(_journal.path.length).contains('/')) {
        throw const SyncException('WebDAV 返回了不安全的版本路径');
      }
      if (RegExp(r'^c-[0-9a-f]{64}$').hasMatch(tail)) {
        committed.add(tail.substring(2));
        continue;
      }
      if (!target.path.startsWith(_journal.path) ||
          !RegExp(r'^r-[0-9a-f]{64}$').hasMatch(tail)) {
        throw const SyncException('同步目录中存在未知对象；已停止以保留数据');
      }
      ids.add(tail.substring(2));
    }
    if (!ids.containsAll(committed)) {
      throw const SyncException('已提交的同步版本缺失；已停止以防退回旧数据');
    }
    return (ids: ids.toList()..sort(), committed: committed);
  }

  Future<_JournalSnapshot> _snapshot() async {
    final listing = await _list();
    final ids = listing.ids;
    final nodes = <String, _JournalNode>{};
    var total = 0;
    for (final id in ids) {
      final object = await _get(_revision(id), limit: _recordLimit);
      if (object == null) throw const SyncRemoteChanged();
      total += object.bytes.length;
      if (total > maxRemoteBytes) throw const SyncQuotaExceeded();
      // A complete staging object is invisible until its one-byte commit is
      // complete. Interrupted commit creates remain uncommitted; no version is
      // replaced, and a late commit adds a separate head.
      if (!listing.committed.contains(id)) continue;
      final commit = await _get(
        _journal.replace(path: '${_journal.path}c-$id'),
        limit: 1,
      );
      if (commit == null ||
          !const ListEquality<int>().equals(commit.bytes, [1])) {
        continue;
      }
      if (_digest(object.bytes) != id) {
        throw const SyncException('已提交的同步版本损坏；已停止以防退回旧数据');
      }
      nodes[id] = _JournalNode.decode(id, object.bytes);
    }
    final primary = await _get(uri);
    _JournalNode? legacy;
    if (primary != null) {
      final bytes = primary.bytes;
      final id = _digest(bytes);
      final original = _JournalNode(id, bytes, const [], bytes);
      if (!nodes.values.any(
        (node) => const ListEquality<int>().equals(node.bytes, bytes),
      )) {
        legacy = original;
      }
      nodes.putIfAbsent(id, () => original);
    }
    final parents = nodes.values.expand((n) => n.parents).toSet();
    final heads = nodes.values.where((n) => !parents.contains(n.id)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (nodes.isNotEmpty && heads.isEmpty) {
      throw const SyncException('同步版本链损坏；所有版本保留');
    }
    final token = heads.isEmpty
        ? null
        : '"salp-${_digest(utf8.encode(heads.map((n) => n.id).join(',')))}"';
    Set<String> ancestors(_JournalNode head) {
      final result = <String>{}, pending = <String>[...head.parents];
      while (pending.isNotEmpty) {
        final id = pending.removeLast();
        if (result.add(id)) pending.addAll(nodes[id]?.parents ?? const []);
      }
      return result;
    }

    Uint8List? mergeBase;
    if (heads.length > 1) {
      final common = ancestors(heads.first);
      for (final head in heads.skip(1)) {
        common.retainAll(ancestors(head));
      }
      final older = common
          .expand((id) => nodes[id]?.parents ?? const <String>[])
          .toSet();
      final nearest = common.difference(older).toList()..sort();
      if (nearest.isNotEmpty) mergeBase = nodes[nearest.first]?.bytes;
    }
    return _JournalSnapshot(heads, token, legacy, ids.length, total, mergeBase);
  }

  Future<RemoteVault?> fetch() async {
    final snapshot = await _snapshot();
    if (snapshot.heads.isEmpty) return null;
    final branches = snapshot.heads
        .map((n) => RemoteBranch(n.id, n.bytes))
        .toList();
    return RemoteVault(
      branches.first.bytes,
      snapshot.token!,
      branches,
      snapshot.mergeBase,
    );
  }

  Future<String> _lock() async {
    final request = await _request('LOCK', _journal);
    request.headers.set('Depth', 'infinity');
    request.headers.set('Timeout', 'Second-60');
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/xml');
    final body = utf8.encode(
      '<?xml version="1.0"?><lockinfo xmlns="DAV:"><lockscope><exclusive/></lockscope><locktype><write/></locktype></lockinfo>',
    );
    request.contentLength = body.length;
    request.add(body);
    final response = await request.close().timeout(_timeout);
    final status = response.statusCode;
    final rawToken = response.headers.value('Lock-Token');
    final token = rawToken == null
        ? null
        : rawToken.startsWith('<')
        ? rawToken
        : '<$rawToken>';
    await _cancelResponse(response);
    if (status == 423 || status == 412) throw const SyncRemoteChanged();
    if (status != 200 ||
        token == null ||
        !RegExp(r'^<[^<>\s]+>$').hasMatch(token)) {
      throw SyncException('服务器不支持独占 WebDAV LOCK（HTTP $status）；已停止安全同步');
    }
    return token;
  }

  Future<void> _upload(
    Uri target,
    Uint8List bytes, {
    String? etag,
    String? token,
    bool immutable = false,
  }) async {
    final request = await _request('PUT', target);
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/octet-stream',
    );
    request.headers.set(
      etag == null ? HttpHeaders.ifNoneMatchHeader : HttpHeaders.ifMatchHeader,
      etag ?? '*',
    );
    if (token != null) {
      request.headers.set(
        'If',
        '<${target.path.startsWith(_journal.path) ? _journal : target}> ($token)',
      );
    }
    request.contentLength = bytes.length;
    request.add(bytes);
    try {
      final response = await request.close().timeout(_timeout);
      final status = response.statusCode;
      await _cancelResponse(response);
      if (status == 412 && immutable) {
        final existing = await _get(target, limit: _recordLimit);
        if (existing != null &&
            const ListEquality<int>().equals(existing.bytes, bytes)) {
          return;
        }
      }
      if (status == 412 || status == 423) throw const SyncRemoteChanged();
      if (![200, 201, 204].contains(status)) {
        throw SyncException('上传未确认（HTTP $status）；旧完整版本保留，请重新拉取核对');
      }
    } catch (_) {
      request.abort();
      rethrow;
    }
  }

  Future<String> put(Uint8List bytes, {required String? etag}) async {
    if (bytes.length > maxBytes) throw const SyncException('同步保险库过大');
    if (etag != null && !RegExp(r'^"[^"\x00-\x20\x7f]*"$').hasMatch(etag)) {
      throw const SyncException('缺少有效的强 ETag，拒绝覆盖');
    }
    await verifyConditionalWrites();
    final mk = await _status('MKCOL', _journal);
    if (![201, 405].contains(mk)) {
      throw SyncException('服务器不支持版本目录 MKCOL（HTTP $mk）；远端数据保留');
    }
    final lock = await _lock();
    try {
      final snapshot = await _snapshot();
      if (snapshot.token != etag) throw const SyncRemoteChanged();
      if (snapshot.count + (snapshot.legacy == null ? 1 : 2) > maxRevisions) {
        throw const SyncQuotaExceeded();
      }
      // The original URL remains untouched: an old client's already running
      // PUT cannot be fenced by a newly acquired lock. Every complete new legacy
      // hash becomes a preserved branch for upgraded clients to resolve.
      final legacy = snapshot.legacy;
      // A retry gets fresh immutable staging and commit addresses. A failed
      // migration may have left partial bytes at either previous address, and
      // overwriting them cannot fence a delayed request with an expired lock.
      Uint8List record(Uint8List vault, List<String> parents) =>
          Uint8List.fromList(
            utf8.encode(
              jsonEncode({
                'format': 'salp-journal-1',
                'parents': parents..sort(),
                'nonce': base64Url.encode(VaultCipher.randomBytes(18)),
                'vault': base64.encode(vault),
              }),
            ),
          );
      final legacyRaw = legacy == null
          ? null
          : record(legacy.bytes, [legacy.id]);
      final raw = record(
        bytes,
        [
          ...snapshot.heads.map((n) => n.id),
          if (legacyRaw != null) _digest(legacyRaw),
        ],
      );
      if (snapshot.total + raw.length + (legacyRaw?.length ?? 0) >
          maxRemoteBytes) {
        throw const SyncQuotaExceeded();
      }
      Future<String> publish(Uint8List raw) async {
        final id = _digest(raw);
        await _upload(_revision(id), raw, token: lock, immutable: true);
        final verified = await _get(_revision(id), limit: _recordLimit);
        if (verified == null ||
            !const ListEquality<int>().equals(verified.bytes, raw)) {
          throw const SyncException('上传完整性核对失败；旧版本保留');
        }
        await _upload(
          _journal.replace(path: '${_journal.path}c-$id'),
          Uint8List.fromList([1]),
          token: lock,
          immutable: true,
        );
        return id;
      }

      // Publish the preserved legacy snapshot before its child can be visible.
      if (legacyRaw != null) await publish(legacyRaw);
      final id = await publish(raw);
      final after = await _snapshot();
      if (!after.heads.any((n) => n.id == id)) throw const SyncRemoteChanged();
      if (after.heads.length != 1) throw const SyncRemoteChanged();
      return after.token!;
    } finally {
      // An expired lease is expected after a suspended/slow request. Unlock
      // failure must not hide the original result or delete another owner's lock.
      try {
        await _status('UNLOCK', _journal, token: lock);
      } catch (_) {}
    }
  }

  void close() => _client.close(force: true);
}

class _JournalNode {
  const _JournalNode(this.id, this.bytes, this.parents, this.raw);
  final String id;
  final Uint8List bytes, raw;
  final List<String> parents;
  static _JournalNode decode(String id, Uint8List raw) {
    try {
      final data = jsonDecode(utf8.decode(raw));
      if (data is Map && data['format'] == 'salp-journal-1') {
        final parents = List<String>.from(data['parents'] as List);
        if (parents.length > WebDavClient.maxRevisions ||
            parents.any((p) => !RegExp(r'^[0-9a-f]{64}$').hasMatch(p))) {
          throw const FormatException();
        }
        final bytes = base64.decode(data['vault'] as String);
        if (bytes.length > WebDavClient.maxBytes) throw const FormatException();
        return _JournalNode(id, bytes, parents, raw);
      }
    } catch (_) {
      throw const SyncException('同步版本内容损坏；本地与远端版本保留');
    }
    return _JournalNode(id, raw, const [], raw);
  }
}

class _JournalSnapshot {
  const _JournalSnapshot(
    this.heads,
    this.token,
    this.legacy,
    this.count,
    this.total,
    this.mergeBase,
  );
  final List<_JournalNode> heads;
  final String? token;
  final _JournalNode? legacy;
  final int count, total;
  final Uint8List? mergeBase;
}
