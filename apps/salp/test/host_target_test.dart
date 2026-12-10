import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/host_target.dart';

void main() {
  test('accepts the explicit target forms from the home field', () {
    expect(HostTarget.parse('example.com')?.address, 'example.com');
    expect(HostTarget.parse('example.com:2222')?.port, 2222);
    final user = HostTarget.parse('deploy@example.com:2200')!;
    expect(user.username, 'deploy');
    expect(user.address, 'example.com');
    expect(user.port, 2200);
    expect(HostTarget.parse('[2001:db8::1]')?.address, '2001:db8::1');
    final v6 = HostTarget.parse('deploy@[2001:db8::1]:2222')!;
    expect(v6.username, 'deploy');
    expect(v6.address, '2001:db8::1');
    expect(v6.port, 2222);
    expect(HostTarget.parse('2001:db8::1')?.port, 22);
    expect(HostTarget.parse('127.0.0.1:8022')?.port, 8022);
  });

  test('omitting the user leaves it empty for the editor to require', () {
    expect(HostTarget.parse('example.com')?.username, '');
  });

  test('accepts SSH command targets without executing shell syntax', () {
    for (final input in [
      'ssh -p 2222 deploy@example.com',
      'ssh deploy@example.com -p 2222',
    ]) {
      final target = HostTarget.parse(input);
      expect(target?.address, 'example.com', reason: input);
      expect(target?.username, 'deploy');
      expect(target?.port, 2222);
    }
    expect(
      HostTarget.parse('ssh deploy@[2001:db8::1]')?.address,
      '2001:db8::1',
    );
    expect(HostTarget.parse('ssh example.com')?.username, '');
    expect(HostTarget.parse('ssh example.com')?.port, 22);
  });

  test(
    'rejects SSH commands with options, remote commands or shell operators',
    () {
      for (final input in [
        'ssh',
        'ssh -p',
        'ssh -p 0 host',
        'ssh -p 65536 host',
        'ssh -p 22 -p 23 host',
        'ssh -p 22 host:23',
        'ssh -i key host',
        'ssh -o ProxyCommand=foo host',
        'ssh host whoami',
        'ssh host;whoami',
        'ssh \$(whoami)',
        'ssh host\nwhoami',
        'ssh -host',
        'ssh user@host | cat',
      ]) {
        expect(HostTarget.parse(input), isNull, reason: input);
      }
    },
  );

  test('rejects ambiguous, unsafe or unsupported text', () {
    for (final text in [
      '',
      '   ',
      'ssh://example.com',
      'example.com/path',
      'example.com?x=1',
      'example.com#frag',
      'user:pass@example.com',
      'a@b@example.com',
      'example.com:0',
      'example.com:70000',
      'example.com:',
      '[2001:db8::1]:0',
      'bad host',
      'user name@example.com',
      '@example.com',
      'example.com@',
    ]) {
      expect(HostTarget.parse(text), isNull, reason: text);
    }
  });
}
