import '../l10n/localization.dart';
import 'tunnels.dart';

/// Local vault configuration, never a running listener or a credential copy.
class ForwardingRule {
  const ForwardingRule({
    required this.id,
    required this.name,
    required this.hostId,
    required this.kind,
    required this.listenPort,
    this.target = '',
    this.targetPort = 0,
  });

  final String id, name, hostId, target;
  final TunnelKind kind;
  final int listenPort, targetPort;

  void validate() {
    if (id.isEmpty ||
        hostId.isEmpty ||
        name.trim().isEmpty ||
        name.length > 100 ||
        name.contains(RegExp(r'[\x00-\x1f\x7f]')) ||
        listenPort < 0 ||
        listenPort > 65535 ||
        (kind != TunnelKind.dynamic &&
            (target.trim().isEmpty ||
                target.contains(RegExp(r'[\s\x00-\x1f\x7f]')) ||
                targetPort < 1 ||
                targetPort > 65535))) {
      throw LocalizedFormatException((l10n) => l10n.forwardingRuleInvalid);
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'hostId': hostId,
    'kind': kind.name,
    'listenPort': listenPort,
    'target': target,
    'targetPort': targetPort,
  };

  factory ForwardingRule.fromJson(Map<String, dynamic> json) {
    final rule = ForwardingRule(
      id: json['id'] as String,
      name: json['name'] as String,
      hostId: json['hostId'] as String,
      kind: TunnelKind.values.byName(json['kind'] as String),
      listenPort: json['listenPort'] as int,
      target: json['target'] as String? ?? '',
      targetPort: json['targetPort'] as int? ?? 0,
    );
    rule.validate();
    return rule;
  }
}
