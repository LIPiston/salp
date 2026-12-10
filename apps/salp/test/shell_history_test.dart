import 'package:flutter_test/flutter_test.dart';
import 'package:salp/core/shell_history.dart';

void main() {
  test('imports plain and zsh extended history without executing it', () {
    final commands = ShellHistory.parse('''
echo first
git status
: 1700000000:0;git log --oneline
: 1700000001:0;git status
''');

    expect(commands, ['git status', 'git log --oneline', 'echo first']);
  });

  test('ignores comments, blank lines, oversized and control-bearing rows', () {
    final commands = ShellHistory.parse('''
# not a command

echo safe
bad\u0000command
${'x' * 4097}
''');

    expect(commands, ['echo safe']);
  });

  test(
    'merges newest unique commands and returns bounded prefix suggestions',
    () {
      final history = ShellHistory.merge(
        ['git status', 'git commit -m old'],
        ['git status', 'git commit -m fix', 'grep error app.log'],
      );

      expect(history, [
        'git status',
        'git commit -m fix',
        'grep error app.log',
        'git commit -m old',
      ]);
      expect(ShellHistory.suggest(history, 'git co'), [
        'git commit -m fix',
        'git commit -m old',
      ]);
      expect(ShellHistory.suggest(history, '   '), isEmpty);
    },
  );
}
