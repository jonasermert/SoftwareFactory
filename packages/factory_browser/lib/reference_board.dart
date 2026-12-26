import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Only used to compare against the pre-migration backend. The test owns the
/// server. Never attach a test account to an existing listener.
int referencePort(String? value) {
  if (value == null || value.isEmpty) return 18765;
  final port = int.tryParse(value, radix: 10);
  if (port == null || port < 1024 || port > 65535)
    throw const FormatException('Invalid WEB_TEST_PORT');
  return port;
}

Future<T> withReferenceBoard<T>(
  Directory root,
  Future<T> Function(int) exercise, {
  Directory? scratch,
}) async {
  final port = referencePort(Platform.environment['WEB_TEST_PORT']);
  final child = await Process.start(
    Platform.isWindows ? 'python' : 'python3',
    ['-m', 'apps.web.tests.server', '--pipe'],
    workingDirectory: root.path,
    includeParentEnvironment: false,
    environment: {
      for (final entry in Platform.environment.entries)
        if (!RegExp(
          r'^(FACTORY_|GIT_)',
          caseSensitive: false,
        ).hasMatch(entry.key))
          entry.key: entry.value,
      if (scratch != null)
        for (final key in ['TMPDIR', 'TMP', 'TEMP']) key: scratch.absolute.path,
      'WEB_TEST_PORT': '$port',
      'GIT_CONFIG_NOSYSTEM': '1',
      'GIT_CONFIG_GLOBAL': Platform.isWindows ? 'NUL' : '/dev/null',
    },
  );
  final errors = child.stderr.drain<void>();
  final ready = Completer<void>();
  final output = child.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(
        (line) {
          if (ready.isCompleted) return;
          if (line == 'ready $port') {
            ready.complete();
          } else {
            ready.completeError(StateError('Unexpected fixture output'));
          }
        },
        onDone: () {
          if (!ready.isCompleted)
            ready.completeError(StateError('Reference board unavailable'));
        },
        onError: (Object error) {
          if (!ready.isCompleted) ready.completeError(error);
        },
      );
  try {
    await ready.future.timeout(const Duration(seconds: 30));
    return await exercise(port);
  } finally {
    try {
      await child.stdin.close();
      final code = await child.exitCode.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          child.kill(ProcessSignal.sigkill);
          throw StateError('Reference board shutdown timed out');
        },
      );
      if (code != 0) throw StateError('Reference board exited with code $code');
    } finally {
      await output.cancel();
      await errors;
    }
  }
}
