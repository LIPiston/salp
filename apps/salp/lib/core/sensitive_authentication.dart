import '../l10n/localization.dart';

/// Local reauthentication policy. These switches never alter vault encryption,
/// connection authentication, application locking or synchronization passwords.
enum SensitiveAction {
  credentialEdit('编辑已存凭据', '编辑凭据前验证主密码'),
  secretReveal('显示敏感内容', '显示敏感内容前验证主密码'),
  logView('查看本地日志', '查看日志前验证主密码'),
  mcpConfigure('配置 MCP 权限', '配置 MCP 前验证主密码');

  const SensitiveAction(this.label, this.prompt);
  final String label;
  final String prompt;
}

class SensitiveAuthentication {
  SensitiveAuthentication([Map<String, dynamic> values = const {}])
    : _required = {
        for (final action in SensitiveAction.values)
          action: values[action.name] != false,
      };

  final Map<SensitiveAction, bool> _required;

  bool requires(SensitiveAction action) => _required[action]!;

  SensitiveAuthentication withAction(SensitiveAction action, bool enabled) =>
      SensitiveAuthentication({...toJson(), action.name: enabled});

  Map<String, bool> toJson() => {
    for (final action in SensitiveAction.values) action.name: requires(action),
  };
}
