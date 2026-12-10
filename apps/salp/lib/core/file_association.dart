import 'dart:async';
import 'dart:io';

/// Device-local application configuration. Arguments are separate values, never
/// a shell command; the file path is appended unless an argument is {file}.
class FileAssociation {
  FileAssociation({
    required String extension,
    required String executable,
    List<String> arguments = const [],
  }) : extension = normalizeExtension(extension),
       executable = executable.trim(),
       arguments = List.unmodifiable(arguments) {
    if (this.executable.isEmpty ||
        this.executable.length > 4096 ||
        this.executable.contains(RegExp(r'[\x00\r\n]')) ||
        arguments.length > 64 ||
        arguments.any((arg) => arg.length > 4096 || arg.contains('\x00'))) {
      throw const FormatException('Invalid application or arguments');
    }
  }

  final String extension;
  final String executable;
  final List<String> arguments;

  static String normalizeExtension(String value) {
    final text = value.trim().toLowerCase();
    final extension = text.startsWith('.') ? text : '.$text';
    if (extension.length > 65 ||
        !RegExp(r'^\.[a-z0-9_-]+(?:\.[a-z0-9_-]+)*$').hasMatch(extension)) {
      throw const FormatException('Invalid extension');
    }
    return extension;
  }

  static FileAssociation? match(Iterable<FileAssociation> rules, String path) {
    final name = path.split(RegExp(r'[/\\]')).last.toLowerCase();
    FileAssociation? found;
    for (final rule in rules) {
      if (name.length > rule.extension.length &&
          name.endsWith(rule.extension) &&
          (found == null || rule.extension.length > found.extension.length)) {
        found = rule;
      }
    }
    return found;
  }

  Map<String, dynamic> toJson() => {
    'extension': extension,
    'executable': executable,
    'arguments': arguments,
  };

  static FileAssociation? restore(Object? value) {
    if (value is! Map ||
        value['extension'] is! String ||
        value['executable'] is! String) {
      return null;
    }
    try {
      final arguments = value['arguments'] ?? <String>[];
      if (arguments is! List || arguments.any((arg) => arg is! String)) {
        return null;
      }
      return FileAssociation(
        extension: value['extension'] as String,
        executable: value['executable'] as String,
        arguments: arguments.cast<String>(),
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> open(String path, {void Function()? authorize}) async {
    authorize?.call();
    if (await FileSystemEntity.type(path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException('Not a regular file', path);
    }
    authorize?.call();
    final values = [
      for (final argument in arguments) argument == '{file}' ? path : argument,
      if (!arguments.contains('{file}')) path,
    ];
    final process = await Process.start(executable, values, runInShell: false);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    await process.stdin.close();
    // Editors may live for hours. Catch immediate launcher failures without
    // keeping the file browser busy until the editor window closes.
    final code = await process.exitCode.timeout(
      const Duration(seconds: 1),
      onTimeout: () => 0,
    );
    if (code != 0) {
      throw ProcessException(executable, values, 'Application exited', code);
    }
  }
}
