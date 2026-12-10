import 'form_surface.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/platform_files.dart';

import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/host_import.dart';
import '../core/nya/nya_import.dart';
import '../core/nya/nya_snapshot.dart';
import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../core/bounded_read.dart';
import '../l10n/localization.dart';
import 'sensitive_authentication.dart';

class ImportDialog extends StatefulWidget {
  const ImportDialog({
    super.key,
    required this.repository,
    this.embedded = false,
  });
  final Repository repository;
  final bool embedded;
  @override
  State<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<ImportDialog> {
  String format = 'OpenSSH';
  ImportPreview? preview;
  Object? error;
  bool busy = false;
  Directory? includeRoot;
  late final authority = widget.repository.epoch;

  Future<void> chooseScope() async {
    final uri = await PlatformFiles.pickDirectory();
    if (uri == null || !mounted) return;
    try {
      widget.repository.checkAuthority(authority);
      if (uri.scheme != 'file') {
        throw LocalizedFormatException(
          (l10n) => l10n.auxImportIncludeLocalOnly,
        );
      }
      setState(() {
        includeRoot = Directory.fromUri(uri);
        preview = null;
        error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = LocalizedException(
            (l10n) => l10n.auxImportChooseScopeFailed,
          ),
        );
      }
    }
  }

  Future<void> pick() async {
    final epoch = authority;
    final selectedFormat = format, scope = includeRoot;
    setState(() => busy = true);
    try {
      widget.repository.checkAuthority(epoch);
      final file = await PlatformFiles.pickFile();
      if (file == null || !mounted) return;
      void check() {
        if (!mounted) {
          throw LocalizedStateError((l10n) => l10n.auxImportWindowClosed);
        }
        widget.repository.checkAuthority(epoch);
      }

      ImportPreview result;
      if (selectedFormat == 'OpenSSH' && scope != null) {
        if (file.path == null) {
          throw LocalizedFormatException(
            (l10n) => l10n.auxImportIncludeLocalFile,
          );
        }
        result = await parseOpenSshFile(File(file.path!), scope, check);
      } else {
        final maxBytes = selectedFormat == 'NyaTerm'
            ? nyaMaxEnvelopeBytes
            : 4 * 1024 * 1024;
        final bytes = await readBounded(
          file.readAsByteStream(),
          maxBytes: maxBytes,
          authorize: check,
        );
        check();
        if (selectedFormat == 'NyaTerm' && !_looksLikeJson(bytes)) {
          final nya = await _readNyaBackup(bytes, check);
          if (nya == null) return;
          result = nya;
        } else {
          final text = utf8.decode(bytes);
          result = selectedFormat == 'OpenSSH'
              ? parseOpenSsh(text)
              : parseHostJson(text, selectedFormat);
        }
      }
      check();
      if (mounted) {
        setState(() {
          preview = result;
          error = null;
        });
      }
    } on NyaDecodeException catch (e) {
      if (mounted) {
        setState(() {
          preview = null;
          error = LocalizedException((l10n) => _nyaErrorText(l10n, e.code));
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          preview = null;
          error = e is FormatException
              ? e
              : LocalizedException((l10n) => l10n.auxImportReadFailed);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<ImportPreview?> _readNyaBackup(
    Uint8List bytes,
    void Function() check,
  ) async {
    NyaPortableSnapshot? decoded;
    String? password;
    var retry = false;
    while (decoded == null) {
      if (!mounted) return null;
      password = await _askNyaPassword(context, retry: retry);
      final entered = password;
      if (!mounted || entered == null) return null;
      check();
      try {
        decoded = await decodeNyaPortableSnapshotInBackground(bytes, entered);
      } on NyaDecodeException catch (e) {
        if (e.code == NyaDecodeErrorCode.authenticationFailed ||
            e.code == NyaDecodeErrorCode.missingPassword) {
          retry = true;
          continue;
        }
        rethrow;
      }
      check();
    }
    final result = parseNyaPortableSnapshot(
      decoded,
      password!,
      existingHosts: widget.repository.hosts,
    );
    check();
    return result;
  }

  Future<void> commit() async {
    final repo = widget.repository;
    final result = preview;
    if (result == null) return;
    final epoch = authority;
    final suffix = context.l10n.auxImportConflictSuffix;
    setState(() => busy = true);
    try {
      repo.checkAuthority(epoch);
      void Function()? guard;
      if (result.hasCredentials) {
        final confirmed = await _confirmNyaCredentialImport(
          context,
          result.credentials.length,
        );
        if (!confirmed || !mounted) return;
        guard = await authorizeSensitiveDialog(
          context,
          repo,
          SensitiveAction.credentialEdit,
        );
        if (guard == null || !mounted) return;
        guard();
      }
      repo.checkAuthority(epoch);
      await repo.update(
        (draft) => applyImportPreview(draft, result, suffix),
        authority: epoch,
        authorize: guard,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = LocalizedException((l10n) => l10n.auxImportCommitFailed),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormSurface(
      embedded: widget.embedded,
      backLabel: l10n.auxImportBackToHosts,
      title: Text(l10n.auxImportTitle),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: format,
                items: ['OpenSSH', 'WindTerm', 'NyaTerm']
                    .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                    .toList(),
                onChanged: busy
                    ? null
                    : (f) => setState(() {
                        format = f!;
                        preview = null;
                      }),
              ),
              const SizedBox(height: 12),
              if (format == 'OpenSSH' && !Platform.isAndroid) ...[
                OutlinedButton(
                  onPressed: busy ? null : chooseScope,
                  child: Text(l10n.auxImportChooseIncludeDir),
                ),
                if (includeRoot != null)
                  Text(l10n.auxImportAllowedDir(includeRoot!.path)),
                Text(l10n.auxImportIncludeInfo),
              ],
              OutlinedButton.icon(
                onPressed: busy ? null : pick,
                icon: const Icon(Icons.file_open_outlined),
                label: Text(l10n.auxImportChooseFile),
              ),
              if (format == 'NyaTerm')
                Text(l10n.auxImportNyaTermInfo)
              else
                Text(l10n.auxImportInfo),
              if (format == 'WindTerm') Text(l10n.auxImportWindTermInfo),
              if (preview != null) ...[
                const SizedBox(height: 16),
                Text(l10n.auxImportHostsReady(preview!.hosts.length)),
                if (preview!.hasCredentials)
                  Text(
                    l10n.auxImportNyaCredentialsReady(
                      preview!.credentials.length,
                    ),
                  ),
                for (final host in preview!.hosts)
                  ListTile(
                    dense: true,
                    title: Text(host.label),
                    subtitle: Text(
                      l10n.auxImportHostSubtitle(
                        host.protocol.name.toUpperCase(),
                        '${host.username.isEmpty ? '' : '${host.username}@'}'
                        '${host.address}:${host.port}',
                        host.jumpIds.length,
                      ),
                    ),
                  ),
                if (preview!.warnings.isNotEmpty)
                  ExpansionTile(
                    title: Text(
                      l10n.auxImportWarnings(preview!.warnings.length),
                    ),
                    initiallyExpanded: true,
                    children: preview!.warnings
                        .map((w) => ListTile(dense: true, title: Text(w)))
                        .toList(),
                  ),
              ],
              if (error != null)
                Text(
                  '$error',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: busy || preview?.hosts.isNotEmpty != true ? null : commit,
          child: Text(busy ? l10n.auxImportImporting : l10n.auxImportCommit),
        ),
      ],
    );
  }
}

/// Applies a previewed import to a repository draft.
///
/// Hosts whose ID or address already exists are skipped. Credentials are only
/// written for hosts that are actually added, and only when at least one of the
/// three representable fields is non-empty. A conflict rejects the whole
/// import when either the preview itself is strict (encrypted `.nya`) or
/// [failOnConflict] is set explicitly.
int applyImportPreview(
  Repository draft,
  ImportPreview preview,
  String conflictSuffix, {
  bool failOnConflict = false,
}) {
  final conflicts = preview.hosts.where(_hostConflicts(draft)).toList();
  if ((failOnConflict || preview.strictCommit) && conflicts.isNotEmpty) {
    throw LocalizedStateError((l10n) => l10n.auxImportNyaPreviewStale);
  }
  var added = 0;
  for (final host in preview.hosts) {
    if (_hostConflicts(draft)(host)) continue;
    final nameConflict = draft.hosts.any((old) => old.name == host.name);
    final imported = Host(
      id: host.id,
      name: nameConflict ? '${host.label}$conflictSuffix' : host.name,
      address: host.address,
      username: host.username,
      port: host.port,
      group: host.group,
      tags: host.tags,
      protocol: host.protocol,
      jumpIds: host.jumpIds,
    );
    draft.hosts.add(imported);
    added++;
    final credential = preview.credentials[host.id];
    if (credential != null && _credentialHasValues(credential)) {
      draft.credentials[imported.id] = credential;
    }
  }
  return added;
}

bool Function(Host) _hostConflicts(Repository draft) =>
    (host) => draft.hosts.any(
      (old) =>
          old.id == host.id ||
          _endpointEquals(old.address, old.port, host.address, host.port),
    );

bool _endpointEquals(String a, int aPort, String b, int bPort) =>
    aPort == bPort && a.trim().toLowerCase() == b.trim().toLowerCase();

bool _credentialHasValues(Credential credential) =>
    credential.password.isNotEmpty ||
    credential.privateKey.isNotEmpty ||
    credential.passphrase.isNotEmpty;

bool _looksLikeJson(Uint8List bytes) {
  var index = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    index = 3;
  }
  while (index < bytes.length) {
    final byte = bytes[index];
    if (byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D) {
      index++;
    } else {
      break;
    }
  }
  if (index >= bytes.length) return false;
  return bytes[index] == 0x7B || bytes[index] == 0x5B;
}

String _nyaErrorText(AppLocalizations l10n, NyaDecodeErrorCode code) =>
    switch (code) {
      NyaDecodeErrorCode.missingPassword ||
      NyaDecodeErrorCode.authenticationFailed => l10n.auxImportNyaPasswordRetry,
      NyaDecodeErrorCode.inputTooLarge => l10n.auxImportNyaTooLarge,
      NyaDecodeErrorCode.unsupportedFormat ||
      NyaDecodeErrorCode.unsupportedVersion ||
      NyaDecodeErrorCode.unsupportedParameters => l10n.auxImportNyaUnsupported,
      NyaDecodeErrorCode.truncated ||
      NyaDecodeErrorCode.invalidZip ||
      NyaDecodeErrorCode.unsafeZipPath ||
      NyaDecodeErrorCode.corruptSnapshot => l10n.auxImportNyaCorrupt,
    };

Future<String?> _askNyaPassword(BuildContext context, {required bool retry}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NyaPasswordDialog(retry: retry),
    );

class _NyaPasswordDialog extends StatefulWidget {
  const _NyaPasswordDialog({required this.retry});
  final bool retry;

  @override
  State<_NyaPasswordDialog> createState() => _NyaPasswordDialogState();
}

class _NyaPasswordDialogState extends State<_NyaPasswordDialog> {
  final password = TextEditingController();
  String? error;

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  void submit() {
    final value = password.text;
    if (value.trim().isEmpty) {
      setState(() => error = context.l10n.auxImportNyaPasswordRequired);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.auxImportNyaPasswordTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: password,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: l10n.auxImportNyaPasswordLabel,
            ),
            onSubmitted: (_) => submit(),
          ),
          if (widget.retry)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.auxImportNyaPasswordRetry,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(onPressed: submit, child: Text(l10n.auxCommonConfirm)),
      ],
    );
  }
}

Future<bool> _confirmNyaCredentialImport(
  BuildContext context,
  int count,
) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.auxImportNyaCredentialNoticeTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.auxImportNyaCredentialNotice),
          const SizedBox(height: 8),
          Text(l10n.auxImportNyaCredentialsReady(count)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.auxImportNyaCredentialConfirm),
        ),
      ],
    ),
  );
  return confirmed == true;
}
