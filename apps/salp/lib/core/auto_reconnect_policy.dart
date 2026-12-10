class AutoReconnectPolicy {
  const AutoReconnectPolicy({
    this.maxAttempts = 5,
    this.initialDelay = const Duration(seconds: 2),
    this.maximumDelay = const Duration(seconds: 30),
  });

  final int maxAttempts;
  final Duration initialDelay;
  final Duration maximumDelay;

  Duration? delayFor(int attempt) {
    if (attempt < 0 || attempt >= maxAttempts) return null;
    final seconds = initialDelay.inSeconds * (1 << attempt);
    return Duration(seconds: seconds).compareTo(maximumDelay) > 0
        ? maximumDelay
        : Duration(seconds: seconds);
  }
}
