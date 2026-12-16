/// Device-local settings and bounded delivery history stored in the vault.
class AlertSettings {
  const AlertSettings({
    this.hostIds = const {},
    this.desktop = false,
    this.webhook = false,
    this.webhookUrl = '',
    this.cooldownSeconds = 300,
  });

  final Set<String> hostIds;
  final bool desktop, webhook;
  final String webhookUrl;
  final int cooldownSeconds;

  static Uri? webhookUri(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return null;
    }
    return uri;
  }

  Map<String, dynamic> toJson() => {
    'hosts': hostIds.toList()..sort(),
    'desktop': desktop,
    'webhook': webhook,
    'url': webhookUrl,
    'cooldown': cooldownSeconds,
  };

  factory AlertSettings.restore(Object? value) {
    final data = value is Map ? value : const {};
    final hosts = data['hosts'];
    final cooldown = data['cooldown'];
    return AlertSettings(
      hostIds: Set.unmodifiable(
        hosts is List ? hosts.whereType<String>() : <String>[],
      ),
      desktop: data['desktop'] == true,
      webhook: data['webhook'] == true,
      webhookUrl: data['url'] is String ? data['url'] as String : '',
      cooldownSeconds: cooldown is int && cooldown >= 0 && cooldown <= 86400
          ? cooldown
          : 300,
    );
  }
}

enum AlertDelivery { disabled, pending, sent, failed }

class AlertRecord {
  const AlertRecord({
    required this.id,
    required this.hostId,
    required this.hostLabel,
    required this.message,
    required this.time,
    required this.desktop,
    required this.webhook,
  });
  final String id, hostId, hostLabel, message;
  final DateTime time;
  final AlertDelivery desktop, webhook;

  AlertRecord completed(AlertDelivery desktop, AlertDelivery webhook) =>
      AlertRecord(
        id: id,
        hostId: hostId,
        hostLabel: hostLabel,
        message: message,
        time: time,
        desktop: desktop,
        webhook: webhook,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'host': hostId,
    'label': hostLabel,
    'message': message,
    'time': time.toUtc().toIso8601String(),
    'desktop': desktop.name,
    'webhook': webhook.name,
  };

  static AlertRecord? restore(Object? value) {
    if (value is! Map) return null;
    final time = DateTime.tryParse('${value['time']}');
    if (time == null ||
        value['id'] is! String ||
        value['host'] is! String ||
        value['label'] is! String ||
        value['message'] is! String) {
      return null;
    }
    AlertDelivery status(Object? name) => AlertDelivery.values.firstWhere(
      (entry) => entry.name == name,
      orElse: () => AlertDelivery.failed,
    );
    return AlertRecord(
      id: value['id'] as String,
      hostId: value['host'] as String,
      hostLabel: value['label'] as String,
      message: value['message'] as String,
      time: time,
      desktop: status(value['desktop']),
      webhook: status(value['webhook']),
    );
  }
}
