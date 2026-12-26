import 'dart:io';

/// Accept only the GitHub URL forms supported by the legacy registry.
bool matchesGitOrigin(String url, String expected) {
  final match = RegExp(
    r'(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([^/]+/[^/]+)',
  ).matchAsPrefix(url);
  if (match == null || match.end != url.length) return false;
  var target = match.group(1)!;
  if (target.endsWith('.git')) {
    target = target.substring(0, target.length - 4);
  }
  return target.toLowerCase() == expected.toLowerCase();
}

Future<String> checkoutGit(Directory root, List<String> arguments) async {
  final result = await Process.run('git', ['-C', root.path, ...arguments]);
  if (result.exitCode != 0) {
    throw const FormatException('Git checkout inspection failed');
  }
  return (result.stdout as String).trim();
}

/// Check both fetch and push destinations without contacting the remote.
Future<void> verifyGitOrigin(Directory root, String expected) async {
  final top = await checkoutGit(root, ['rev-parse', '--show-toplevel']);
  if (Directory(top).resolveSymbolicLinksSync() !=
      root.resolveSymbolicLinksSync()) {
    throw const FormatException('Checkout root required');
  }
  for (final push in [false, true]) {
    final output = await checkoutGit(root, [
      'remote',
      'get-url',
      if (push) '--push',
      '--all',
      'origin',
    ]);
    if (output.isEmpty) throw const FormatException('Origin missing');
    for (final url in output.split(RegExp(r'\r?\n'))) {
      if (!matchesGitOrigin(url, expected)) {
        throw const FormatException(
          'Origin does not match the registered destination',
        );
      }
    }
  }
}
