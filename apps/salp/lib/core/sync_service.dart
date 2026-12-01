import 'dart:typed_data';

import 'package:collection/collection.dart';

import 'repository.dart';
import 'sync.dart';
import 'master_password.dart';

import '../l10n/localization.dart';

class PreparedSync {
  PreparedSync._(
    this.owner,
    this.authority,
    this.local,
    this.remote,
    this.vault,
    this.etag,
    this.password,
    this.merge,
    this.verifier,
    this.base,
    this.endpoint,
    this.expectedPin,
    this.keyPin,
  );
  final SyncService owner;
  final Map<String, String>? verifier;
  final Map<String, dynamic> base;
  final String endpoint;
  final String expectedPin, keyPin;
  final int authority;
  final Map<String, dynamic> local, remote;
  final SyncVault vault;
  final String? etag;
  String password;
  SyncMerge merge;
  final List<Map<String, dynamic>> _branches = [];
  final List<String> _branchIds = [];
  final Set<String> _protectedKeys = {};
  int _branch = 0;
  int get remainingBranches =>
      _branches.isEmpty ? 0 : _branches.length - _branch - 1;
  Map<String, dynamic> _branchBase = {};
  bool get hasMultipleBranches => _branches.length > 1;
  String get branchLabel => _branchIds.isEmpty
      ? appStrings.storageSyncRemote
      : appStrings.storageSyncRemoteBranch(
          _branch + 1,
          _branches.length,
          _branchIds[_branch].substring(0, 12),
        );
  void acceptBranch(Map<String, SyncChoice> choices) {
    if (remainingBranches <= 0) {
      throw LocalizedStateError((l10n) => l10n.storageSyncNoPendingBranch);
    }
    final resolved = merge.resolve(choices);
    for (final conflict in merge.conflicts) {
      if (choices.containsKey(conflict.key)) _protectedKeys.add(conflict.key);
    }
    _branch++;
    // Once a branch was explicitly resolved, compare the next branch to the
    // original local/base pair. Independent changes still merge; concurrent
    // values and deletions remain choices for the person using the app.
    merge = SyncMerge(
      base: _branchBase,
      local: resolved,
      remote: _branches[_branch],
    );
    const equality = DeepCollectionEquality();
    final nextRemote = _branches[_branch];
    for (final key in _protectedKeys) {
      final localHas = resolved.containsKey(key);
      final remoteHas = nextRemote.containsKey(key);
      if (localHas == remoteHas &&
          equality.equals(resolved[key], nextRemote[key])) {
        continue;
      }
      if (merge.conflicts.any((conflict) => conflict.key == key)) continue;
      merge.merged.remove(key);
      merge.conflicts.add(
        SyncConflict(
          key,
          localHas ? resolved[key] : null,
          remoteHas ? nextRemote[key] : null,
        ),
      );
    }
  }

  bool consumed = false;
  Map<String, String>? nextVerifier;
  void forget() {
    password = '';
    consumed = true;
  }
}

class SyncService {
  SyncService(this.repository, this.client);
  final Repository repository;
  final WebDavClient client;
  bool _busy = false;

  Future<PreparedSync> prepare(String password, {String? localPassword}) =>
      repository.withSyncOperation(
        () => _prepare(password, localPassword: localPassword),
      );

  Future<PreparedSync> _prepare(
    String password, {
    String? localPassword,
  }) async {
    if (_busy) {
      throw LocalizedStateError((l10n) => l10n.storageSyncInProgress);
    }
    _busy = true;
    final authority = repository.epoch;
    try {
      repository.checkAuthority(authority);
      final verifier = repository.masterPassword;
      if (verifier != null &&
          !await MasterPassword.verify(localPassword ?? password, verifier)) {
        throw LocalizedSyncException(
          (l10n) => l10n.storageSyncLocalPasswordIncorrect,
        );
      }
      repository.checkAuthority(authority);
      final local = repository.syncEntries();
      Repository.validateSyncEntries(local);
      final endpoint = client.uri.toString();
      final sameEndpoint = repository.syncEndpoint == endpoint;
      if (sameEndpoint && repository.syncKeyPin.isEmpty) {
        throw LocalizedSyncException(
          (l10n) => l10n.storageSyncKeyPinMissing,
        );
      }
      final expectedPin = repository.syncKeyPin;
      final base = sameEndpoint
          ? repository.syncBase
          : <String, dynamic>{};
      final remote = await client.fetch();
      Future<SyncVault> openRemote(Uint8List bytes) async {
        try {
          return await SyncVault.open(bytes, password);
        } on SyncException {
          if (localPassword == null || localPassword == password) rethrow;
          return SyncVault.open(bytes, localPassword);
        }
      }

      repository.checkAuthority(authority);
      if (remote == null && sameEndpoint) {
        throw LocalizedSyncException(
          (l10n) => l10n.storageSyncRemoteMissing,
        );
      }
      final vault = remote == null
          ? await SyncVault.create({}, password)
          : await openRemote(remote.bytes);
      final keyPin = vault.keyPin;
      repository.checkAuthority(authority);
      if (sameEndpoint && keyPin != repository.syncKeyPin) {
        throw LocalizedSyncException(
          (l10n) => l10n.storageSyncKeyPinMismatch,
        );
      }
      Repository.validateSyncEntries(vault.entries);
      final prepared = PreparedSync._(
        this,
        authority,
        local,
        vault.entries,
        vault,
        remote?.etag,
        password,
        SyncMerge(base: base, local: local, remote: vault.entries),
        verifier == null ? null : Map.of(verifier),
        Map.of(repository.syncBase),
        repository.syncEndpoint,
        expectedPin,
        keyPin,
      );
      const equality = DeepCollectionEquality();
      for (final key in {...base.keys, ...local.keys}) {
        if (base.containsKey(key) != local.containsKey(key) ||
            !equality.equals(base[key], local[key])) {
          prepared._protectedKeys.add(key);
        }
      }
      if (remote?.mergeBase != null) {
        // A shared password does not establish ancestry between independent
        // vaults. Password rotation preserves the data key, so only that key
        // may authenticate the common ancestor used for automatic merging.
        prepared._branchBase = vault.openRelated(remote!.mergeBase!).entries;
        Repository.validateSyncEntries(prepared._branchBase);
        repository.checkAuthority(authority);
      }
      // Local edits are relative to this device's last successful sync, even
      // when a deletion or revert happens to equal the remote fork ancestor.
      for (final key in {...base.keys, ...local.keys}) {
        if (equality.equals(base[key], local[key])) continue;
        if (base.containsKey(key)) {
          prepared._branchBase[key] = base[key];
        } else {
          prepared._branchBase.remove(key);
        }
      }
      final branches = remote?.branches ?? const <RemoteBranch>[];
      for (final branch in branches) {
        SyncVault opened;
        try {
          opened = branch.bytes == remote?.bytes
              ? vault
              : vault.openRelated(branch.bytes);
        } on SyncException {
          throw LocalizedSyncException(
            (l10n) => l10n.storageSyncBranchKeyMismatch,
          );
        }
        repository.checkAuthority(authority);
        Repository.validateSyncEntries(opened.entries);
        prepared._branches.add(opened.entries);
        prepared._branchIds.add(branch.id);
      }
      if (localPassword != null && localPassword != password) {
        prepared.nextVerifier = await MasterPassword.create(password);
        repository.checkAuthority(authority);
      }
      return prepared;
    } finally {
      _busy = false;
    }
  }

  Future<void> commit(PreparedSync prepared, Map<String, SyncChoice> choices) =>
      repository.withSyncOperation(() => _commit(prepared, choices));

  Future<void> _commit(
    PreparedSync prepared,
    Map<String, SyncChoice> choices,
  ) async {
    if (_busy || prepared.owner != this || prepared.consumed) {
      throw LocalizedStateError((l10n) => l10n.storageSyncPreviewStale);
    }
    void check() {
      repository.checkAuthority(prepared.authority);
      const equality = DeepCollectionEquality();
      if (!equality.equals(prepared.verifier, repository.masterPassword) ||
          !equality.equals(prepared.base, repository.syncBase) ||
          prepared.endpoint != repository.syncEndpoint ||
          prepared.expectedPin != repository.syncKeyPin) {
        throw LocalizedStateError((l10n) => l10n.storageSyncStateChanged);
      }
      if (!const DeepCollectionEquality().equals(
        prepared.local,
        repository.syncEntries(),
      )) {
        throw LocalizedStateError((l10n) => l10n.storageSyncLocalChanged);
      }
    }

    check();
    if (prepared.remainingBranches > 0) {
      throw LocalizedStateError((l10n) => l10n.storageSyncPendingBranches);
    }
    final resolved = prepared.merge.resolve(choices);
    Repository.validateSyncEntries(resolved);
    _busy = true;
    try {
      final sealed = await prepared.vault.seal(resolved, prepared.password);
      check();
      // Persist both versions before any remote replacement, including crashes.
      final backup = <String, dynamic>{
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'endpoint': client.uri.toString(),
        'local': prepared.local,
        'remote': prepared.remote,
        if (prepared.hasMultipleBranches)
          'remoteBranchIds': prepared._branchIds,
        for (var i = 1; i < prepared._branches.length; i++)
          'remote:$i': prepared._branches[i],
      };
      await repository.update((draft) {
        check();
        draft.syncBackup = backup;
      }, authority: prepared.authority);
      check();
      prepared.consumed = true;
      await client.put(sealed.bytes, etag: prepared.etag);
      check();
      await repository.applySync(
        resolved,
        base: resolved,
        endpoint: client.uri.toString(),
        keyPin: prepared.keyPin,
        backup: backup,
        authority: prepared.authority,
        verifier: prepared.nextVerifier,
        expected: prepared.local,
      );
    } finally {
      prepared.password = '';
      _busy = false;
    }
  }
}

/// Rewrap the existing remote data key without merging or replacing its entries.
/// If local persistence fails after remote success, the next sync can authenticate
/// with the old local password and the new remote password to finish adoption.
Future<void> changeMasterPassword(
  Repository repo,
  String? previous,
  String next,
) => repo.withSyncOperation(() => _changeMasterPassword(repo, previous, next));

Future<void> _changeMasterPassword(
  Repository repo,
  String? previous,
  String next,
) async {
  final authority = repo.epoch;
  final oldVerifier = repo.masterPassword;
  repo.checkAuthority(authority);
  if (oldVerifier != null &&
      (previous == null ||
          !await MasterPassword.verify(previous, oldVerifier))) {
    throw LocalizedSyncException(
      (l10n) => l10n.storageSyncCurrentPasswordIncorrect,
    );
  }
  final verifier = await MasterPassword.create(next);
  repo.checkAuthority(authority);
  if (repo.webDav['url']?.isNotEmpty == true && previous != null) {
    // syncEndpoint stores client.uri.toString(); normalize the stored URL so
    // equivalent spellings (scheme/host case, default port) are not rejected.
    final endpoint = Uri.parse(repo.webDav['url']!).toString();
    final client = WebDavClient(
      Uri.parse(endpoint),
      repo.webDav['username'] ?? '',
      repo.webDav['password'] ?? '',
    );
    try {
      final remote = await client.fetch();
      repo.checkAuthority(authority);
      if (remote == null) {
        if (repo.syncEndpoint == endpoint) {
          throw LocalizedSyncException(
            (l10n) => l10n.storageSyncRemoteMissingPassword,
          );
        }
      } else {
        if (repo.syncEndpoint != endpoint || repo.syncKeyPin.isEmpty) {
          throw LocalizedSyncException(
            (l10n) => l10n.storageSyncKeyPinUnbound,
          );
        }
        if (remote.branches.length > 1) {
          throw LocalizedSyncException(
            (l10n) => l10n.storageSyncBranchesPending,
          );
        }
        final vault = await SyncVault.open(remote.bytes, previous);
        if (vault.keyPin != repo.syncKeyPin) {
          throw LocalizedSyncException(
            (l10n) => l10n.storageSyncKeyPinMismatchPassword,
          );
        }
        final sealed = await vault.seal(vault.entries, next);
        if (sealed.keyPin != vault.keyPin) {
          throw LocalizedSyncException(
            (l10n) => l10n.storageSyncKeyChanged,
          );
        }
        repo.checkAuthority(authority);
        await client.put(sealed.bytes, etag: remote.etag);
        repo.checkAuthority(authority);
      }
    } finally {
      client.close();
    }
  }
  try {
    await repo.update((draft) {
      if (!const DeepCollectionEquality().equals(
        draft.masterPassword,
        oldVerifier,
      )) {
        throw LocalizedStateError((l10n) => l10n.storageSyncPasswordChanged);
      }
      draft.masterPassword = verifier;
    }, authority: authority);
  } catch (_) {
    throw LocalizedSyncException(
      (l10n) => l10n.storageSyncLocalSaveFailed,
    );
  }
}
