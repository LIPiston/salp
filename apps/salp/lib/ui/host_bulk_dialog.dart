import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/host_groups.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

Future<bool?> showHostBulkDialog(
  BuildContext context,
  Repository repository,
  Set<String> ids,
) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _HostChangesDialog(repository: repository, ids: ids),
);

Future<bool?> showHostDefaultsDialog(
  BuildContext context,
  Repository repository,
  String group,
) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _HostChangesDialog(repository: repository, group: group),
);

class _HostChangesDialog extends StatefulWidget {
  const _HostChangesDialog({required this.repository, this.ids, this.group});
  final Repository repository;
  final Set<String>? ids;
  final String? group;

  @override
  State<_HostChangesDialog> createState() => _HostChangesDialogState();
}

class _HostChangesDialogState extends State<_HostChangesDialog> {
  final fields = <String, TextEditingController>{
    for (final key in ['name', 'username', 'port', 'group', 'tags'])
      key: TextEditingController(),
  };
  final enabled = <String>{};
  late final authority = widget.repository.epoch;
  late final selected = widget.repository.hosts
      .where((host) => widget.ids?.contains(host.id) == true)
      .toList();
  late final expected = {for (final host in selected) host.id: host.toJson()};
  Protocol protocol = Protocol.ssh;
  String tagMode = 'replace';
  bool review = false, saving = false;
  String? error;
  Map<String, Map<String, dynamic>>? reviewDefaults;
  bool get defaults => widget.group != null;

  @override
  void initState() {
    super.initState();
    if (defaults) {
      final values = widget.repository.hostGroupDefaults[widget.group] ?? {};
      enabled.addAll(values.keys);
      for (final key in ['username', 'port']) {
        fields[key]!.text = values[key]?.toString() ?? '';
      }
      protocol = Protocol.values.byName(values['protocol'] as String? ?? 'ssh');
    }
  }

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> patch() {
    final l10n = context.l10n;
    final result = <String, dynamic>{};
    for (final key in enabled) {
      if (key == 'protocol') {
        result[key] = protocol.name;
      } else if (key == 'tags') {
        result[key] = Host.parseTags(fields[key]!.text);
      } else if (key == 'port') {
        final value = int.tryParse(fields[key]!.text.trim());
        if (value == null || value < 1 || value > 65535) {
          throw FormatException(l10n.hostEditorPortInvalid);
        }
        result[key] = value;
      } else {
        final value = fields[key]!.text.trim();
        if (key == 'group' && value.isNotEmpty) HostGroups.validatePath(value);
        if (key == 'username' && value.isEmpty) {
          throw FormatException(l10n.hostEditorUsernameRequired);
        }
        result[key] = value;
      }
    }
    return result;
  }

  Map<String, dynamic> after(Host host, Map<String, dynamic> changes) {
    final result = {...host.toJson(), ...changes};
    if (enabled.contains('tags')) {
      final tags = changes['tags'] as List<String>;
      result['tags'] = switch (tagMode) {
        'add' => Host.normalizeTags([...host.tags, ...tags]),
        'remove' =>
          host.tags
              .where(
                (tag) => !tags.any((t) => t.toLowerCase() == tag.toLowerCase()),
              )
              .toList(),
        _ => tags,
      };
    }
    final inherited = host.inheritedFields.where(
      (key) => !changes.containsKey(key),
    );
    final group = result['group'] as String;
    final source = reviewDefaults ?? widget.repository.hostGroupDefaults;
    final values = <String, dynamic>{
      'username': 'root',
      'port': 22,
      'protocol': 'ssh',
      ...?source[''],
    };
    if (group.isNotEmpty) {
      for (final path in HostGroups.ancestors(group)) {
        values.addAll(source[path] ?? const {});
      }
    }
    for (final key in inherited) {
      result[key] = values[key];
    }
    Host.fromJson(result).validate();
    return result;
  }

  void prepareReview() {
    try {
      final changes = patch();
      reviewDefaults = {
        for (final entry in widget.repository.hostGroupDefaults.entries)
          entry.key: Map<String, dynamic>.from(entry.value),
      };
      for (final host in selected) {
        after(host, changes);
      }
      setState(() {
        review = true;
        error = null;
      });
    } catch (failure) {
      setState(
        () => error = failure is LocalizedException
            ? failure.toString()
            : (failure is FormatException
                  ? failure.message.toString()
                  : context.l10n.hostGroupsSaveFailed),
      );
    }
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final changes = patch();
      if (defaults) {
        await widget.repository.setHostGroupDefaults(
          widget.group!,
          changes,
          authority,
          expectedDefaults: reviewDefaults,
        );
      } else {
        await widget.repository.bulkEditHosts(
          selected.map((host) => host.id),
          name: changes['name'] as String?,
          username: changes['username'] as String?,
          port: changes['port'] as int?,
          protocol: changes['protocol'] == null ? null : protocol,
          group: changes['group'] as String?,
          tags: tagMode == 'replace' ? changes['tags'] as List<String>? : null,
          addTags: tagMode == 'add'
              ? changes['tags'] as List<String>? ?? []
              : [],
          removeTags: tagMode == 'remove'
              ? changes['tags'] as List<String>? ?? []
              : [],
          expected: expected,
          expectedDefaults: reviewDefaults,
          authority: authority,
        );
      }
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (failure) {
      if (mounted) {
        setState(() {
          saving = false;
          error = failure is LocalizedException
              ? failure.toString()
              : context.l10n.hostGroupsSaveFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final labels = {
      'name': l10n.workspaceFieldName,
      'username': l10n.workspaceFieldUsername,
      'port': l10n.workspaceFieldPort,
      'protocol': l10n.workspaceFieldProtocol,
      'group': l10n.workspaceFieldGroup,
      'tags': l10n.workspaceHostTags,
    };
    final keys = defaults
        ? ['username', 'port', 'protocol']
        : labels.keys.toList();
    final changes = review ? patch() : <String, dynamic>{};
    final parentValues = !defaults
        ? <String, dynamic>{}
        : widget.group!.isEmpty
        ? <String, dynamic>{'username': 'root', 'port': 22, 'protocol': 'ssh'}
        : widget.repository.inheritedHostDefaults(
            widget.group!.contains('/')
                ? widget.group!.substring(0, widget.group!.lastIndexOf('/'))
                : '',
          );
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
      ),
      insetPadding: const EdgeInsets.all(SalpTokens.space4),
      title: Text(
        defaults
            ? '${l10n.hostDefaultsTitle} · ${widget.group!.isEmpty ? l10n.hostDefaultsGlobal : widget.group}'
            : l10n.hostBulkTitle(selected.length),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(defaults ? l10n.hostDefaultsHelp : l10n.hostBulkHelp),
              if (!review) ...[
                for (final key in keys) ...[
                  CheckboxListTile(
                    key: Key('host-change-$key'),
                    contentPadding: EdgeInsets.zero,
                    value: enabled.contains(key),
                    title: Text(labels[key]!),
                    subtitle: defaults && !enabled.contains(key)
                        ? Text(
                            '${l10n.hostDefaultsInherited}: ${parentValues[key] ?? ''}',
                          )
                        : null,
                    onChanged: saving
                        ? null
                        : (value) => setState(() {
                            if (value == true) {
                              enabled.add(key);
                            } else {
                              enabled.remove(key);
                            }
                          }),
                  ),
                  if (enabled.contains(key))
                    key == 'protocol'
                        ? DropdownButtonFormField<Protocol>(
                            initialValue: protocol,
                            items: [
                              for (final p in Protocol.values)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(p.name.toUpperCase()),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => protocol = value!),
                          )
                        : TextField(
                            key: Key('host-change-input-$key'),
                            controller: fields[key],
                            decoration: InputDecoration(
                              labelText: labels[key],
                              suffixIcon: key != 'group'
                                  ? null
                                  : PopupMenuButton<String>(
                                      tooltip: l10n.workspaceFieldGroup,
                                      onSelected: (value) =>
                                          fields[key]!.text = value,
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: '',
                                          child: Text(l10n.workspaceUngrouped),
                                        ),
                                        for (final path in HostGroups(
                                          widget.repository.hosts,
                                          paths: widget.repository.hostGroups,
                                        ).paths.where(HostGroups.isValidPath))
                                          PopupMenuItem(
                                            value: path,
                                            child: Text(path),
                                          ),
                                      ],
                                    ),
                            ),
                          ),
                  if (key == 'tags' && enabled.contains(key))
                    DropdownButtonFormField<String>(
                      key: const Key('host-change-tag-mode'),
                      initialValue: tagMode,
                      isExpanded: true,
                      items: [
                        DropdownMenuItem(
                          value: 'replace',
                          child: Text(l10n.hostBulkReplaceTags),
                        ),
                        DropdownMenuItem(
                          value: 'add',
                          child: Text(l10n.hostBulkAddTags),
                        ),
                        DropdownMenuItem(
                          value: 'remove',
                          child: Text(l10n.hostBulkRemoveTags),
                        ),
                      ],
                      onChanged: (value) => setState(() => tagMode = value!),
                    ),
                ],
              ] else ...[
                const Divider(),
                if (defaults)
                  for (final key in keys)
                    Text(
                      '${labels[key]}: ${reviewDefaults?[widget.group]?[key] ?? l10n.hostDefaultsInherited} → ${changes[key] ?? l10n.hostDefaultsInherited}',
                    )
                else
                  for (final host in selected) ...[
                    Text(
                      host.label,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    for (final key in keys)
                      if (changes.containsKey(key) ||
                          host.toJson()[key].toString() !=
                              after(host, changes)[key].toString())
                        Text(
                          '${labels[key]}: ${host.toJson()[key]} → ${after(host, changes)[key]}${host.inheritedFields.contains(key) && changes.containsKey(key) ? ' · ${l10n.hostDefaultsOverride}' : ''}',
                        ),
                    const Divider(),
                  ],
              ],
              if (error != null)
                Text(
                  error!,
                  key: const Key('host-change-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        if (review)
          TextButton(
            onPressed: saving
                ? null
                : () => setState(() {
                    review = false;
                    reviewDefaults = null;
                  }),
            child: Text(l10n.workspaceEdit),
          ),
        FilledButton(
          key: Key(review ? 'host-change-save' : 'host-change-review'),
          onPressed: saving || (!defaults && enabled.isEmpty)
              ? null
              : review
              ? save
              : prepareReview,
          child: Text(review ? l10n.hostEditorSave : l10n.hostBulkReview),
        ),
      ],
    );
  }
}
