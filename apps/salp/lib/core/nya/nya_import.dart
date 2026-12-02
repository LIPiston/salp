// Maps a decoded NyaTerm portable snapshot (`.nya`) to Salp hosts and the
// credential fields Salp can represent: password, privateKey and passphrase.
//
// Upstream schema reference (fixed commit):
// nyakang/nyaterm@8b96df3893f9d704b613866081d06dd0b96c6c3f
//
// - crates/nyaterm-core/src/models/sessions.rs: SessionsConfig.groups and
//   .connections, SavedConnection.id/name/group_id/auth/network.
// - crates/nyaterm-core/src/models/connection.rs: ConnectionType::Ssh/Telnet.
// - crates/nyaterm-core/src/models/network.rs: ConnectionNetwork.proxy_id/
//   proxy_jump_id/host_key_alias.
// - crates/nyaterm-core/src/models/credentials.rs: ConnectionAuth,
//   SshKey{key,cert,passphrase}, SavedPassword{password},
//   SavedCredential{password} and OtpEntry{secret}.
// - crates/nyaterm-core/src/credentials_crypto/mod.rs and
//   crates/nyaterm-store/src/storage/{mod.rs,portable.rs,vault.rs}: the
//   `master_key_token` re-wrapping and per-field AES-256-GCM encoding.
//
// Nothing here guesses a secret or a reference. Anything that cannot be
// represented or verified is skipped and reported with a non-sensitive warning.
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../../l10n/localization.dart';
import '../host.dart';
import '../host_import.dart';
import 'nya_snapshot.dart';
import 'redb_reader.dart';

/// Maximum nesting accepted while resolving a NyaTerm group tree.
const int _maxGroupDepth = 64;

/// Maximum jump chain length Salp itself accepts.
const int _maxJumpDepth = 8;

/// Decodes a snapshot on a worker isolate so Argon2 key derivation does not
/// block the UI isolate.
///
/// Decode failures keep their [NyaDecodeException] code and never carry the
/// password or decrypted payload.
Future<NyaPortableSnapshot> decodeNyaPortableSnapshotInBackground(
  Uint8List bytes,
  String password,
) => Isolate.run(() => decodeNyaPortableSnapshot(bytes, password));

/// Translates a decoded NyaTerm snapshot into the normal import preview.
///
/// [password] is the outer backup password. It is also used to unwrap
/// `master_key_token`; upstream wraps that token with the original password
/// while the outer envelope trims it, so both forms are tried. The password and
/// decrypted values never enter [ImportPreview.warnings].
ImportPreview parseNyaPortableSnapshot(
  NyaPortableSnapshot snapshot,
  String password, {
  Iterable<Host> existingHosts = const <Host>[],
}) => _NyaMapper(snapshot, password, existingHosts).run();

class _NyaMapper {
  _NyaMapper(this.snapshot, this.password, Iterable<Host> existingHosts)
    : existingHosts = List<Host>.of(existingHosts);

  final NyaPortableSnapshot snapshot;
  final String password;
  final List<Host> existingHosts;
  final preview = ImportPreview(strictCommit: true);
  late final _SnapshotEntities entities = _SnapshotEntities(snapshot.snapshot);
  late final _SecretReader secrets = _SecretReader(entities, password, preview);

  final referencedPasswordIds = <String>{};
  final referencedKeyIds = <String>{};

  ImportPreview run() {
    final sessions = _jsonContainer(entities.value('sessions'));
    if (sessions is! Map) {
      throw LocalizedFormatException(
        (l10n) => l10n.storageImportNyaSessionsInvalid,
      );
    }
    final rawConnections = sessions['connections'] ?? sessions['sessions'];
    if (rawConnections is! List) {
      throw LocalizedFormatException(
        (l10n) => l10n.storageImportNyaSessionsInvalid,
      );
    }
    final rawGroups = sessions['groups'];
    final groupPaths = _groupPaths(rawGroups);

    final keys = _recordList(_jsonContainer(entities.value('keys')), 'keys');
    final passwords = _recordList(
      _jsonContainer(entities.value('passwords')),
      'passwords',
    );
    final savedCredentials = _recordList(
      _jsonContainer(entities.value('credentials')),
      'credentials',
    );
    final otp = _recordList(_jsonContainer(entities.value('otp')), 'entries');
    final proxies = _listValue(_jsonContainer(entities.value('proxies')));

    final keyById = _index(keys.records);
    final passwordById = _index(passwords.records);

    final invalidRecords =
        keys.invalid +
        passwords.invalid +
        savedCredentials.invalid +
        otp.invalid;
    if (invalidRecords > 0) {
      preview.warnings.add(
        appStrings.storageImportNyaRecordsInvalid(invalidRecords),
      );
    }
    _reportEntitySkipped('otp', otp.records.length);
    _reportEntitySkipped('proxies', proxies.length);
    _reportEntitySkipped('credentials', savedCredentials.records.length);
    _reportOtherEntities();

    final existingIds = <String>{for (final host in existingHosts) host.id};
    final existingEndpoints = <String>{
      for (final host in existingHosts) _endpoint(host),
    };
    final usedSourceIds = <String>{};
    final usedEndpoints = <String>{};
    final candidates = <_Candidate>[];

    for (var index = 0; index < rawConnections.length; index++) {
      final context = appStrings.storageImportEntryContext(index + 1);
      final raw = rawConnections[index];
      if (raw is! Map) {
        preview.warnings.add(appStrings.storageImportEntryInvalid(context));
        continue;
      }
      final connection = Map<String, dynamic>.from(raw);
      final sourceId = _sourceId(connection);
      if (sourceId != null) {
        if (!usedSourceIds.add(sourceId)) {
          preview.warnings.add(
            appStrings.storageImportNyaDuplicateConnection(context),
          );
          continue;
        }
      }

      final kind = _connectionKind(connection, context);
      if (kind == null) continue;
      final protocol = switch (kind) {
        'ssh' => Protocol.ssh,
        'telnet' => Protocol.telnet,
        _ => null,
      };
      if (protocol == null) {
        preview.warnings.add(
          appStrings.storageImportProtocolUnsupportedNamed(context, kind),
        );
        continue;
      }

      final address = _nonEmptyString(connection['host']);
      final port =
          _intValue(connection['port']) ??
          (protocol == Protocol.telnet ? 23 : 22);
      if (address == null) {
        preview.warnings.add(
          appStrings.storageImportEntryAddressInvalid(context),
        );
        continue;
      }

      final groupId = _nonEmptyString(connection['group_id']);
      var group = '';
      if (groupId != null) {
        final resolved = groupPaths[groupId];
        if (resolved == null) {
          preview.warnings.add(
            appStrings.storageImportNyaGroupUnresolved(context),
          );
        } else {
          group = resolved;
        }
      }

      final network = _mapValue(connection['network']);
      final networkResult = _network(network, context);
      if (networkResult.skipped) continue;

      final baseUsername =
          _nonEmptyString(connection['username']) ??
          (protocol == Protocol.ssh ? 'root' : '');
      final auth = _auth(
        _mapValue(connection['auth']),
        context,
        baseUsername,
        keyById,
        passwordById,
      );

      final hostId = sourceId ?? Host.newId();
      final endpoint = _endpointValues(address, port);
      if (existingIds.contains(hostId) ||
          existingEndpoints.contains(endpoint)) {
        preview.warnings.add(appStrings.storageImportNyaHostConflict(context));
        continue;
      }

      final host = Host(
        id: hostId,
        name: _nonEmptyString(connection['name']) ?? address,
        address: address,
        port: port,
        username: auth.username,
        group: group,
        protocol: protocol,
      );
      try {
        host.validate();
      } on FormatException {
        preview.warnings.add(
          appStrings.storageImportEntryAddressInvalid(context),
        );
        continue;
      }
      if (!usedEndpoints.add(endpoint)) {
        preview.warnings.add(appStrings.storageImportNyaHostConflict(context));
        continue;
      }
      candidates.add(
        _Candidate(
          context: context,
          sourceId: sourceId,
          host: host,
          credential: auth.credential,
          jumpSourceId: networkResult.jumpSourceId,
        ),
      );
    }

    _publish(candidates);

    if (passwords.records.isNotEmpty) {
      final extra = passwords.records.length - referencedPasswordIds.length;
      if (extra > 0) {
        preview.warnings.add(
          appStrings.storageImportNyaExtraAccountsSkipped(extra),
        );
      }
    }
    if (keys.records.isNotEmpty) {
      final extra = keys.records.length - referencedKeyIds.length;
      if (extra > 0) {
        preview.warnings.add(
          appStrings.storageImportNyaExtraKeysSkipped(extra),
        );
      }
    }

    secrets.clear();
    return preview;
  }

  void _publish(List<_Candidate> candidates) {
    final bySource = <String, _Candidate>{
      for (final candidate in candidates)
        if (candidate.sourceId != null) candidate.sourceId!: candidate,
    };
    final routes = <String, List<String>>{};
    final resolving = <String>{};

    List<String>? route(_Candidate candidate, int depth) {
      final sourceId = candidate.sourceId;
      final jumpId = candidate.jumpSourceId;
      if (jumpId == null) return const <String>[];
      if (sourceId == null) {
        preview.warnings.add(
          appStrings.storageImportNyaJumpUnresolved(candidate.context),
        );
        return null;
      }
      final cached = routes[sourceId];
      if (cached != null) return cached;
      if (depth > _maxJumpDepth || !resolving.add(sourceId)) {
        preview.warnings.add(
          appStrings.storageImportNyaJumpCycle(candidate.context),
        );
        return null;
      }
      final target = bySource[jumpId];
      if (target == null || target.host.protocol != Protocol.ssh) {
        resolving.remove(sourceId);
        preview.warnings.add(
          appStrings.storageImportNyaJumpUnresolved(candidate.context),
        );
        return null;
      }
      final parent = route(target, depth + 1);
      if (parent == null) {
        resolving.remove(sourceId);
        return null;
      }
      final result = <String>[...parent, target.host.id];
      if (result.length > _maxJumpDepth ||
          result.toSet().length != result.length) {
        resolving.remove(sourceId);
        preview.warnings.add(
          appStrings.storageImportNyaJumpInvalid(candidate.context),
        );
        return null;
      }
      resolving.remove(sourceId);
      routes[sourceId] = result;
      return result;
    }

    for (final candidate in candidates) {
      final jumpIds = route(candidate, 0);
      if (jumpIds == null) continue;
      final host = Host(
        id: candidate.host.id,
        name: candidate.host.name,
        address: candidate.host.address,
        port: candidate.host.port,
        username: candidate.host.username,
        group: candidate.host.group,
        protocol: candidate.host.protocol,
        jumpIds: jumpIds,
      );
      try {
        host.validate();
      } on FormatException {
        preview.warnings.add(
          appStrings.storageImportNyaJumpInvalid(candidate.context),
        );
        continue;
      }
      preview.hosts.add(host);
      final credential = candidate.credential;
      if (credential != null && _credentialHasValues(credential)) {
        preview.credentials[host.id] = credential;
      }
    }
  }

  Map<String, String> _groupPaths(Object? rawGroups) {
    final groups = <String, Map<String, dynamic>>{};
    if (rawGroups is List) {
      for (final raw in rawGroups) {
        if (raw is! Map) continue;
        final group = Map<String, dynamic>.from(raw);
        final id = _nonEmptyString(group['id']);
        if (id != null) groups[id] = group;
      }
    } else if (rawGroups != null) {
      preview.warnings.add(appStrings.storageImportNyaGroupInvalid(1));
    }

    final paths = <String, String>{};
    var invalid = 0;
    var sanitized = 0;
    String? resolve(String id, Set<String> seen) {
      if (seen.length >= _maxGroupDepth || !seen.add(id)) {
        invalid++;
        return null;
      }
      final group = groups[id];
      if (group == null) {
        invalid++;
        return null;
      }
      final name = (_nonEmptyString(group['name']) ?? '').replaceAll(
        RegExp(r'[/\\]'),
        '-',
      );
      if (name != (_nonEmptyString(group['name']) ?? '')) sanitized++;
      final parentId = _nonEmptyString(group['parent_id']);
      if (parentId == null) return name;
      final parent = resolve(parentId, seen);
      if (parent == null) return null;
      return parent.isEmpty ? name : '$parent/$name';
    }

    for (final id in groups.keys) {
      final path = resolve(id, <String>{});
      if (path != null) paths[id] = path;
    }
    if (invalid > 0) {
      preview.warnings.add(appStrings.storageImportNyaGroupInvalid(invalid));
    }
    if (sanitized > 0) {
      preview.warnings.add(
        appStrings.storageImportNyaGroupNameSanitized(sanitized),
      );
    }
    return paths;
  }

  String? _connectionKind(Map<String, dynamic> connection, String context) {
    final type = _nonEmptyString(connection['type'])?.toLowerCase();
    final protocol = _nonEmptyString(connection['protocol'])?.toLowerCase();
    if (type != null && protocol != null && type != protocol) {
      preview.warnings.add(appStrings.storageImportProtocolConflict(context));
      return null;
    }
    final kind = type ?? protocol;
    if (kind == null) {
      preview.warnings.add(
        appStrings.storageImportProtocolUnsupported(context),
      );
    }
    return kind;
  }

  _NetworkResult _network(Map<String, dynamic>? network, String context) {
    if (network == null) return const _NetworkResult();
    final proxyId = _nonEmptyString(network['proxy_id']);
    if (proxyId != null) {
      preview.warnings.add(appStrings.storageImportNyaProxySkipped(context));
      return const _NetworkResult(skipped: true);
    }
    final alias = _nonEmptyString(network['host_key_alias']);
    if (alias != null) {
      preview.warnings.add(
        appStrings.storageImportNyaHostKeyAliasSkipped(context),
      );
      return const _NetworkResult(skipped: true);
    }
    for (final entry in network.entries) {
      if (entry.key == 'proxy_jump_id') continue;
      if (!_jsonIsEmpty(entry.value)) {
        preview.warnings.add(
          appStrings.storageImportNyaNetworkUnsupported(context),
        );
        return const _NetworkResult(skipped: true);
      }
    }
    return _NetworkResult(
      jumpSourceId: _nonEmptyString(network['proxy_jump_id']),
    );
  }

  _AuthResult _auth(
    Map<String, dynamic>? auth,
    String context,
    String baseUsername,
    Map<String, Map<String, dynamic>> keyById,
    Map<String, Map<String, dynamic>> passwordById,
  ) {
    if (auth == null) return _AuthResult(baseUsername, null);
    final mode = _nonEmptyString(auth['mode'])?.toLowerCase() ?? 'password';
    final accountId = _nonEmptyString(auth['account_id']);
    final passwordId = _nonEmptyString(auth['password_id']);
    final passwordSource = _nonEmptyString(auth['password_source'])
        ?.toLowerCase();
    final usernameSource = _nonEmptyString(auth['username_source'])
        ?.toLowerCase();
    final keyId = _nonEmptyString(auth['key_id']);
    final otpId = _nonEmptyString(auth['otp_id']);
    final autoFillOtp = auth['auto_fill_otp'] == true;
    final inline = _nonEmptyString(auth['password']);
    final hasPassword = auth['has_password'] == true;

    var username = baseUsername;
    Map<String, dynamic>? account;
    var invalidAccountReference = false;
    // Upstream `saved_account_id()` treats a non-empty account_id as
    // authoritative and only falls back to the legacy password_id when
    // account_id is empty or absent. They may legitimately differ.
    final accountRef = accountId ?? passwordId;
    if (accountRef != null) {
      referencedPasswordIds.add(accountRef);
      account = passwordById[accountRef];
      if (account == null) {
        invalidAccountReference = true;
        preview.warnings.add(
          appStrings.storageImportNyaAccountMissing(context),
        );
      }
    }
    final knownUsernameSource =
        usernameSource == null ||
        usernameSource == 'account' ||
        usernameSource == 'connection';
    if (knownUsernameSource &&
        account != null &&
        usernameSource != 'connection') {
      final accountUsername = _nonEmptyString(account['username']);
      if (accountUsername != null) username = accountUsername;
    }
    if (!knownUsernameSource) {
      preview.warnings.add(
        appStrings.storageImportNyaUsernameSourceUnknown(context),
      );
    }

    String? password;
    if (mode == 'password' && !invalidAccountReference) {
      final usesAccount =
          passwordSource == 'account' ||
          (passwordSource == null && inline == null);
      if (passwordSource != null &&
          passwordSource != 'account' &&
          passwordSource != 'connection') {
        preview.warnings.add(
          appStrings.storageImportNyaPasswordSourceUnknown(context),
        );
      } else if (usesAccount && account != null) {
        final stored = _nonEmptyString(account['password']);
        password = secrets.decrypt(stored);
        if (password == null) {
          preview.warnings.add(
            appStrings.storageImportNyaAccountPasswordMissing(context),
          );
        }
      } else if (inline != null && !usesAccount) {
        if (hasPassword) {
          password = secrets.decrypt(inline);
        } else {
          preview.warnings.add(
            appStrings.storageImportNyaPasswordLocked(context),
          );
        }
      } else {
        preview.warnings.add(
          appStrings.storageImportNyaPasswordUnavailable(context),
        );
      }
    }

    String? privateKey;
    var passphrase = '';
    if (mode == 'key') {
      if (invalidAccountReference) {
        // The account reference controls the username and could not be
        // resolved. Do not attach a key whose identity may be wrong.
      } else if (keyId == null) {
        preview.warnings.add(appStrings.storageImportNyaKeyMissing(context));
      } else {
        referencedKeyIds.add(keyId);
        final key = keyById[keyId];
        if (key == null) {
          preview.warnings.add(appStrings.storageImportNyaKeyMissing(context));
        } else {
          privateKey = secrets.decrypt(_nonEmptyString(key['key']));
          passphrase =
              secrets.decrypt(_nonEmptyString(key['passphrase'])) ?? '';
          if (privateKey == null) {
            preview.warnings.add(
              appStrings.storageImportNyaKeyDataMissing(context),
            );
          }
          if (_nonEmptyString(key['cert']) != null) {
            preview.warnings.add(
              appStrings.storageImportNyaCertificateSkipped(context),
            );
          }
        }
      }
    } else if (keyId != null) {
      preview.warnings.add(appStrings.storageImportNyaKeyRefIgnored(context));
    }

    if (mode == 'agent') {
      preview.warnings.add(appStrings.storageImportNyaAgentSkipped(context));
    } else if (!const {'password', 'key', 'agent', 'none'}.contains(mode)) {
      preview.warnings.add(
        appStrings.storageImportNyaAuthModeUnsupported(context, mode),
      );
    }
    if (otpId != null || autoFillOtp) {
      preview.warnings.add(appStrings.storageImportNyaOtpSkipped(context));
    }

    const knownAuthFields = {
      'mode',
      'password_id',
      'account_id',
      'password_source',
      'username_source',
      'password',
      'key_id',
      'otp_id',
      'auto_fill_otp',
      'has_password',
    };
    final unknown = auth.keys
        .where((key) => !knownAuthFields.contains(key))
        .toList();
    if (unknown.isNotEmpty) {
      preview.warnings.add(
        appStrings.storageImportNyaAuthFieldsUnknown(
          context,
          unknown.join(', '),
        ),
      );
    }

    Credential? credential;
    if (mode == 'password' && password != null) {
      credential = Credential(password: password);
    } else if (mode == 'key' && privateKey != null) {
      credential = Credential(privateKey: privateKey, passphrase: passphrase);
    }
    return _AuthResult(username, credential);
  }

  void _reportEntitySkipped(String name, int count) {
    if (count <= 0) return;
    if (name == 'otp') {
      preview.warnings.add(appStrings.storageImportNyaOtpEntriesSkipped(count));
    } else if (name == 'proxies') {
      preview.warnings.add(appStrings.storageImportNyaProxiesSkipped(count));
    } else if (name == 'credentials') {
      preview.warnings.add(
        appStrings.storageImportNyaSavedCredentialsSkipped(count),
      );
    }
  }

  void _reportOtherEntities() {
    const handled = {
      'settings',
      'sessions',
      'keys',
      'passwords',
      'credentials',
      'otp',
      'proxies',
      'proxy_groups',
      'tunnels',
      'tunnel_groups',
      'quick_commands',
      'history',
      'master_key_token',
      'known_hosts',
      'notes',
      'vnc_known_hosts',
    };
    final names = <String>{};
    for (final name in entities.names) {
      if (handled.contains(name)) continue;
      if (_entityHasContent(name)) names.add(name);
    }
    for (final name in const [
      'proxy_groups',
      'tunnels',
      'tunnel_groups',
      'quick_commands',
      'history',
      'notes',
      'known_hosts',
      'vnc_known_hosts',
    ]) {
      if (_entityHasContent(name)) names.add(name);
    }
    if (names.isNotEmpty) {
      final sorted = names.toList()..sort();
      preview.warnings.add(
        appStrings.storageImportNyaEntitiesSkipped(sorted.join(', ')),
      );
    }
  }

  bool _entityHasContent(String name) {
    try {
      return _hasContent(entities.value(name));
    } on FormatException {
      // A malformed unsupported entity is still data that is not imported.
      return true;
    }
  }

  Map<String, Map<String, dynamic>> _index(List<Map<String, dynamic>> records) {
    final result = <String, Map<String, dynamic>>{};
    var duplicates = 0;
    for (final record in records) {
      final id = _nonEmptyString(record['id']);
      if (id == null) continue;
      if (result.containsKey(id)) {
        duplicates++;
        continue;
      }
      result[id] = record;
    }
    if (duplicates > 0) {
      preview.warnings.add(
        appStrings.storageImportNyaDuplicateRecords(duplicates),
      );
    }
    return result;
  }
}

class _Candidate {
  const _Candidate({
    required this.context,
    required this.sourceId,
    required this.host,
    required this.credential,
    required this.jumpSourceId,
  });

  final String context;
  final String? sourceId;
  final Host host;
  final Credential? credential;
  final String? jumpSourceId;
}

class _AuthResult {
  const _AuthResult(this.username, this.credential);
  final String username;
  final Credential? credential;
}

class _NetworkResult {
  const _NetworkResult({this.skipped = false, this.jumpSourceId});
  final bool skipped;
  final String? jumpSourceId;
}

class _RecordList {
  const _RecordList(this.records, this.invalid);
  final List<Map<String, dynamic>> records;
  final int invalid;
}

class _SnapshotEntities {
  _SnapshotEntities(this.snapshot);
  final PortableSnapshot snapshot;

  Iterable<String> get names => {
    ...snapshot.entityDocs.keys,
    ...snapshot.legacyJsonDocs.keys,
  };

  Object? value(String name) {
    final raw = snapshot.entityDocs[name] ?? snapshot.legacyJsonDocs[name];
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      throw LocalizedFormatException(
        (l10n) => l10n.storageImportNyaSnapshotCorrupt,
      );
    }
  }
}

class _SecretReader {
  _SecretReader(this.entities, this.password, this.preview);

  final _SnapshotEntities entities;
  final String password;
  final ImportPreview preview;
  Uint8List? _masterKey;
  bool _attempted = false;
  bool _unavailableWarned = false;
  bool _decryptWarned = false;

  String? decrypt(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final key = _key();
    if (key == null) return null;
    try {
      final raw = base64Decode(value.trim());
      if (raw.length < 12 + 16) {
        _warnDecryptFailure();
        return null;
      }
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(
            KeyParameter(key),
            128,
            Uint8List.sublistView(raw, 0, 12),
            Uint8List(0),
          ),
        );
      final clear = cipher.process(Uint8List.sublistView(raw, 12));
      try {
        return utf8.decode(clear);
      } finally {
        clear.fillRange(0, clear.length, 0);
      }
    } catch (_) {
      _warnDecryptFailure();
      return null;
    }
  }

  Uint8List? _key() {
    if (_attempted) return _masterKey;
    _attempted = true;
    final token = entities.value('master_key_token');
    if (token is! String || token.trim().isEmpty) {
      _warnUnavailable();
      return null;
    }
    final raw = _base64OrNull(token.trim());
    if (raw == null) {
      _warnUnavailable();
      return null;
    }
    final candidates = <String>{password, password.trim()};
    for (final candidate in candidates) {
      final bytes = Uint8List.fromList(utf8.encode(candidate));
      try {
        for (final prefix in _wrapPrefixes) {
          final key = Uint8List(32);
          final digest = SHA256Digest()
            ..update(prefix, 0, prefix.length)
            ..update(bytes, 0, bytes.length);
          digest.doFinal(key, 0);
          try {
            if (raw.length < 12 + 16) continue;
            final cipher = GCMBlockCipher(AESEngine())
              ..init(
                false,
                AEADParameters(
                  KeyParameter(key),
                  128,
                  Uint8List.sublistView(raw, 0, 12),
                  Uint8List(0),
                ),
              );
            final clear = cipher.process(Uint8List.sublistView(raw, 12));
            try {
              if (clear.length == 32) {
                _masterKey = Uint8List.fromList(clear);
                return _masterKey;
              }
            } finally {
              clear.fillRange(0, clear.length, 0);
            }
          } catch (_) {
            // Try the other historical wrapping prefix.
          } finally {
            key.fillRange(0, key.length, 0);
          }
        }
      } finally {
        bytes.fillRange(0, bytes.length, 0);
      }
    }
    _warnUnavailable();
    return null;
  }

  void _warnUnavailable() {
    if (_unavailableWarned) return;
    _unavailableWarned = true;
    preview.warnings.add(appStrings.storageImportNyaMasterKeyUnavailable);
  }

  void _warnDecryptFailure() {
    if (_decryptWarned) return;
    _decryptWarned = true;
    preview.warnings.add(appStrings.storageImportNyaSecretDecryptFailed);
  }

  void clear() {
    final key = _masterKey;
    if (key != null) key.fillRange(0, key.length, 0);
    _masterKey = null;
  }
}

Uint8List? _base64OrNull(String value) {
  try {
    return base64Decode(value);
  } on FormatException {
    return null;
  }
}

Object? _jsonContainer(Object? value) {
  if (value is! String) return value;
  try {
    return jsonDecode(value);
  } on FormatException {
    return value;
  }
}

_RecordList _recordList(Object? value, String field) {
  Object? list = value;
  if (list is Map) list = list[field];
  if (list == null) return const _RecordList(<Map<String, dynamic>>[], 0);
  if (list is! List) {
    return const _RecordList(<Map<String, dynamic>>[], 1);
  }
  final records = <Map<String, dynamic>>[];
  var invalid = 0;
  for (final item in list) {
    if (item is Map) {
      records.add(Map<String, dynamic>.from(item));
    } else {
      invalid++;
    }
  }
  return _RecordList(records, invalid);
}

List<Object?> _listValue(Object? value) {
  if (value is List) return value.cast<Object?>();
  return const <Object?>[];
}

Map<String, dynamic>? _mapValue(Object? value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String? _sourceId(Map<String, dynamic> connection) {
  final id = _nonEmptyString(connection['id']);
  if (id == null || id.length > 128 || id.contains('\u0000')) {
    return null;
  }
  return id;
}

String _endpoint(Host host) => _endpointValues(host.address, host.port);

String _endpointValues(String address, int port) =>
    '${address.trim().toLowerCase()}:$port';

bool _credentialHasValues(Credential credential) =>
    credential.password.isNotEmpty ||
    credential.privateKey.isNotEmpty ||
    credential.passphrase.isNotEmpty;

bool _jsonIsEmpty(Object? value) {
  if (value == null) return true;
  if (value is String) return value.trim().isEmpty;
  if (value is List) return value.isEmpty;
  if (value is Map) return value.isEmpty;
  return false;
}

bool _hasContent(Object? value) {
  if (value == null) return false;
  if (value is String) return value.trim().isNotEmpty;
  if (value is List) return value.isNotEmpty;
  if (value is Map) return value.values.any(_hasContent);
  return true;
}

final List<Uint8List> _wrapPrefixes = <Uint8List>[
  Uint8List.fromList(ascii.encode('nyaterm-key-wrap-v1:')),
  Uint8List.fromList(ascii.encode('dragonfly-key-wrap-v1:')),
];
