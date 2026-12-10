import 'dart:io';

/// An explicitly typed new-connection target.
///
/// The home search field only creates a draft when the whole text is an
/// unambiguous `host`, `host:port`, `user@host`, bracketed IPv6 or a bare IPv6
/// address, or `ssh [-p port] user@host`. SSH input is parsed as data, never
/// passed to a shell; extra options and remote commands are not supported.
/// Anything else stays a search query; no username or credential is guessed.
class HostTarget {
  const HostTarget({
    required this.address,
    this.username = '',
    this.port = 22,
  });

  final String address;

  /// Empty when the input omitted `user@`; the host form then requires it for
  /// SSH/Mosh instead of inventing a default.
  final String username;
  final int port;

  String get endpoint => '[$address]:$port';

  static const _controls = r'[\x00-\x1f\x7f]';

  /// Returns null when [raw] is not an explicit connection target.
  static HostTarget? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty || RegExp(_controls).hasMatch(text)) return null;
    if (text == 'ssh') return null;
    if (text.startsWith('ssh ')) {
      if (RegExp(r'''[;&|`$<>(){}!"']''').hasMatch(text)) return null;
      final command = RegExp(
        r'^ssh +(?:-p +([0-9]{1,5}) +)?([^\s]+)(?: +-p +([0-9]{1,5}))?$',
      ).firstMatch(text);
      if (command == null || (command[1] != null && command[3] != null)) {
        return null;
      }
      final targetText = command[2]!;
      if (targetText.startsWith('-')) return null;
      final target = parse(targetText);
      if (target == null) return null;
      final portText = command[1] ?? command[3];
      if (portText == null) return target;
      final port = _parsePort(portText);
      // Do not silently choose between a port in the target and a -p flag.
      final endpoint = targetText.split('@').last;
      if (port == null ||
          (endpoint.startsWith('[')
              ? !endpoint.endsWith(']')
              : _count(endpoint, ':') == 1)) {
        return null;
      }
      return HostTarget(
        address: target.address,
        username: target.username,
        port: port,
      );
    }
    if (text.contains('://')) return null;
    if (text.contains('@') ? _count(text, '@') > 1 : false) return null;
    if (text.contains(RegExp(r'[\s/\\?#]'))) return null;
    // A colons-only string is neither a host nor a meaningful search target.
    if (RegExp(r'^:+$').hasMatch(text)) return null;

    var rest = text;
    var username = '';
    final at = text.indexOf('@');
    if (at >= 0) {
      username = text.substring(0, at);
      rest = text.substring(at + 1);
      if (!_validUsername(username) || rest.isEmpty) return null;
    }

    var port = 22;
    String address;
    if (rest.startsWith('[')) {
      final close = rest.indexOf(']');
      if (close <= 1) return null;
      address = rest.substring(1, close);
      final tail = rest.substring(close + 1);
      if (tail.isNotEmpty) {
        if (!tail.startsWith(':')) return null;
        final parsed = _parsePort(tail.substring(1));
        if (parsed == null) return null;
        port = parsed;
      }
      if (!_isIpv6(address)) return null;
    } else {
      final first = rest.indexOf(':');
      if (first < 0) {
        address = rest;
      } else if (rest.indexOf(':', first + 1) >= 0) {
        // Multiple colons can only be a bare IPv6 address, which carries no
        // port without brackets.
        if (!_isIpv6(rest)) return null;
        address = rest;
      } else {
        final parsed = _parsePort(rest.substring(first + 1));
        if (parsed == null) return null;
        address = rest.substring(0, first);
        port = parsed;
      }
    }

    if (!_validAddress(address)) return null;
    return HostTarget(address: address, username: username, port: port);
  }

  static int _count(String value, String character) {
    var count = 0;
    for (var index = 0; index < value.length; index++) {
      if (value[index] == character) count++;
    }
    return count;
  }

  static bool _validUsername(String value) {
    if (value.isEmpty || value.length > 128 || value.contains(':')) {
      return false;
    }
    return !value.contains(RegExp(r'[\s\x00-\x1f\x7f/\\?#@\[\]]'));
  }

  static bool _validAddress(String value) {
    if (value.isEmpty || value.length > 253) return false;
    if (value.contains(RegExp(r'[\s\x00-\x1f\x7f/\\?#@\[\]]'))) return false;
    // A trailing or leading dot is never a usable host name.
    if (value == '.' || value.startsWith('.') || value.endsWith('.')) {
      return false;
    }
    return true;
  }

  static int? _parsePort(String value) {
    if (!RegExp(r'^[0-9]{1,5}$').hasMatch(value)) return null;
    final port = int.tryParse(value);
    if (port == null || port < 1 || port > 65535) return null;
    return port;
  }

  static bool _isIpv6(String value) {
    final zone = value.indexOf('%');
    final address = zone < 0 ? value : value.substring(0, zone);
    if (zone >= 0) {
      final zoneId = value.substring(zone + 1);
      if (zoneId.isEmpty || !RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(zoneId)) {
        return false;
      }
    }
    final parsed = InternetAddress.tryParse(address);
    return parsed != null && parsed.type == InternetAddressType.IPv6;
  }
}
