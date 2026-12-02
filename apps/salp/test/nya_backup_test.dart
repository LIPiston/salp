import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/nya/nya_import.dart';
import 'package:salp/core/nya/nya_snapshot.dart';
import 'package:salp/core/nya/redb_reader.dart';

const String _password = 'fixture-nya-backup-password';
const String _inlinePassword = 'fixture-inline-password-sentinel';
const String _accountPassword = 'fixture-account-password-sentinel';
const String _privateKey = 'fixture-private-key-sentinel';
const String _passphrase = 'fixture-passphrase-sentinel';
const String _certificate = 'fixture-certificate-sentinel';

final Uint8List _masterKey = Uint8List.fromList(
  List<int>.generate(32, (index) => (index * 7 + 3) & 0xFF),
);

Uint8List _key(String prefix, String password) {
  final digest = SHA256Digest()
    ..update(utf8.encode(prefix), 0, prefix.length)
    ..update(utf8.encode(password), 0, utf8.encode(password).length);
  final key = Uint8List(32);
  digest.doFinal(key, 0);
  return key;
}

Uint8List _gcmEncrypt(Uint8List key, Uint8List plaintext, int seed) {
  final nonce = Uint8List.fromList(
    List<int>.generate(12, (index) => (seed + index) & 0xFF),
  );
  final cipher = GCMBlockCipher(AESEngine())
    ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
  return Uint8List.fromList([...nonce, ...cipher.process(plaintext)]);
}

String _wrapMasterKey(
  String password, {
  String prefix = 'nyaterm-key-wrap-v1:',
}) {
  final key = _key(prefix, password);
  try {
    return base64Encode(_gcmEncrypt(key, _masterKey, 0x20));
  } finally {
    key.fillRange(0, key.length, 0);
  }
}

String _secret(String plaintext, int seed) =>
    base64Encode(_gcmEncrypt(_masterKey, utf8.encode(plaintext), seed));

String _entity(Object? value) => jsonEncode(value);

NyaPortableSnapshot _snapshot({
  required Map<String, dynamic> sessions,
  Map<String, dynamic>? keys,
  Map<String, dynamic>? passwords,
  Map<String, dynamic>? savedCredentials,
  Map<String, dynamic>? otp,
  List<dynamic>? proxies,
  String? masterKeyToken,
}) {
  final docs = <String, String>{
    'sessions': _entity(sessions),
    if (keys != null) 'keys': _entity(keys),
    if (passwords != null) 'passwords': _entity(passwords),
    if (savedCredentials != null) 'credentials': _entity(savedCredentials),
    if (otp != null) 'otp': _entity(otp),
    if (proxies != null) 'proxies': _entity(proxies),
    if (masterKeyToken != null) 'master_key_token': _entity(masterKeyToken),
  };
  return NyaPortableSnapshot(
    format: NyaContainerFormat.nyaSnapV2,
    snapshot: PortableSnapshot(
      schemaVersion: 3,
      metaJson: '{}',
      entityDocs: docs,
      legacyJsonDocs: const {},
      legacyTextDocs: const {},
    ),
  );
}

Map<String, dynamic> _host(
  String id,
  String name, {
  String host = '192.0.2.10',
  int port = 22,
  String username = 'deploy',
  String? groupId,
  Map<String, dynamic>? auth,
  Map<String, dynamic>? network,
}) => {
  'id': id,
  'name': name,
  'type': 'ssh',
  'host': host,
  'port': port,
  'username': username,
  'group_id': ?groupId,
  'auth': ?auth,
  'network': ?network,
};

void main() {
  test('synthetic encrypted .nya fixture decodes and maps credentials', () {
    final bytes = File('test/fixtures/nya/backup_import_v3.nya')
        .readAsBytesSync();
    final snapshot = decodeNyaPortableSnapshot(
      bytes,
      'fixture-import-password',
    );
    final preview = parseNyaPortableSnapshot(
      snapshot,
      'fixture-import-password',
    );

    expect(preview.hosts.map((host) => host.name), [
      'Inline host',
      'Key host',
      'Account host',
    ]);
    expect(preview.hosts.first.group, 'Production/Web');
    expect(preview.hosts.first.port, 2222);
    expect(preview.credentials.length, 3);
    expect(
      preview.credentials['conn-inline']!.password,
      'fixture-import-inline-password',
    );
    expect(
      preview.credentials['conn-key']!.privateKey,
      'fixture-import-private-key',
    );
    expect(
      preview.credentials['conn-key']!.passphrase,
      'fixture-import-passphrase',
    );
    expect(
      preview.credentials['conn-account']!.password,
      'fixture-import-account-password',
    );
    expect(preview.hosts.first.jumpIds, isEmpty);
    expect(
      preview.hosts.singleWhere((host) => host.id == 'conn-account').jumpIds,
      ['conn-inline'],
    );
    expect(preview.strictCommit, isTrue);
    final warnings = preview.warnings.join('\n');
    expect(warnings, contains('使用代理配置'));
    expect(warnings, contains('SSH 证书未导入'));
    expect(warnings, contains('OTP'));
    expect(warnings, isNot(contains('fixture-import-inline-password')));
    expect(warnings, isNot(contains('fixture-import-private-key')));
    expect(warnings, isNot(contains('fixture-import-account-password')));
  });

  test('inline connection password maps to Credential.password', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        sessions: {
          'groups': [
            {'id': 'group-1', 'name': 'Production'},
          ],
          'connections': [
            _host(
              'connection-1',
              'Inline',
              host: '192.0.2.11',
              port: 2222,
              groupId: 'group-1',
              auth: {
                'mode': 'password',
                'password_source': 'connection',
                'password': _secret(_inlinePassword, 0x40),
                'has_password': true,
              },
            ),
          ],
        },
      ),
      _password,
    );

    expect(preview.hosts.single.group, 'Production');
    expect(preview.hosts.single.port, 2222);
    expect(preview.credentials.length, 1);
    expect(preview.credentials['connection-1']!.password, _inlinePassword);
    final warnings = preview.warnings.join('\n');
    expect(warnings, isNot(contains(_inlinePassword)));
    expect(warnings, isNot(contains(_secret(_inlinePassword, 0x40))));
  });

  test('saved account reference maps password and account username', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        passwords: {
          'passwords': [
            {
              'id': 'account-1',
              'name': 'Fixture account',
              'username': 'account-user',
              'password': _secret(_accountPassword, 0x50),
            },
          ],
        },
        sessions: {
          'groups': <dynamic>[],
          'connections': [
            _host(
              'connection-2',
              'Account',
              auth: {'mode': 'password', 'account_id': 'account-1'},
            ),
          ],
        },
      ),
      _password,
    );

    expect(preview.hosts.single.username, 'account-user');
    expect(preview.credentials['connection-2']!.password, _accountPassword);
    expect(preview.warnings.join(), isNot(contains(_accountPassword)));
  });

  test('legacy password_id reference points at the same saved accounts', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        passwords: {
          'passwords': [
            {
              'id': 'legacy-account',
              'name': 'Legacy',
              'username': 'legacy-user',
              'password': _secret(_accountPassword, 0x60),
            },
          ],
        },
        sessions: {
          'connections': [
            _host(
              'connection-legacy',
              'Legacy',
              auth: {'mode': 'password', 'password_id': 'legacy-account'},
            ),
          ],
        },
      ),
      _password,
    );

    expect(preview.hosts.single.username, 'legacy-user');
    expect(
      preview.credentials['connection-legacy']!.password,
      _accountPassword,
    );
  });

  test(
    'SSH key maps privateKey and passphrase; certificate is warning only',
    () {
      final preview = parseNyaPortableSnapshot(
        _snapshot(
          masterKeyToken: _wrapMasterKey(_password),
          keys: {
            'keys': [
              {
                'id': 'key-1',
                'name': 'Fixture key',
                'key': _secret(_privateKey, 0x70),
                'passphrase': _secret(_passphrase, 0x80),
                'cert': _secret(_certificate, 0x90),
              },
            ],
          },
          sessions: {
            'connections': [
              _host(
                'connection-key',
                'Key',
                auth: {'mode': 'key', 'key_id': 'key-1'},
              ),
            ],
          },
        ),
        _password,
      );

      final credential = preview.credentials['connection-key']!;
      expect(credential.privateKey, _privateKey);
      expect(credential.passphrase, _passphrase);
      expect(credential.privateKey, isNot(contains(_certificate)));
      final warnings = preview.warnings.join();
      expect(warnings, contains('SSH 证书未导入'));
      expect(warnings, isNot(contains(_privateKey)));
      expect(warnings, isNot(contains(_passphrase)));
      expect(warnings, isNot(contains(_certificate)));
    },
  );

  test('account_id wins over a different legacy password_id', () {
    const accountBPassword = 'fixture-account-b-password-sentinel';
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        passwords: {
          'passwords': [
            {
              'id': 'account-a',
              'name': 'A',
              'username': 'user-a',
              'password': _secret(_accountPassword, 0xB0),
            },
            {
              'id': 'account-b',
              'name': 'B',
              'username': 'user-b',
              'password': _secret(accountBPassword, 0xC0),
            },
          ],
        },
        sessions: {
          'connections': [
            _host(
              'connection-primary',
              'Primary',
              host: '192.0.2.111',
              auth: {
                'mode': 'password',
                'account_id': 'account-a',
                'password_id': 'account-b',
              },
            ),
            // Upstream trims account_id; a blank one falls back to password_id.
            _host(
              'connection-fallback',
              'Fallback',
              host: '192.0.2.112',
              auth: {
                'mode': 'password',
                'account_id': '   ',
                'password_id': 'account-b',
              },
            ),
          ],
        },
      ),
      _password,
    );

    expect(preview.hosts.map((host) => host.name), ['Primary', 'Fallback']);
    expect(
      preview.hosts.singleWhere((host) => host.name == 'Primary').username,
      'user-a',
    );
    expect(
      preview.hosts.singleWhere((host) => host.name == 'Fallback').username,
      'user-b',
    );
    expect(
      preview.credentials['connection-primary']!.password,
      _accountPassword,
    );
    expect(
      preview.credentials['connection-fallback']!.password,
      accountBPassword,
    );
    final warnings = preview.warnings.join('\n');
    expect(warnings, isNot(contains('引用多个不同账户')));
    expect(warnings, isNot(contains(_accountPassword)));
    expect(warnings, isNot(contains(accountBPassword)));
  });

  test('referenced accounts with missing, null or blank passwords warn without secrets', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        passwords: {
          'passwords': [
            {'id': 'account-missing', 'username': 'missing-user'},
            {'id': 'account-null', 'username': 'null-user', 'password': null},
            {
              'id': 'account-blank',
              'username': 'blank-user',
              'password': '   ',
            },
          ],
        },
        sessions: {
          'connections': [
            _host(
              'connection-missing',
              'Missing password',
              host: '192.0.2.121',
              auth: {'mode': 'password', 'account_id': 'account-missing'},
            ),
            _host(
              'connection-null',
              'Null password',
              host: '192.0.2.122',
              auth: {'mode': 'password', 'account_id': 'account-null'},
            ),
            _host(
              'connection-blank',
              'Blank password',
              host: '192.0.2.123',
              auth: {'mode': 'password', 'account_id': 'account-blank'},
            ),
          ],
        },
      ),
      _password,
    );

    expect(preview.credentials, isEmpty);
    final missing = '保存账户的密码为空或无法解密，未导入密码';
    expect(
      RegExp(RegExp.escape(missing)).allMatches(preview.warnings.join('\n')),
      hasLength(3),
    );
  });

  test(
    'duplicate endpoints inside one .nya preview are skipped with a warning',
    () {
      final preview = parseNyaPortableSnapshot(
        _snapshot(
          sessions: {
            'connections': [
              _host('dup-a', 'Duplicate A', host: '192.0.2.130'),
              _host('dup-b', 'Duplicate B', host: '192.0.2.130'),
              _host('unique', 'Unique', host: '192.0.2.131'),
            ],
          },
        ),
        _password,
      );

      expect(preview.hosts.map((host) => host.name), ['Duplicate A', 'Unique']);
      expect(preview.warnings.join('\n'), contains('相同 ID 或地址'));
    },
  );

  test(
    'account username is preferred unless blank or connection is explicit',
    () {
      final preview = parseNyaPortableSnapshot(
        _snapshot(
          passwords: {
            'passwords': [
              {'id': 'account-named', 'username': 'account-user'},
              {'id': 'account-blank', 'username': '   '},
            ],
          },
          sessions: {
            'connections': [
              _host(
                'u-null',
                'Default source',
                host: '192.0.2.140',
                username: 'conn-user',
                auth: {'mode': 'none', 'account_id': 'account-named'},
              ),
              _host(
                'u-explicit',
                'Explicit connection',
                host: '192.0.2.141',
                username: 'conn-user',
                auth: {
                  'mode': 'none',
                  'account_id': 'account-named',
                  'username_source': 'connection',
                },
              ),
              _host(
                'u-blank',
                'Blank account name',
                host: '192.0.2.142',
                username: 'conn-user',
                auth: {'mode': 'none', 'account_id': 'account-blank'},
              ),
            ],
          },
        ),
        _password,
      );

      expect(
        preview.hosts
            .singleWhere((host) => host.name == 'Default source')
            .username,
        'account-user',
      );
      expect(
        preview.hosts
            .singleWhere((host) => host.name == 'Explicit connection')
            .username,
        'conn-user',
      );
      expect(
        preview.hosts
            .singleWhere((host) => host.name == 'Blank account name')
            .username,
        'conn-user',
      );
    },
  );

  test('proxy, OTP and jump relationships are reported, not guessed', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        otp: {
          'entries': [
            {'id': 'otp-1', 'issuer': 'fixture', 'username': 'fixture'},
          ],
        },
        proxies: [
          {'id': 'proxy-1', 'name': 'Fixture proxy'},
        ],
        sessions: {
          'connections': [
            _host('jump-1', 'Jump', host: '192.0.2.20'),
            _host(
              'behind-jump',
              'Behind jump',
              host: '192.0.2.21',
              network: {'proxy_jump_id': 'jump-1'},
              auth: {'mode': 'none', 'otp_id': 'otp-1', 'auto_fill_otp': true},
            ),
            _host(
              'proxied',
              'Proxied',
              host: '192.0.2.22',
              network: {'proxy_id': 'proxy-1'},
            ),
            _host('direct', 'Direct', host: '192.0.2.23'),
          ],
        },
      ),
      _password,
    );

    expect(preview.hosts.map((host) => host.name), [
      'Jump',
      'Behind jump',
      'Direct',
    ]);
    final behind = preview.hosts.singleWhere(
      (host) => host.name == 'Behind jump',
    );
    expect(behind.jumpIds, ['jump-1']);
    final warnings = preview.warnings.join('\n');
    expect(warnings, contains('使用代理配置'));
    expect(warnings, contains('OTP 认证未导入'));
    expect(warnings, contains('代理配置未导入'));
    expect(warnings, contains('OTP 条目未导入'));
  });

  test('unresolved jump and host-key alias skip the affected host', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        sessions: {
          'connections': [
            _host(
              'missing-jump',
              'Missing jump',
              host: '192.0.2.30',
              network: {'proxy_jump_id': 'does-not-exist'},
            ),
            _host(
              'alias',
              'Alias',
              host: '192.0.2.31',
              network: {'host_key_alias': 'trusted-alias'},
            ),
          ],
        },
      ),
      _password,
    );

    expect(preview.hosts, isEmpty);
    final warnings = preview.warnings.join();
    expect(warnings, contains('跳板主机缺失'));
    expect(warnings, contains('主机密钥别名'));
  });

  test('existing host id or address is skipped before commit', () {
    final existing = Host(
      id: 'connection-existing',
      name: 'Existing',
      address: '192.0.2.40',
      port: 22,
      username: 'root',
    );
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        sessions: {
          'connections': [
            _host('connection-existing', 'Same id', host: '192.0.2.41'),
            _host('connection-address', 'Same address', host: '192.0.2.40'),
            _host('connection-new', 'New', host: '192.0.2.42'),
          ],
        },
      ),
      _password,
      existingHosts: [existing],
    );

    expect(preview.hosts.map((host) => host.id), ['connection-new']);
    expect(preview.warnings.join(), contains('相同 ID 或地址'));
  });

  test(
    'a wrong backup password keeps hosts and drops undecryptable secrets',
    () {
      final encrypted = _secret(_inlinePassword, 0xD0);
      final preview = parseNyaPortableSnapshot(
        _snapshot(
          masterKeyToken: _wrapMasterKey(_password),
          sessions: {
            'connections': [
              _host(
                'connection-wrong-key',
                'Wrong key',
                host: '192.0.2.50',
                auth: {
                  'mode': 'password',
                  'password_source': 'connection',
                  'password': encrypted,
                  'has_password': true,
                },
              ),
            ],
          },
        ),
        'wrong-file-password',
      );

      expect(preview.hosts.single.name, 'Wrong key');
      expect(preview.credentials, isEmpty);
      final warnings = preview.warnings.join();
      expect(warnings, contains('无法用该备份解密'));
      expect(warnings, isNot(contains(_password)));
      expect(warnings, isNot(contains('wrong-file-password')));
      expect(warnings, isNot(contains(encrypted)));
    },
  );

  test('legacy json_docs sessions are mapped as well', () {
    final snapshot = NyaPortableSnapshot(
      format: NyaContainerFormat.legacyNyaTerm,
      snapshot: PortableSnapshot(
        schemaVersion: 2,
        metaJson: '{}',
        entityDocs: const {},
        legacyJsonDocs: {
          'sessions': _entity({
            'groups': <dynamic>[],
            'connections': [
              _host(
                'legacy-connection',
                'Legacy JSON',
                host: '192.0.2.60',
                auth: {'mode': 'none'},
              ),
            ],
          }),
        },
        legacyTextDocs: const {},
      ),
    );

    final preview = parseNyaPortableSnapshot(snapshot, _password);
    expect(preview.hosts.single.address, '192.0.2.60');
  });

  test(
    'unlinked saved accounts, keys and auto-fill credentials are reported',
    () {
      final preview = parseNyaPortableSnapshot(
        _snapshot(
          masterKeyToken: _wrapMasterKey(_password),
          savedCredentials: {
            'credentials': [
              {
                'id': 'credential-1',
                'name': 'Auto fill',
                'username': 'fixture',
              },
            ],
          },
          passwords: {
            'passwords': [
              {'id': 'unused-account', 'name': 'Unused', 'username': 'fixture'},
            ],
          },
          keys: {
            'keys': [
              {'id': 'unused-key', 'name': 'Unused key'},
            ],
          },
          sessions: {
            'connections': [
              _host('connection-plain', 'Plain', host: '192.0.2.70'),
            ],
          },
        ),
        _password,
      );

      final warnings = preview.warnings.join('\n');
      expect(warnings, contains('账户未关联到已导入主机'));
      expect(warnings, contains('SSH 密钥未关联到已导入主机'));
      expect(warnings, contains('自动填充凭据未关联主机'));
    },
  );

  test('inline password without has_password is locked, not imported', () {
    final preview = parseNyaPortableSnapshot(
      _snapshot(
        masterKeyToken: _wrapMasterKey(_password),
        sessions: {
          'connections': [
            _host(
              'connection-locked',
              'Locked',
              host: '192.0.2.80',
              auth: {
                'mode': 'password',
                'password_source': 'connection',
                'password': 'fixture-plaintext-must-not-be-trusted',
                'has_password': false,
              },
            ),
          ],
        },
      ),
      _password,
    );

    expect(preview.credentials, isEmpty);
    final warnings = preview.warnings.join();
    expect(warnings, contains('内联密码已锁定'));
    expect(warnings, isNot(contains('fixture-plaintext-must-not-be-trusted')));
  });
}
