import 'package:material_ui/material_ui.dart';

import '../core/host_groups.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';

Future<String?> showHostGroupDialog(
  BuildContext context,
  Repository repository, {
  String? path,
  String? parent,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      _HostGroupDialog(repository: repository, path: path, parent: parent),
);

class _HostGroupDialog extends StatefulWidget {
  const _HostGroupDialog({required this.repository, this.path, this.parent});
  final Repository repository;
  final String? path, parent;

  @override
  State<_HostGroupDialog> createState() => _HostGroupDialogState();
}

class _HostGroupDialogState extends State<_HostGroupDialog> {
  late final authority = widget.repository.epoch;
  late final name = TextEditingController(
    text: widget.path == null ? '' : HostGroups.label(widget.path!),
  );
  late String parent = _initialParent();
  bool saving = false;
  String? error;

  String _initialParent() {
    if (widget.path == null) {
      return HostGroups.isValidPath(widget.parent ?? '') ? widget.parent! : '';
    }
    final ancestors = HostGroups.ancestors(widget.path!);
    return ancestors.length > 1 ? ancestors[ancestors.length - 2] : '';
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final l10n = context.l10n;
    final label = name.text;
    if (label.contains('/') || !HostGroups.isValidPath(label)) {
      setState(() => error = l10n.hostGroupsInvalid);
      return;
    }
    final destination = parent.isEmpty ? label : '$parent/$label';
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (widget.path == null) {
        await widget.repository.createHostGroup(destination, authority);
      } else {
        await widget.repository.relocateHostGroup(
          widget.path!,
          destination,
          authority,
        );
      }
      if (mounted) Navigator.pop(context, destination);
    } catch (failure) {
      if (mounted) {
        setState(() {
          saving = false;
          error = failure is LocalizedException
              ? failure.toString()
              : l10n.hostGroupsSaveFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final parents =
        HostGroups(widget.repository.hosts, paths: widget.repository.hostGroups)
            .paths
            .where(
              (path) =>
                  HostGroups.isValidPath(path) &&
                  (widget.path == null ||
                      !HostGroups.includes(widget.path!, path)),
            )
            .toSet()
          ..addAll(parent.isEmpty ? [] : [parent]);
    final choices = parents.toList()..sort();
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(
        widget.path == null ? l10n.hostGroupsNew : l10n.hostGroupsEdit,
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('host-group-name'),
                controller: name,
                enabled: !saving,
                autofocus: true,
                decoration: InputDecoration(labelText: l10n.hostGroupsName),
                onSubmitted: (_) => save(),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: const Key('host-group-parent'),
                initialValue: parent,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.hostGroupsParent),
                items: [
                  DropdownMenuItem(value: '', child: Text(l10n.hostGroupsRoot)),
                  for (final path in choices)
                    DropdownMenuItem(
                      value: path,
                      child: Text(
                        path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: saving
                    ? null
                    : (value) => setState(() => parent = value ?? ''),
              ),
              if (widget.path != null) ...[
                const SizedBox(height: 16),
                Text(
                  l10n.hostGroupsEffect,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 16),
                Text(
                  error!,
                  key: const Key('host-group-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          key: const Key('host-group-save'),
          onPressed: saving ? null : save,
          child: Text(l10n.hostEditorSave),
        ),
      ],
    );
  }
}
