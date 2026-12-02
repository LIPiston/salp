import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/highlight.dart';
import 'package:salp/core/highlight_presets.dart';
import 'package:xterm/xterm.dart';

int colorOf(String id) =>
    builtinHighlightCatalog.firstWhere((category) => category.id == id).color;

/// Enables only [ids] (every other built-in category is off) so a painted cell
/// can only come from the role or scanner under test.
Map<String, bool> only(Set<String> ids) => {
  for (final category in builtinHighlightCatalog) category.id: ids.contains(category.id),
};

Future<TerminalHighlighter> paint(
  Terminal terminal,
  String text, {
  Map<String, bool>? settings,
  List<HighlightRule> custom = const [],
  int row = 0,
}) async {
  terminal.write(text);
  final highlighter = TerminalHighlighter(terminal, [
    ...custom,
    ...builtinHighlightRules(settings ?? const {}),
  ]);
  await highlighter.colors(terminal.buffer, row);
  return highlighter;
}

void main() {
  group('all 21 line roles paint through TerminalHighlighter', () {
    const fixtures = <String, (String, String, String)>{
      'ip': (
        '2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500',
        'eth0',
        'builtin-address',
      ),
      'ls': (
        '-rw-r--r--  1 root root  1234 Oct 30 10:00 file.txt',
        'r',
        'builtin-perm-read',
      ),
      'ps': (
        'root      1234  0.0  0.1 123456 7890 ?        Ss   Oct30   0:01 /usr/sbin/sshd',
        '1234',
        'builtin-number',
      ),
      'ps-full': (
        'root           1       0  0 Oct30 ?      00:00:01 /usr/lib/systemd/systemd',
        '/usr/lib/systemd/systemd',
        'builtin-command',
      ),
      'git-diff': (
        'diff --git a/src/main.rs b/src/main.rs',
        'a/src/main.rs',
        'builtin-path',
      ),
      'git-log': (
        'commit 3f2a1b9c8d7e6f5a4b3c2d1e0f9a8b7c6d5e4f3a',
        '3f2a1b9c8d7e6f5a4b3c2d1e0f9a8b7c6d5e4f3a',
        'builtin-uuid',
      ),
      'stat': ('  File: /etc/passwd', '/etc/passwd', 'builtin-path'),
      'acl': ('user::rw-', 'rw-', 'builtin-perm-read'),
      'test': ('test foo::bar ... ok', 'ok', 'builtin-success'),
      'rust': ('   Compiling serde v1.0.0', 'Compiling', 'builtin-info'),
      'cc': ("main.c:10:5: error: 'x' undeclared", 'main.c', 'builtin-path'),
      'sql': ('SELECT * FROM users WHERE id = 1', 'SELECT', 'builtin-keyword'),
      'status': ('On branch main', 'main', 'builtin-success'),
      'docker': (
        'a1b2c3d4e5f6   nginx   Up 2 hours   80/tcp   web',
        'a1b2c3d4e5f6',
        'builtin-uuid',
      ),
      'systemd': (
        '     Active: active (running) since Fri 2026-10-30 10:00:00 CST',
        'active (running)',
        'builtin-success',
      ),
      'socket': (
        'LISTEN 0      128          0.0.0.0:22        0.0.0.0:*',
        'LISTEN',
        'builtin-success',
      ),
      'disk': (
        '/dev/sda1       100G   60G   40G  92% /',
        '92%',
        'builtin-error',
      ),
      'memory': (
        'Mem:           31Gi       5.2Gi        20Gi       1.0Gi       6.5Gi        25Gi',
        '31Gi',
        'builtin-size',
      ),
      'build': ('error[E0308]: mismatched types', 'error', 'builtin-error'),
      'log': (
        '2026/10/30 21:00:00 [error] 1234#0: *5 open() failed',
        '[error]',
        'builtin-error',
      ),
      'network': (
        'interface GigabitEthernet1/0/22',
        'GigabitEthernet1/0/22',
        'builtin-net-port',
      ),
    };

    for (final entry in fixtures.entries) {
      test('${entry.key} role', () async {
        final terminal = Terminal()..resize(120, 4);
        final (line, text, id) = entry.value;
        final cell = line.indexOf(text);
        final highlighter = await paint(
          terminal,
          line,
          settings: only({id}),
        );
        try {
          expect(
            highlighter.cached(terminal.buffer, 0)[cell],
            colorOf(id),
            reason: '${entry.key} at cell $cell',
          );
        } finally {
          highlighter.dispose();
        }
      });
    }
  });

  group('Unicode and wrapped logical lines', () {
    test('CJK/emoji byte spans convert to terminal cells', () async {
      final terminal = Terminal()..resize(60, 4);
      final highlighter = await paint(
        terminal,
        '# file: 中文/😀.txt',
        settings: only({'builtin-path'}),
      );
      try {
        final colors = highlighter.cached(terminal.buffer, 0);
        expect(colors[8], colorOf('builtin-path'));
        expect(colors[10], colorOf('builtin-path'));
      } finally {
        highlighter.dispose();
      }
    });

    test('role fields on a wrapped logical line paint later rows', () async {
      final terminal = Terminal()..resize(12, 8);
      const line =
          'root           1       0  0 Oct30 ?      00:00:01 /usr/lib/systemd/systemd';
      final highlighter = await paint(
        terminal,
        line,
        settings: only({'builtin-command'}),
      );
      try {
        final commandStart = line.indexOf('/usr/lib/systemd/systemd');
        final targetRow = commandStart ~/ 12;
        final targetCell = commandStart % 12;
        expect(
          highlighter.cached(terminal.buffer, targetRow)[targetCell],
          colorOf('builtin-command'),
        );
        expect(targetRow, greaterThan(0));
      } finally {
        highlighter.dispose();
      }
    });
  });

  group('precedence', () {
    test('custom rules beat structured role fields', () async {
      final terminal = Terminal()..resize(60, 2);
      final highlighter = await paint(
        terminal,
        '-rw-r--r--  1 root root  1234 Oct 30 10:00 file.txt',
        settings: only({'builtin-perm-read'}),
        custom: [HighlightRule('r', 0xff112233)],
      );
      try {
        expect(highlighter.cached(terminal.buffer, 0)[1], 0xff112233);
      } finally {
        highlighter.dispose();
      }
    });

    test('structured month beats generic datetime on the same token', () async {
      final terminal = Terminal()..resize(60, 2);
      const line = '-rw-r--r--  1 root root  1234 Oct 30 10:00 file.txt';
      final cell = line.indexOf('Oct');
      final highlighter = await paint(
        terminal,
        line,
        settings: only({'builtin-datetime', 'builtin-month'}),
      );
      try {
        expect(highlighter.cached(terminal.buffer, 0)[cell], colorOf('builtin-month'));
        expect(
          highlighter.cached(terminal.buffer, 0)[cell],
          isNot(colorOf('builtin-datetime')),
        );
      } finally {
        highlighter.dispose();
      }
    });

    test('explicit ANSI colours still win over structured roles', () async {
      final terminal = Terminal()..resize(60, 2);
      final highlighter = await paint(
        terminal,
        '\x1b[31m-rw-r--r--\x1b[0m  1 root root 1234 Oct 30 10:00 f',
        settings: only({'builtin-perm-read', 'builtin-perm-write'}),
      );
      try {
        final colors = highlighter.cached(terminal.buffer, 0);
        for (var cell = 0; cell < 10; cell++) {
          expect(colors.containsKey(cell), isFalse);
        }
      } finally {
        highlighter.dispose();
      }
    });
  });

  group('Salp adapters for the two upstream-reserved sources', () {
    test('link colours URL spans ahead of the generic URL rule', () async {
      final terminal = Terminal()..resize(80, 2);
      const line = 'see https://example.com/a?b=1 now';
      final highlighter = await paint(
        terminal,
        line,
        settings: only({'builtin-url', 'builtin-link'}),
      );
      try {
        final start = line.indexOf('https');
        expect(highlighter.cached(terminal.buffer, 0)[start], colorOf('builtin-link'));
      } finally {
        highlighter.dispose();
      }
    });

    test('URL still paints through builtin-url when link is disabled', () async {
      final terminal = Terminal()..resize(80, 2);
      const line = 'see https://example.com/a?b=1 now';
      final highlighter = await paint(
        terminal,
        line,
        settings: only({'builtin-url'}),
      );
      try {
        final start = line.indexOf('https');
        expect(highlighter.cached(terminal.buffer, 0)[start], colorOf('builtin-url'));
      } finally {
        highlighter.dispose();
      }
    });

    test('weekday overrides only the weekday token of a datetime', () async {
      final terminal = Terminal()..resize(80, 2);
      const line = 'Mon 2026-10-30 10:00:00';
      final highlighter = await paint(
        terminal,
        line,
        settings: only({'builtin-datetime', 'builtin-weekday'}),
      );
      try {
        final colors = highlighter.cached(terminal.buffer, 0);
        expect(colors[0], colorOf('builtin-weekday'));
        expect(colors[4], colorOf('builtin-datetime'));
      } finally {
        highlighter.dispose();
      }
    });

    test('datetime keeps weekday text when weekday is disabled', () async {
      final terminal = Terminal()..resize(80, 2);
      const line = 'Mon 2026-10-30 10:00:00';
      final highlighter = await paint(
        terminal,
        line,
        settings: only({'builtin-datetime'}),
      );
      try {
        expect(highlighter.cached(terminal.buffer, 0)[0], colorOf('builtin-datetime'));
      } finally {
        highlighter.dispose();
      }
    });
  });

  group('shell and permission scanners', () {
    test('prompt, command and path paint on a fallback prompt line', () async {
      final terminal = Terminal()..resize(80, 2);
      const line = r'user@host:~$ echo /tmp/file';
      final highlighter = await paint(
        terminal,
        line,
        settings: only({'builtin-prompt', 'builtin-command', 'builtin-path'}),
      );
      try {
        final colors = highlighter.cached(terminal.buffer, 0);
        expect(colors[line.indexOf(r'$')], colorOf('builtin-prompt'));
        expect(colors[line.indexOf('echo')], colorOf('builtin-command'));
        expect(colors[line.indexOf('/tmp/file')], colorOf('builtin-path'));
      } finally {
        highlighter.dispose();
      }
    });

    test('standalone permission tokens paint per character', () async {
      final terminal = Terminal()..resize(40, 2);
      const line = '-rw-r--r--';
      final highlighter = await paint(
        terminal,
        line,
        settings: only({
          'builtin-permissions',
          'builtin-perm-read',
          'builtin-perm-write',
          'builtin-operator',
        }),
      );
      try {
        final colors = highlighter.cached(terminal.buffer, 0);
        expect(colors[0], colorOf('builtin-operator'));
        expect(colors[1], colorOf('builtin-perm-read'));
        expect(colors[2], colorOf('builtin-perm-write'));
      } finally {
        highlighter.dispose();
      }
    });
  });
}
