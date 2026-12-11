/// Stable, deliberately non-secret diagnostics shared by MCP entry points.
class McpRemoteError extends StateError {
  McpRemoteError(
    this.code,
    String message, {
    this.retryable = false,
    this.requiresUserAction = false,
    this.details = const {},
  }) : super(message);
  final String code;
  final bool retryable, requiresUserAction;
  final Map<String, dynamic> details;
  Map<String, dynamic> toJson() => {
    'code': code,
    'message': message,
    'retryable': retryable,
    'requiresUserAction': requiresUserAction,
    ...details,
  };
}
