import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/repository.dart';
import '../core/sensitive_authentication.dart';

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
      decoration: const InputDecoration(labelText: '当前主密码'),
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, password.text),
        child: const Text('确定'),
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
      throw StateError('保护设置已变化');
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
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('主密码不正确或授权已失效，请重试')));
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
  String? error;

  @override
  void initState() {
    super.initState();
    authority = widget.repository.epoch;
  }

  Future<void> change(SensitiveAction action, bool enabled) async {
    try {
      widget.repository.checkAuthority(authority);
      final password = await _passwordDialog(context, '验证当前主密码以更改再认证');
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
        setState(() => error = '未更改保护，请检查当前主密码或重新打开设置');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('敏感操作再认证'),
    scrollable: true,
    content: SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '各类默认开启；设置主密码后生效。更改开关需验证当前主密码。关闭仅跳过该类再次验证，保险库和日志仍加密，应用锁定与同步验证继续生效。普通连接不增加主密码验证。',
          ),
          if (widget.repository.masterPassword == null)
            const Text('请先返回设置创建主密码；纯本地使用仍可不设置。'),
          for (final action in SensitiveAction.values)
            SwitchListTile(
              title: Text(action.label),
              value: widget.repository.sensitiveAuthentication.requires(action),
              onChanged: busy || widget.repository.masterPassword == null
                  ? null
                  : (enabled) => change(action, enabled),
            ),
          if (error != null) Text(error!),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  );
}
