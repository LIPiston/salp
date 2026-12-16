import '../l10n/localization.dart';
import 'vault_cipher.dart';

import 'dart:convert';

enum Protocol { ssh, telnet, mosh, vnc, rdp }

class Host {
  Host({
    required this.id,
    required this.name,
    required this.address,
    this.port = 22,
    this.username = 'root',
    this.group = '',
    List<String> tags = const [],
    this.protocol = Protocol.ssh,
    List<String> inheritedFields = const [],
    this.jumpIds = const [],
    this.probe = const HostProbeSettings(),
  }) : tags = normalizeTags(tags),
       inheritedFields = List.unmodifiable(inheritedFields);
  final String id, name, address, username, group;
  final int port;
  final Protocol protocol;
  final List<String> inheritedFields;
  final List<String> jumpIds;
  final HostProbeSettings probe;
  final List<String> tags;

  /// Tags are display labels; matching is case insensitive. Keep the first
  /// spelling and detach the collection from caller-owned JSON and drafts.
  static List<String> normalizeTags(Iterable<String> source) {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in source) {
      if (raw.contains(RegExp(r'[\x00-\x1f\x7f,，]'))) {
        throw LocalizedFormatException((l10n) => l10n.hostTagsInvalid);
      }
      final value = raw.trim();
      if (value.isEmpty) continue;
      if (value.runes.length > 40) {
        throw LocalizedFormatException((l10n) => l10n.hostTagsInvalid);
      }
      if (seen.add(value.toLowerCase())) result.add(value);
      if (result.length > 20) {
        throw LocalizedFormatException((l10n) => l10n.hostTagsInvalid);
      }
    }
    return List.unmodifiable(result);
  }

  static List<String> parseTags(String text) =>
      normalizeTags(text.split(RegExp('[,，]')));

  static List<String> _decodeTags(Object? value) {
    if (value == null) return const [];
    if (value is! List || value.any((tag) => tag is! String)) {
      throw LocalizedFormatException((l10n) => l10n.hostTagsInvalid);
    }
    return value.cast<String>();
  }

  String get endpoint => '[$address]:$port';
  String get label => name.isEmpty ? address : name;
  static String newId() => base64Url.encode(VaultCipher.randomBytes(12));
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'port': port,
    'username': username,
    'group': group,
    'tags': tags,
    'protocol': protocol.name,
    if (inheritedFields.isNotEmpty) 'inheritedFields': inheritedFields,
    'jumps': jumpIds,
    'probe': probe.toJson(),
  };
  factory Host.fromJson(Map<String, dynamic> j) => Host(
    id: j['id'] as String,
    name: j['name'] as String,
    address: j['address'] as String,
    port: j['port'] as int,
    username: j['username'] as String,
    group: j['group'] as String? ?? '',
    tags: _decodeTags(j['tags']),
    protocol: Protocol.values.byName(j['protocol'] as String? ?? 'ssh'),
    inheritedFields: List<String>.unmodifiable(
      j['inheritedFields'] as List? ?? const [],
    ),
    jumpIds: List<String>.from(j['jumps'] as List? ?? []),
    probe: HostProbeSettings.fromJson(j['probe']),
  );
  void validate() {
    if (inheritedFields.any(
      (field) => !const {'port', 'username', 'protocol'}.contains(field),
    )) {
      throw const FormatException('Invalid inherited fields');
    }
    if (address.trim().isEmpty ||
        address.contains('\x00') ||
        port < 1 ||
        port > 65535) {
      throw LocalizedFormatException((l10n) => l10n.storageHostAddressInvalid);
    }
    if ((protocol == Protocol.ssh || protocol == Protocol.mosh) &&
        username.trim().isEmpty) {
      throw LocalizedFormatException(
        (l10n) => l10n.storageHostUsernameRequired,
      );
    }
    if (jumpIds.length > 8 ||
        jumpIds.contains(id) ||
        jumpIds.toSet().length != jumpIds.length) {
      throw LocalizedFormatException((l10n) => l10n.storageHostJumpPathInvalid);
    }
  }
}

class Credential {
  const Credential({
    this.password = '',
    this.privateKey = '',
    this.passphrase = '',
    this.useAgent = false,
    this.keyId = '',
  });
  final String password, privateKey, passphrase, keyId;
  final bool useAgent;
  Map<String, dynamic> toJson() => {
    'password': password,
    'privateKey': privateKey,
    'passphrase': passphrase,
    'useAgent': useAgent,
    if (keyId.isNotEmpty) 'keyId': keyId,
  };
  factory Credential.fromJson(Map<String, dynamic> j) => Credential(
    password: j['password'] as String? ?? '',
    privateKey: j['privateKey'] as String? ?? '',
    passphrase: j['passphrase'] as String? ?? '',
    useAgent: j['useAgent'] == true,
    keyId: j['keyId'] as String? ?? '',
  );
}

class HostProbeSettings {
  const HostProbeSettings({this.enabled = false, this.intervalSeconds = 300});
  static const intervals = [15, 30, 60, 300, 900, 1800];
  final bool enabled;
  final int intervalSeconds;
  bool get persistent => intervalSeconds < 60;
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'intervalSeconds': intervalSeconds,
  };
  factory HostProbeSettings.fromJson(Object? json) => json is Map
      ? HostProbeSettings(
          enabled: json['enabled'] == true,
          intervalSeconds: intervals.contains(json['intervalSeconds'])
              ? json['intervalSeconds'] as int
              : 300,
        )
      : const HostProbeSettings();
}
