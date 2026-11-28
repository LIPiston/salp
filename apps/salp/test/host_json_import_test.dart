import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/host_import.dart';

void main() {
  test(
    'official NyaTerm v1 types retain SSH and Telnet protocols and groups',
    () {
      final preview = parseHostJson(
        File('test/fixtures/import/nyaterm-v1.json').readAsStringSync(),
        'NyaTerm',
      );
      expect(preview.hosts.map((h) => h.name), ['Web', 'Lab router']);
      final ssh = preview.hosts.first;
      expect(ssh.protocol, Protocol.ssh);
      expect(ssh.address, 'web.example.com');
      expect(ssh.username, 'deploy');
      expect(ssh.port, 2222);
      expect(ssh.group, 'Production/Web');
      expect(preview.hosts.last.protocol, Protocol.telnet);
      expect(preview.hosts.last.port, 23);
      expect(preview.warnings.join(), contains('local_terminal'));
      expect(preview.warnings.join(), contains('serial'));
    },
  );

  test(
    'NyaTerm omitted root data is reported without leaking field values',
    () {
      final preview = parseHostJson(
        jsonEncode({
          'version': 1,
          'groups': [
            {
              'path': ['Empty'],
            },
          ],
          'custom_icons': {'icon': 'private-icon-payload'},
          'future_settings': {'value': 'private-setting-payload'},
          'sessions': [
            {
              'name': 'Host',
              'type': 'ssh',
              'host': 'example.com',
              'username': 'user',
            },
          ],
        }),
        'NyaTerm',
      );
      expect(preview.hosts.single.name, 'Host');
      expect(preview.warnings.join(), contains('groups'));
      expect(preview.warnings.join(), contains('custom_icons'));
      expect(preview.warnings.join(), contains('future_settings'));
      expect(preview.warnings.join(), isNot(contains('private-icon-payload')));
      expect(
        preview.warnings.join(),
        isNot(contains('private-setting-payload')),
      );
    },
  );

  test('NyaTerm nested network routes cannot turn into direct connections', () {
    for (final network in [
      {'proxy_id': 'proxy-ref'},
      {'proxy_jump_id': 'bastion-ref'},
      {'future_route': 'unsupported'},
      {'host_key_alias': 'trusted-alias'},
    ]) {
      final preview = parseHostJson(
        jsonEncode({
          'version': 1,
          'sessions': [
            {
              'type': 'ssh',
              'name': 'Private',
              'host': 'private.example.com',
              'network': network,
            },
          ],
        }),
        'NyaTerm',
      );
      expect(preview.hosts, isEmpty, reason: '$network');
      expect(preview.warnings.join(), contains('整项跳过'));
    }
  });

  test(
    'unsupported routing keys are checked inside nested objects and lists',
    () {
      final preview = parseHostJson(
        jsonEncode({
          'sessions': [
            {
              'type': 'ssh',
              'host': 'private.example.com',
              'options': [
                {'ProxyCommand': 'touch /tmp/salp-must-never-run'},
              ],
            },
          ],
        }),
        'NyaTerm',
      );
      expect(preview.hosts, isEmpty);
      expect(preview.warnings.join(), contains('整项跳过'));
    },
  );

  test('NyaTerm credentials and refs are reported without exposing values', () {
    final preview = parseHostJson(
      jsonEncode({
        'version': 1,
        'passwords': [
          {'ref': 'account', 'password': 'fixture-secret-sentinel'},
        ],
        'ssh_keys': [
          {'ref': 'key', 'private_key': 'fixture-key-sentinel'},
        ],
        'sessions': [
          {
            'name': 'Server',
            'type': 'ssh',
            'host': 'server.example.com',
            'auth': {'mode': 'password', 'password_ref': 'account'},
          },
        ],
      }),
      'NyaTerm',
    );
    expect(preview.hosts, hasLength(1));
    expect(preview.warnings.join(), contains('凭据'));
    expect(preview.warnings.join(), contains('手动配置'));
    expect(preview.warnings.join(), isNot(contains('fixture-secret-sentinel')));
    expect(preview.warnings.join(), isNot(contains('fixture-key-sentinel')));
  });

  test('unsupported version cannot be interpreted as NyaTerm v1', () {
    expect(
      () => parseHostJson(
        '{"version":2,"sessions":[{"type":"ssh","host":"server.example.com"}]}',
        'NyaTerm',
      ),
      throwsFormatException,
    );
  });

  test(
    'missing and conflicting protocol markers cannot silently become SSH',
    () {
      for (final record in [
        {'host': 'server.example.com'},
        {'host': 'server.example.com', 'type': 'telnet', 'protocol': 'ssh'},
        {'host': 'server.example.com', 'type': 4},
      ]) {
        expect(
          parseHostJson(
            jsonEncode({
              'sessions': [record],
            }),
            'NyaTerm',
          ).hosts,
          isEmpty,
          reason: '$record',
        );
      }
    },
  );

  test(
    'WindTerm profile label and target username map to the correct host',
    () {
      final preview = parseHostJson(
        File('test/fixtures/import/windterm-user.sessions').readAsStringSync(),
        'WindTerm',
      );
      expect(preview.hosts, hasLength(2));
      expect(preview.hosts.first.name, 'Web');
      expect(preview.hosts.first.address, 'web.example.com');
      expect(preview.hosts.first.username, 'deploy');
      expect(preview.hosts.first.group, 'Production/Web');
      expect(preview.hosts.last.protocol, Protocol.telnet);
    },
  );

  test('WindTerm readable autoLogin uses its username and reports secrets', () {
    final preview = parseHostJson(
      jsonEncode([
        {
          'session.protocol': 'SSH',
          'session.target': 'fallback@server.example.com',
          'session.autoLogin': jsonEncode({
            'session.user': 'actual',
            'PasswordEnabled': true,
            'Password': 'fixture-secret-sentinel',
          }),
        },
      ]),
      'WindTerm',
    );
    expect(preview.hosts.single.address, 'server.example.com');
    expect(preview.hosts.single.username, 'actual');
    expect(preview.warnings.join(), contains('凭据'));
    expect(preview.warnings.join(), isNot(contains('fixture-secret-sentinel')));
  });

  test(
    'WindTerm encrypted autoLogin does not invent recovered credentials',
    () {
      final preview = parseHostJson(
        jsonEncode([
          {
            'session.protocol': 'SSH',
            'session.target': 'deploy@server.example.com',
            'session.autoLogin': 'encrypted-placeholder',
            'session.oneKey': 'ref',
          },
        ]),
        'WindTerm',
      );
      expect(preview.hosts.single.username, 'deploy');
      expect(preview.hosts.single.address, 'server.example.com');
      expect(preview.warnings.join(), contains('加密'));
      expect(preview.warnings.join(), contains('手动配置'));
      expect(preview.warnings.join(), isNot(contains('encrypted-placeholder')));
    },
  );

  test('WindTerm unknown proxy fields reject the whole session', () {
    final preview = parseHostJson(
      jsonEncode([
        {
          'session.protocol': 'SSH',
          'session.target': 'server.example.com',
          'session.proxy': 'Corporate',
        },
      ]),
      'WindTerm',
    );
    expect(preview.hosts, isEmpty);
    expect(preview.warnings.join(), contains('整项跳过'));
  });
}
