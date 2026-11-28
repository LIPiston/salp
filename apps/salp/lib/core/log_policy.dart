/// Local-only policy. It never enables recording automatically.
class LogPolicy {
  LogPolicy({
    this.retentionDays = 7,
    this.maxTotalBytes = 64 * 1024 * 1024,
    this.redact = false,
    List<String> secrets = const [],
  }) : secrets = List.unmodifiable(secrets) {
    if (!retentionChoices.contains(retentionDays) ||
        !sizeChoices.contains(maxTotalBytes) ||
        secrets.length > 32 ||
        secrets.any((s) => s.isEmpty || s.length > 256)) {
      throw const FormatException('日志设置无效：最多32个敏感词，每词1–256字符');
    }
  }

  static const retentionChoices = [1, 7, 30];
  static const sizeChoices = [
    32 * 1024 * 1024,
    64 * 1024 * 1024,
    128 * 1024 * 1024,
  ];
  final int retentionDays, maxTotalBytes;
  final bool redact;
  final List<String> secrets;

  factory LogPolicy.fromJson(Map<String, dynamic> data) => LogPolicy(
    retentionDays: data['retentionDays'] as int? ?? 7,
    maxTotalBytes: data['maxTotalBytes'] as int? ?? 64 * 1024 * 1024,
    redact: data['redact'] == true,
    secrets: List<String>.from(data['secrets'] as List? ?? []),
  );

  Map<String, dynamic> toJson() => {
    'retentionDays': retentionDays,
    'maxTotalBytes': maxTotalBytes,
    'redact': redact,
    'secrets': secrets,
  };

  String get description =>
      '${redact ? '按${secrets.length}个字面敏感词脱敏（不自动识别其他机密）' : '不脱敏，记录原始输出'}；'
      '只在本机加密保存，不同步；单份最多16 MiB，总量最多${maxTotalBytes ~/ (1024 * 1024)} MiB，'
      '保留$retentionDays天。达到总量时先清理最旧的已停止日志，活动日志达到上限会停止记录。';
}
