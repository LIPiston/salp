import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:salp/core/host.dart';
import 'package:salp/core/repository.dart';

import 'ssh_gate.dart';

class SftpFixture {
  SftpFixture(this.root, this.repo, this.host, this.gate);
  final Directory root;
  final Repository repo;
  final Host host;
  final SshGate gate;
  String get remote => '${root.path}/remote';
  String get local => '${root.path}/local';

  static Future<SftpFixture> create(String fixture) async {
    final config =
        jsonDecode(await File('$fixture/public.json').readAsString()) as Map;
    final root = await Directory(fixture).createTemp('sftp-reconnect-');
    final gate = SshGate();
    await gate.start(config['port'] as int);
    final repo = Repository(
      await Directory('${root.path}/repo').create(),
      Uint8List(32),
    );
    final host = Host(
      id: 'files',
      name: '文件恢复验证',
      address: '127.0.0.1',
      port: gate.listener.port,
      username: config['username'] as String,
    );
    repo.hosts.add(host);
    repo.credentials[host.id] = Credential(
      privateKey: await File('$fixture/client_key').readAsString(),
    );
    repo.knownHosts[host.endpoint] = 'ssh-ed25519 ${config['fingerprint']}';
    await Directory('${root.path}/remote').create();
    await Directory('${root.path}/local').create();
    await File('${root.path}/remote/readme.txt')
        .writeAsString('remote-original');
    return SftpFixture(root, repo, host, gate);
  }

  Future<void> close() async {
    await gate.close();
    await root.delete(recursive: true);
  }
}
