import 'host.dart';

bool matchesWords(String text, String query) {
  final searchable = text.toLowerCase();
  return query
      .toLowerCase()
      .trim()
      .split(RegExp(r'\s+'))
      .every(searchable.contains);
}

String hostSearchText(Host host) =>
    '${host.label} ${host.address} ${host.port} ${host.username} ${host.group} ${host.protocol.name} ${host.tags.join(' ')}';
