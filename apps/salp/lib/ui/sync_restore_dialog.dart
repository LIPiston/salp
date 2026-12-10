import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

import '../core/repository.dart';
import '../l10n/localization.dart';

class SyncRestoreDialog extends StatefulWidget {
  const SyncRestoreDialog({super.key, required this.repository});
  final Repository repository;
  @override
  State<SyncRestoreDialog> createState() => _SyncRestoreDialogState();
}

class _SyncRestoreDialogState extends State<SyncRestoreDialog> {
  late final authority = widget.repository.epoch;
  late final current = jsonDecode(
    jsonEncode(widget.repository.syncEntries()),
  ) as Map<String, dynamic>;
  late final backup = jsonDecode(
    jsonEncode(widget.repository.syncBackup),
  ) as Map<String, dynamic>;
  final password = TextEditingController();
  late String version = versions.first;
  List<String> get versions => [
    'local',
    'remote',
    'undo',
    ...backup.keys.where((v) => RegExp(r'^remote:[0-9]+$').hasMatch(v)).toList()
      ..sort(),
  ].where((v) => backup[v] is Map).toList();
  bool busy = false;
  Object? error;

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> restore() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.restoreSyncBackup(
        version: version,
        password: password.text,
        authority: authority,
        expectedEntries: current,
        expectedBackup: backup,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError || e is FormatException
              ? e
              : LocalizedException((l10n) => l10n.auxRestoreFailed),
        );
      }
    } finally {
      password.clear();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selected = Map<String, dynamic>.from(backup[version] as Map);
    final keys = {...current.keys, ...selected.keys}.toList()..sort();
    final added = keys.where((k) => !current.containsKey(k)).toList();
    final removed = keys.where((k) => !selected.containsKey(k)).toList();
    final changed = keys
        .where(
          (k) =>
              current.containsKey(k) &&
              selected.containsKey(k) &&
              !const DeepCollectionEquality().equals(current[k], selected[k]),
        )
        .toList();
    final affected = [...added, ...removed, ...changed];
    String label(String key) {
      final value = selected[key] ?? current[key];
      if (value is Map && value['host'] is Map) {
        return l10n.auxRestoreHost('${value['host']['name']}');
      }
      if (value is Map && value['sshKey'] is Map) {
        return '${l10n.keyLibrarySaved}: ${value['sshKey']['name']}';
      }
      if (value is Map && value['path'] is String) {
        return '${l10n.workspaceFieldGroup}: ${value['path']}';
      }
      return l10n.auxRestoreSnippet(key.substring('snippet:'.length));
    }

    return AlertDialog(
      title: Text(l10n.auxRestoreTitle),
      content: SizedBox(
        width: 620,
        height: MediaQuery.sizeOf(context).height * .6,
        child: ListView(
          children: [
            Text(l10n.auxRestoreIntro),
            if (backup['createdAt'] is String)
              Text(l10n.auxRestoreBackupTime('${backup['createdAt']}')),
            if (backup['endpoint'] is String)
              Text(l10n.auxRestoreBackupSource('${backup['endpoint']}')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: version,
              decoration: InputDecoration(
                labelText: l10n.auxRestoreVersionLabel,
              ),
              items: [
                for (final v in versions)
                  DropdownMenuItem(
                    value: v,
                    child: Text(switch (v) {
                      'local' => l10n.auxRestoreVersionLocal,
                      'remote' => l10n.auxRestoreVersionRemote,
                      'undo' => l10n.auxRestoreVersionUndo,
                      _ => l10n.auxRestoreVersionBranch(
                        int.parse(v.substring(7)) + 1,
                      ),
                    }),
                  ),
              ],
              onChanged: busy ? null : (v) => setState(() => version = v!),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.auxRestoreCounts(
                added.length,
                changed.length,
                removed.length,
              ),
            ),
            Text(l10n.auxRestoreHidden),
            for (final key in affected.take(100))
              Text(
                '${added.contains(key)
                    ? '+'
                    : removed.contains(key)
                    ? '−'
                    : '~'} ${label(key)}',
              ),
            if (affected.length > 100)
              Text(l10n.auxRestoreMore(affected.length - 100)),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              enabled: !busy,
              obscureText: true,
              decoration: InputDecoration(
                labelText: l10n.auxRestoreMasterLabel,
              ),
            ),
            if (error != null) Text('$error'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: busy ? null : restore,
          child: Text(busy ? l10n.auxRestoreBusy : l10n.auxRestoreCommit),
        ),
      ],
    );
  }
}
