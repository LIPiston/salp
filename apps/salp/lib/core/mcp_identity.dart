class McpClientIdentity {
  const McpClientIdentity(
    this.agentId,
    this.name, {
    this.version = '',
    this.contextId,
    this.agentName = '',
  });
  final String agentId, name, version;
  final String? contextId;

  /// Human name of the MCP key that started the operation. Unlike [name],
  /// this is not replaced by the client's initialize handshake.
  final String agentName;
  String get display => version.isEmpty ? name : '$name $version';
  static String clean(Object? text, {int limit = 96}) {
    if (text is! String) return '';
    final stripped = text
        .replaceAll(RegExp(r'\x1b\[[0-?]*[ -/]*[@-~]'), '')
        .replaceAll(
          RegExp(r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]'),
          '',
        )
        .trim();
    return String.fromCharCodes(stripped.runes.take(limit));
  }
}
