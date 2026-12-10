import 'package:material_ui/material_ui.dart';

import '../core/file_association.dart';
import '../core/platform_files.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'dialogs.dart';

class FileAssociationsDialog extends StatefulWidget {
  const FileAssociationsDialog({super.key, required this.repository});
  final Repository repository;

  @override
  State<FileAssociationsDialog> createState() => _FileAssociationsDialogState();
}

class _FileAssociationsDialogState extends State<FileAssociationsDialog> {
  late final authority = widget.repository.epoch;
  bool busy = false;
  bool failed = false;

  Future<void> edit([FileAssociation? rule]) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AssociationEditor(
        repository: widget.repository,
        authority: authority,
        rule: rule,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> remove(FileAssociation rule) async {
    if (!await confirmDialog(
          context,
          context.l10n.filesDelete,
          rule.extension,
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      await widget.repository.removeFileAssociation(rule.extension, authority);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rules = widget.repository.fileAssociations.toList()
      ..sort((a, b) => a.extension.compareTo(b.extension));
    return AlertDialog(
      title: Text(l10n.filesAssociations),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.filesAssociationsNote),
              const SizedBox(height: 16),
              if (rules.isEmpty) Text(l10n.filesAssociationsEmpty),
              for (final rule in rules)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rule.extension,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              rule.executable,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: ValueKey('association-edit-${rule.extension}'),
                        tooltip: l10n.toolsEdit,
                        onPressed: busy ? null : () => edit(rule),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        key: ValueKey('association-delete-${rule.extension}'),
                        tooltip: l10n.filesDelete,
                        onPressed: busy ? null : () => remove(rule),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              if (failed)
                Text(
                  l10n.filesAssociationSaveFailed,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.filesClose),
        ),
        FilledButton.icon(
          key: const Key('association-add'),
          onPressed: busy ? null : () => edit(),
          icon: const Icon(Icons.add),
          label: Text(l10n.filesAssociationAdd),
        ),
      ],
    );
  }
}

class _AssociationEditor extends StatefulWidget {
  const _AssociationEditor({
    required this.repository,
    required this.authority,
    this.rule,
  });
  final Repository repository;
  final int authority;
  final FileAssociation? rule;
  @override
  State<_AssociationEditor> createState() => _AssociationEditorState();
}

class _AssociationEditorState extends State<_AssociationEditor> {
  late final extension = TextEditingController(
    text: widget.rule?.extension ?? '',
  );
  late final executable = TextEditingController(
    text: widget.rule?.executable ?? '',
  );
  late final arguments = TextEditingController(
    text: widget.rule?.arguments.join('\n') ?? '',
  );
  bool busy = false;
  bool invalid = false;
  bool failed = false;

  @override
  void dispose() {
    extension.dispose();
    executable.dispose();
    arguments.dispose();
    super.dispose();
  }

  Future<void> choose() async {
    try {
      final file = await PlatformFiles.pickFile();
      if (!mounted || file?.path == null) return;
      widget.repository.checkAuthority(widget.authority);
      setState(() => executable.text = file!.path!);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      invalid = false;
      failed = false;
    });
    try {
      final rule = FileAssociation(
        extension: extension.text,
        executable: executable.text,
        arguments: arguments.text.isEmpty ? [] : arguments.text.split('\n'),
      );
      await widget.repository.saveFileAssociation(
        rule,
        widget.authority,
        replacing: widget.rule?.extension,
      );
      if (mounted) Navigator.pop(context);
    } on FormatException {
      if (mounted) setState(() => invalid = true);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.filesAssociationAdd),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('association-extension'),
                controller: extension,
                enabled: !busy,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.filesAssociationExtension,
                  hintText: '.txt',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('association-executable'),
                controller: executable,
                enabled: !busy,
                decoration: InputDecoration(
                  labelText: l10n.filesAssociationApplication,
                  suffixIcon: IconButton(
                    tooltip: l10n.filesAssociationChoose,
                    onPressed: busy ? null : choose,
                    icon: const Icon(Icons.folder_open),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('association-arguments'),
                controller: arguments,
                enabled: !busy,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: l10n.filesAssociationArguments,
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.filesAssociationArgumentsHint('{file}')),
              if (invalid || failed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    invalid
                        ? l10n.filesAssociationInvalid
                        : l10n.filesAssociationSaveFailed,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (busy) const LinearProgressIndicator(),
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
          key: const Key('association-save'),
          onPressed: busy ? null : save,
          child: Text(l10n.hostEditorSave),
        ),
      ],
    );
  }
}
