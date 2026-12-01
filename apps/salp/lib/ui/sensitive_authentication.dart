import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/repository.dart';
import '../core/sensitive_authentication.dart';
import '../l10n/localization.dart';

Future<String?> _passwordDialog(BuildContext context, String title) =>
    showDialog<String>(
      context: context,
      builder: (_) => _SensitivePasswordDialog(title: title),
    );

class _SensitivePasswordDialog extends StatefulWidget {
  const _SensitivePasswordDialog({required this.title});
  final String title;
  @override
  State<_SensitivePasswordDialog> createState() =>
      _SensitivePasswordDialogState();
}

class _SensitivePasswordDialogState extends State<_SensitivePasswordDialog> {
  final password = TextEditingController();
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: password,
      autofocus: true,
      obscureText: true,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: context.l10n.auxSensitivePasswordLabel,
      ),
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.auxCommonCancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, password.text),
        child: Text(context.l10n.auxCommonConfirm),
      ),
    ],
  );
}

Future<void Function()?> authorizeSensitiveDialog(
  BuildContext context,
  Repository repository,
  SensitiveAction action,
) async {
  final authority = repository.epoch;
  final verifier = jsonEncode(repository.masterPassword);
  final policy = jsonEncode(repository.sensitiveAuthentication.toJson());
  try {
    repository.checkAuthority(authority);
    String? password;
    if (repository.requiresSensitiveAuthentication(action)) {
      password = await _passwordDialog(context, action.prompt);
      if (password == null || !context.mounted) return null;
    }
    repository.checkAuthority(authority);
    if (verifier != jsonEncode(repository.masterPassword) ||
        policy != jsonEncode(repository.sensitiveAuthentication.toJson())) {
      throw LocalizedStateError((l10n) => l10n.auxSensitivePolicyChanged);
    }
    final check = await repository.authorizeSensitive(
      action,
      authority: authority,
      password: password,
    );
    if (!context.mounted) return null;
    check();
    return check;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.auxSensitiveAuthFailed)),
      );
    }
    return null;
  }
}

class SensitiveAuthenticationDialog extends StatefulWidget {
  const SensitiveAuthenticationDialog({super.key, required this.repository});
  final Repository repository;

  @override
  State<SensitiveAuthenticationDialog> createState() =>
      _SensitiveAuthenticationDialogState();
}

class _SensitiveAuthenticationDialogState
    extends State<SensitiveAuthenticationDialog> {
  late final int authority;
  bool busy = false;
  Object? error;

  @override
  void initState() {
    super.initState();
    authority = widget.repository.epoch;
  }

  Future<void> change(SensitiveAction action, bool enabled) async {
    try {
      widget.repository.checkAuthority(authority);
      final password = await _passwordDialog(
        context,
        context.l10n.auxSensitiveVerifyChange,
      );
      if (password == null || !mounted) return;
      setState(() {
        busy = true;
        error = null;
      });
      await widget.repository.setSensitiveAuthentication(
        action,
        enabled,
        password,
        authority,
      );
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(
          () => error = LocalizedException(
            (l10n) => l10n.auxSensitiveChangeFailed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.auxSensitiveTitle),
      scrollable: true,
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.auxSensitiveIntro),
            if (widget.repository.masterPassword == null)
              Text(l10n.auxSensitiveNeedMaster),
            for (final action in SensitiveAction.values)
              SwitchListTile(
                key: Key('sensitive-action-${action.name}'),
                title: Text(action.label),
                value: widget.repository.sensitiveAuthentication.requires(
                  action,
                ),
                onChanged: busy || widget.repository.masterPassword == null
                    ? null
                    : (enabled) => change(action, enabled),
              ),
            if (error != null) Text('$error'),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonClose),
        ),
      ],
    );
  }
}
