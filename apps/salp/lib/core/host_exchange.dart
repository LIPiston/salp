import 'dart:convert';

import '../l10n/localization.dart';
import 'host.dart';
import 'host_groups.dart';
import 'repository.dart';

/// Deliberately separate from the vault format: only connection metadata travels.
class HostExchange {
  HostExchange._(this.hosts, this.groups);
  final List<Host> hosts;
  final Set<String> groups;
  static const maxBytes = 4 * 1024 * 1024;

  static Never _invalid() =>
      throw LocalizedFormatException((l10n) => l10n.hostExchangeInvalid);

  static void _keys(Map value, Set<String> allowed) {
    if (value.keys.any((key) => !allowed.contains(key))) _invalid();
  }

  static String _text(Object? value, {bool empty = false}) {
    if (value is! String ||
        value.length > 1024 ||
        (!empty && value.trim().isEmpty) ||
        RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(value)) {
      _invalid();
    }
    return value;
  }

  static HostExchange parse(String source) {
    try {
      if (source.length > maxBytes || utf8.encode(source).length > maxBytes) {
        _invalid();
      }
      final root = jsonDecode(source);
      if (root is! Map) _invalid();
      _keys(root, {'format', 'version', 'groups', 'hosts'});
      if (root['format'] != 'salp-hosts' ||
          root['version'] != 1 ||
          root['version'] is! int) {
        _invalid();
      }
      final rawGroups = root['groups'];
      final rawHosts = root['hosts'];
      if (rawGroups is! List ||
          rawHosts is! List ||
          rawGroups.length > 10000 ||
          rawHosts.length > 10000) {
        _invalid();
      }
      final groups = <String>{};
      for (final raw in rawGroups) {
        final path = _text(raw);
        HostGroups.validatePath(path);
        groups.addAll(HostGroups.ancestors(path));
      }
      final ids = <String, String>{};
      for (final raw in rawHosts) {
        if (raw is! Map) _invalid();
        final ref = _text(raw['ref']);
        if (ids.containsKey(ref)) _invalid();
        ids[ref] = Host.newId();
      }
      final hosts = <Host>[];
      for (final raw in rawHosts.cast<Map>()) {
        _keys(raw, {
          'ref',
          'name',
          'address',
          'port',
          'username',
          'protocol',
          'group',
          'tags',
          'jumps',
        });
        final group = _text(raw['group'], empty: true);
        if (group.isNotEmpty) {
          HostGroups.validatePath(group);
          groups.addAll(HostGroups.ancestors(group));
        }
        final tags = raw['tags'];
        final jumps = raw['jumps'];
        final port = raw['port'];
        if (tags is! List ||
            tags.any((t) => t is! String) ||
            jumps is! List ||
            jumps.any((j) => j is! String || !ids.containsKey(j)) ||
            port is! int) {
          _invalid();
        }
        final host = Host(
          id: ids[raw['ref']]!,
          name: _text(raw['name'], empty: true),
          address: _text(raw['address']),
          port: port,
          username: _text(raw['username'], empty: true),
          protocol: Protocol.values.byName(_text(raw['protocol'])),
          group: group,
          tags: tags.cast<String>(),
          jumpIds: List.unmodifiable(jumps.map((j) => ids[j]!)),
        );
        if (RegExp(r'\s').hasMatch(host.address)) _invalid();
        host.validate();
        hosts.add(host);
      }
      // Cycles cannot be imported as valid connection routes.
      final byId = {for (final host in hosts) host.id: host};
      final done = <String>{}, active = <String>{};
      void visit(String id) {
        if (active.contains(id) || active.length > 8) _invalid();
        if (done.contains(id)) return;
        active.add(id);
        for (final jump in byId[id]!.jumpIds) {
          if (byId[jump]!.protocol != Protocol.ssh) _invalid();
          visit(jump);
        }
        active.remove(id);
        done.add(id);
      }

      for (final host in hosts) {
        visit(host.id);
      }
      return HostExchange._(List.unmodifiable(hosts), Set.unmodifiable(groups));
    } catch (_) {
      // Never surface decoder messages containing pasted secrets or file data.
      _invalid();
    }
  }

  static String export(Repository repository, int authority) {
    repository.checkAuthority(authority);
    final source = const JsonEncoder.withIndent('  ').convert({
      'format': 'salp-hosts',
      'version': 1,
      'groups': repository.hostGroups.toList()..sort(),
      'hosts': [
        for (final host in repository.hosts)
          {
            'ref': host.id,
            'name': host.name,
            'address': host.address,
            'port': host.port,
            'username': host.username,
            'protocol': host.protocol.name,
            'group': host.group,
            'tags': host.tags,
            'jumps': host.jumpIds,
          },
      ],
    });
    parse(source);
    return source;
  }

  Future<void> apply(
    Repository repository,
    int authority, {
    void Function()? authorize,
  }) => repository.update(
    (draft) {
      // Generate identities per application, including repeated imports.
      final ids = {for (final host in hosts) host.id: Host.newId()};
      draft.hostGroups.addAll(groups);
      for (final host in hosts) {
        draft.hosts.add(
          Host(
            id: ids[host.id]!,
            name: host.name,
            address: host.address,
            port: host.port,
            username: host.username,
            protocol: host.protocol,
            group: host.group,
            tags: host.tags,
            jumpIds: host.jumpIds.map((id) => ids[id]!).toList(),
          ),
        );
      }
    },
    authority: authority,
    authorize: authorize,
  );
}
