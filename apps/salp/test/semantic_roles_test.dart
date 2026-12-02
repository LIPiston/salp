import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/highlight_presets.dart';
import 'package:salp/core/semantic_roles.dart';

/// Every category id that the pinned NyaTerm v2.0.8 `semantic_roles.rs`
/// consumes, plus the two explicit Salp adapters (`builtin-link`,
/// `builtin-weekday`) required by the catalog.
const structuredIds = <String>{
  'builtin-command',
  'builtin-path',
  'builtin-permissions',
  'builtin-prompt',
  'builtin-net-keyword',
  'builtin-net-port',
  'builtin-net-address',
  'builtin-net-vlan',
  'builtin-net-secondary',
  'builtin-keyword',
  'builtin-comment',
  'builtin-link',
  'builtin-weekday',
  'builtin-month',
  'builtin-perm-read',
  'builtin-perm-write',
  'builtin-perm-execute',
  'builtin-perm-special',
};

void main() {
  group('LineRole detection', () {
    const fixtures = <LineRole, String>{
      LineRole.ipOutput:
          '2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500',
      LineRole.fileListingOutput:
          '-rw-r--r--  1 root root  1234 Oct 30 10:00 file.txt',
      LineRole.psOutput:
          'root      1234  0.0  0.1 123456 7890 ?        Ss   Oct30   0:01 /usr/sbin/sshd',
      LineRole.psFullOutput:
          'root           1       0  0 Oct30 ?      00:00:01 /usr/lib/systemd/systemd',
      LineRole.gitDiffOutput: 'diff --git a/src/main.rs b/src/main.rs',
      LineRole.gitLogOutput:
          'commit 3f2a1b9c8d7e6f5a4b3c2d1e0f9a8b7c6d5e4f3a',
      LineRole.fileStatOutput: '  File: /etc/passwd',
      LineRole.fileAclOutput: 'user::rw-',
      LineRole.testOutput: 'test foo::bar ... ok',
      LineRole.rustToolOutput: '   Compiling serde v1.0.0',
      LineRole.cCompilerOutput: "main.c:10:5: error: 'x' undeclared",
      LineRole.sqlOutput: 'SELECT * FROM users WHERE id = 1',
      LineRole.gitStatusOutput: 'On branch main',
      LineRole.containerOutput:
          'a1b2c3d4e5f6   nginx   Up 2 hours   80/tcp   web',
      LineRole.systemdOutput:
          '     Active: active (running) since Fri 2026-10-30 10:00:00 CST',
      LineRole.socketOutput:
          'LISTEN 0      128          0.0.0.0:22        0.0.0.0:*',
      LineRole.diskUsageOutput: '/dev/sda1       100G   60G   40G  60% /',
      LineRole.memoryUsageOutput:
          'Mem:           31Gi       5.2Gi        20Gi       1.0Gi       6.5Gi        25Gi',
      LineRole.buildOutput: 'error[E0308]: mismatched types',
      LineRole.logOutput:
          '2026/10/30 21:00:00 [error] 1234#0: *5 open() failed',
      LineRole.networkConfigOutput: 'interface GigabitEthernet1/0/22',
    };

    for (final entry in fixtures.entries) {
      test('detects ${entry.key.name}', () {
        expect(detectLineRole(entry.value), entry.key);
      });
    }

    test('ordinary output stays unknown', () {
      expect(detectLineRole('hello world'), LineRole.unknown);
      expect(detectLineRole(''), LineRole.unknown);
      expect(detectLineRole('total 48'), LineRole.unknown);
    });
  });

  group('role fields', () {
    void expectField(String line, String text, String rule) {
      final role = detectLineRole(line);
      final fields = roleFields(role, line);
      final match = fields.where((field) => roleFieldText(line, field) == text);
      expect(
        match.map((field) => field.rule),
        contains(rule),
        reason: '$text in $line (${role.name})',
      );
    }

    test('ip interface and mtu', () {
      const line =
          '2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP';
      expectField(line, 'eth0', 'builtin-address');
      expectField(line, 'BROADCAST,MULTICAST,UP,LOWER_UP', 'builtin-constant');
      expectField(line, '1500', 'builtin-number');
      expectField(line, 'UP', 'builtin-success');
    });

    test('ls long listing permissions and columns', () {
      const line = '-rw-r--r--  1 root root  1234 Oct 30 10:00 file.txt';
      expectField(line, '-', 'builtin-comment');
      expectField(line, '1', 'builtin-number');
      expectField(line, '1234', 'builtin-number');
      expectField(line, 'Oct', 'builtin-datetime');
      expectField(line, 'Oct', 'builtin-month');
      expectField(line, 'r', 'builtin-perm-read');
      expectField(line, 'w', 'builtin-perm-write');
    });

    test('ls special permission characters', () {
      const line = '-rwsr-sr-t 1 root root 1 Oct 1 f';
      expectField(line, 's', 'builtin-perm-special');
      expectField(line, 't', 'builtin-perm-special');
    });

    test('ps aux numeric columns', () {
      const line =
          'root      1234  0.0  0.1 123456 7890 ?        Ss   Oct30   0:01 /usr/sbin/sshd';
      expectField(line, '1234', 'builtin-number');
      expectField(line, '0.0', 'builtin-number');
      expectField(line, '0:01', 'builtin-number');
    });

    test('ps -ef command column', () {
      const line =
          'root           1       0  0 Oct30 ?      00:00:01 /usr/lib/systemd/systemd';
      expectField(line, '1', 'builtin-number');
      expectField(line, '00:00:01', 'builtin-duration');
      expectField(line, '/usr/lib/systemd/systemd', 'builtin-command');
    });

    test('git diff paths, numbers and hashes', () {
      expectField(
        'diff --git a/src/main.rs b/src/main.rs',
        'a/src/main.rs',
        'builtin-path',
      );
      expectField('@@ -1,7 +1,7 @@ fn main()', '@@ -1,7 +1,7 @@', 'builtin-number');
      expectField('index 3f2a1b9..8d7e6f5 100644', '3f2a1b9..8d7e6f5', 'builtin-uuid');
    });

    test('git log hash, author and date', () {
      const hash = 'commit 3f2a1b9c8d7e6f5a4b3c2d1e0f9a8b7c6d5e4f3a';
      expectField(hash, '3f2a1b9c8d7e6f5a4b3c2d1e0f9a8b7c6d5e4f3a', 'builtin-uuid');
      expectField(
        'Author: Lao Liu <lao@example.com>',
        'Lao Liu <lao@example.com>',
        'builtin-variable',
      );
      expectField(
        'Date:   Thu Oct 30 23:00:00 2026 +0800',
        'Thu Oct 30 23:00:00 2026 +0800',
        'builtin-datetime',
      );
    });

    test('stat file, size, permissions and timestamps', () {
      expectField('  File: /etc/passwd', '/etc/passwd', 'builtin-path');
      expectField(
        '  Size: 1234      \tBlocks: 8          IO Block: 4096   regular file',
        '1234',
        'builtin-number',
      );
      expectField(
        'Access: (0644/-rw-r--r--)  Uid: (    0/    root)   Gid: (    0/    root)',
        'r',
        'builtin-perm-read',
      );
      expectField(
        '  Modify: 2026-10-30 10:00:00.000000000 +0800',
        '2026-10-30 10:00:00.000000000 +0800',
        'builtin-datetime',
      );
    });

    test('getfacl path and permissions', () {
      expectField('# file: test.txt', 'test.txt', 'builtin-path');
      expectField('user::rw-', 'r', 'builtin-perm-read');
      expectField('mask::rwx', 'x', 'builtin-perm-execute');
    });

    test('test runner verdict and counts', () {
      expectField('test foo::bar ... ok', 'ok', 'builtin-success');
      expectField('test foo::bar ... FAILED', 'FAILED', 'builtin-error');
      expectField('running 5 tests', '5', 'builtin-number');
      expectField(
        'test result: ok. 5 passed; 0 failed; 0 ignored',
        '5',
        'builtin-number',
      );
    });

    test('cargo progress verbs', () {
      expectField('   Compiling serde v1.0.0', 'Compiling', 'builtin-info');
      expectField(
        '    Finished release [optimized] target(s) in 5.01s',
        'Finished',
        'builtin-success',
      );
    });

    test('c compiler location and level', () {
      const line = "main.c:10:5: error: 'x' undeclared";
      expectField(line, 'main.c', 'builtin-path');
      expectField(line, '10:5', 'builtin-number');
      expectField(line, 'error', 'builtin-error');
    });

    test('sql keywords', () {
      const line = 'SELECT * FROM users WHERE id = 1';
      expectField(line, 'SELECT', 'builtin-keyword');
      expectField(line, 'FROM', 'builtin-keyword');
      expectField(line, 'WHERE', 'builtin-keyword');
    });

    test('git status labels and paths', () {
      expectField('On branch main', 'main', 'builtin-success');
      expectField(
        'Changes not staged for commit:',
        'Changes not staged for commit:',
        'builtin-warn',
      );
      expectField('\tmodified:   src/main.rs', 'modified:', 'builtin-error');
      expectField('\tmodified:   src/main.rs', 'src/main.rs', 'builtin-path');
    });

    test('docker container id and status', () {
      const line = 'a1b2c3d4e5f6   nginx   Up 2 hours   80/tcp   web';
      expectField(line, 'a1b2c3d4e5f6', 'builtin-uuid');
      expectField(line, 'Up', 'builtin-success');
      expectField('a1b2c3d4e5f6 nginx Exited (1) 2 hours ago', 'Exited', 'builtin-error');
    });

    test('systemd state and timestamp', () {
      const line =
          '     Active: active (running) since Fri 2026-10-30 10:00:00 CST';
      expectField(line, 'active (running)', 'builtin-success');
      expectField(line, 'Fri 2026-10-30 10:00:00 CST', 'builtin-datetime');
    });

    test('socket state and ports', () {
      const line = 'LISTEN 0      128          0.0.0.0:22        0.0.0.0:*';
      expectField(line, 'LISTEN', 'builtin-success');
      expectField(line, '22', 'builtin-number');
    });

    test('disk usage sizes, percentages and mount points', () {
      const line = '/dev/sda1       100G   60G   40G  92% /';
      expectField(line, '/dev/sda1', 'builtin-path');
      expectField(line, '100G', 'builtin-size');
      expectField(line, '92%', 'builtin-error');
      expectField(line, '/', 'builtin-path');
    });

    test('memory usage sizes and labels', () {
      const line =
          'Mem:           31Gi       5.2Gi        20Gi       1.0Gi       6.5Gi        25Gi';
      expectField(line, 'Mem:', 'builtin-constant');
      expectField(line, '31Gi', 'builtin-size');
    });

    test('build diagnostics level, code and location', () {
      expectField('error[E0308]: mismatched types', 'error', 'builtin-error');
      expectField('error[E0308]: mismatched types', 'E0308', 'builtin-constant');
      expectField('   --> src/main.rs:10:5', 'src/main.rs', 'builtin-path');
      expectField('   --> src/main.rs:10:5', ':10:5', 'builtin-number');
    });

    test('log severity, timestamp and status', () {
      const line = '2026/10/30 21:00:00 [error] 1234#0: *5 open() failed';
      expectField(line, '[error]', 'builtin-error');
      expectField(
        line,
        '2026/10/30 21:00:00',
        'builtin-datetime',
      );
      const access =
          '192.168.1.10 - - [30/Oct/2026:21:00:00 +0800] "GET / HTTP/1.1" 404 12';
      expectField(access, '404', 'builtin-warn');
    });

    test('nginx access log status classes and gin method', () {
      const ok = '1.2.3.4 - - [30/Oct/2026:21:00:00 +0800] "GET / HTTP/1.1" 200 1';
      expectField(ok, '200', 'builtin-success');
      const gin = '[GIN] 2026/10/30 - 23:14:08 | 200 | 127.0.0.1 | GET "/health"';
      expectField(gin, '200', 'builtin-success');
      expectField(gin, 'GET', 'builtin-command');
    });

    test('network configuration keywords, ports, vlans and addresses', () {
      expectField(
        'interface GigabitEthernet1/0/22',
        'interface',
        'builtin-net-keyword',
      );
      expectField(
        'interface GigabitEthernet1/0/22',
        'GigabitEthernet1/0/22',
        'builtin-net-port',
      );
      expectField(
        'port trunk allow-pass vlan 3320 3330',
        '3320',
        'builtin-net-vlan',
      );
      expectField(
        'ip address 10.2.2.10 255.255.255.0',
        '10.2.2.10',
        'builtin-net-address',
      );
      expectField(
        'ip address 10.2.2.10 255.255.255.0',
        '255.255.255.0',
        'builtin-net-secondary',
      );
    });

    test('overlong logical lines suppress role fields', () {
      final line = '-rw-r--r--  1 root root  1234 Oct 30 10:00 ${'a' * 8200}';
      expect(detectLineRole(line), LineRole.unknown);
      expect(roleFields(LineRole.fileListingOutput, line), isEmpty);
    });

    test('UTF-8 byte spans survive CJK and emoji', () {
      const line = '# file: 中文/😀.txt';
      final fields = roleFields(LineRole.fileAclOutput, line);
      final path = fields.firstWhere(
        (field) => field.rule == 'builtin-path',
      );
      expect(roleFieldText(line, path), '中文/😀.txt');
      expect(path.start, 8);
      // The emoji is four UTF-8 bytes but two UTF-16 code units.
      expect(path.end - path.start, greaterThan('中文/😀.txt'.length));
    });
  });

  group('structured scanners', () {
    Set<String> allEnabled() => {
      ...structuredIds,
      for (final category in builtinHighlightCatalog) category.id,
    };

    test('prompt, command and path scanners', () {
      const line = r'user@host:~$ echo /tmp/file';
      final matches = structuredMatches(line, enabled: allEnabled());
      Iterable<String> texts(String rule) => matches
          .where((match) => match.rule == rule)
          .map((match) => roleFieldText(line, match));

      expect(texts('builtin-prompt'), contains(r'$'));
      expect(texts('builtin-command'), contains('echo'));
      expect(texts('builtin-path'), contains('/tmp/file'));
    });

    test('bracketed prompt sign is punctuated', () {
      const line = '[user@host ~]# echo hi';
      final matches = structuredMatches(line, enabled: allEnabled());
      final prompts = matches
          .where((match) => match.rule == 'builtin-prompt')
          .map((match) => roleFieldText(line, match))
          .toList();
      expect(prompts, containsAll(['[', ']']));
    });

    test('permissions scanner paints the token and each permission class', () {
      const line = '-rw-r--r--';
      final matches = structuredMatches(line, enabled: allEnabled());
      final rules = matches.map((match) => match.rule).toSet();
      expect(rules, contains('builtin-permissions'));
      expect(rules, contains('builtin-perm-read'));
      expect(rules, contains('builtin-perm-write'));
      expect(rules, contains('builtin-operator'));
    });

    test('link adapter reuses the exact upstream URL pattern', () {
      expect(
        urlHighlightPattern,
        builtinHighlightCatalog
            .firstWhere((category) => category.id == 'builtin-url')
            .patterns
            .single,
      );
      const line = 'see https://example.com/a?b=1 now';
      final matches = structuredMatches(line, enabled: allEnabled());
      final links = matches
          .where((match) => match.rule == 'builtin-link')
          .map((match) => roleFieldText(line, match));
      expect(links, contains('https://example.com/a?b=1'));
    });

    test('weekday adapter reuses the pinned datetime alternatives', () {
      const alternatives = 'Mon|Tues?|Wed|Thu|Thur|Fri|Sat|Sun';
      expect(weekdayPattern, alternatives);
      final datetime = builtinHighlightCatalog
          .firstWhere((category) => category.id == 'builtin-datetime')
          .patterns
          .join('|');
      expect(datetime, contains(alternatives));
      const line = 'Mon 2026-10-30 10:00:00';
      final matches = structuredMatches(line, enabled: allEnabled());
      final weekdays = matches
          .where((match) => match.rule == 'builtin-weekday')
          .map((match) => roleFieldText(line, match));
      expect(weekdays, contains('Mon'));
    });

    test('link and weekday spans stay aligned after surrogate pairs', () {
      const line = '😀 https://example.com/path Mon';
      final matches = structuredMatches(line, enabled: allEnabled());
      final link = matches.firstWhere((match) => match.rule == 'builtin-link');
      final weekday = matches.firstWhere(
        (match) => match.rule == 'builtin-weekday',
      );
      expect(roleFieldText(line, link), 'https://example.com/path');
      expect(roleFieldText(line, weekday), 'Mon');
    });

    test('every structured category id emits a real span', () {
      const fixtures = <String>[
        r'user@host:~$ echo /tmp/file',
        '-rw-r--r--',
        '-rwxr-sr-t 1 root root 1 Oct 1 f',
        'interface GigabitEthernet1/0/22',
        'port trunk allow-pass vlan 3320 3330',
        'ip address 10.2.2.10 255.255.255.0',
        'SELECT * FROM users',
        'see https://example.com/a now',
        'Mon 2026-10-30 10:00:00',
      ];
      final emitted = <String>{};
      for (final line in fixtures) {
        emitted.addAll(
          structuredMatches(line, enabled: allEnabled()).map(
            (match) => match.rule,
          ),
        );
      }
      expect(emitted, containsAll(structuredIds));
    });
  });
}
