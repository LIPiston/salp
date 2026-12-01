import '../l10n/localization.dart';

/// Local reauthentication policy. These switches never alter vault encryption,
/// connection authentication, application locking or synchronization passwords.
enum SensitiveAction { credentialEdit, secretReveal, logView, mcpConfigure }

/// User-visible names resolve at read time so the persisted enum id and the
/// stored switch map never depend on translated prose.
extension SensitiveActionLocalization on SensitiveAction {
  String get label => switch (this) {
    SensitiveAction.credentialEdit =>
      appStrings.toolsSensitiveCredentialEditLabel,
    SensitiveAction.secretReveal => appStrings.toolsSensitiveSecretRevealLabel,
    SensitiveAction.logView => appStrings.toolsSensitiveLogViewLabel,
    SensitiveAction.mcpConfigure => appStrings.toolsSensitiveMcpConfigureLabel,
  };

  String get prompt => switch (this) {
    SensitiveAction.credentialEdit =>
      appStrings.toolsSensitiveCredentialEditPrompt,
    SensitiveAction.secretReveal => appStrings.toolsSensitiveSecretRevealPrompt,
    SensitiveAction.logView => appStrings.toolsSensitiveLogViewPrompt,
    SensitiveAction.mcpConfigure => appStrings.toolsSensitiveMcpConfigurePrompt,
  };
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
