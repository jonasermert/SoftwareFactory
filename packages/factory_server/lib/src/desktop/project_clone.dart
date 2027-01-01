part of '../../factory_server.dart';

const _install = ['pub', 'get', '--no-example'];
const _installLocked = [..._install, '--enforce-lockfile'];

/// Settings for one `git clone`. They travel in the environment, so the access
/// token appears neither in the process list nor in the new repository.
Map<String, String> cloneEnvironment(
  Map<String, String> source, {
  String? authorization,
  Map<String, String> config = const {},
}) {
  final settings = {
    // Drop helpers from the system configuration. Only this token may apply.
    'credential.helper': '',
    'http.followRedirects': 'false',
    'http.lowSpeedLimit': '1000',
    'http.lowSpeedTime': '60',
    'protocol.allow': 'never',
    'protocol.https.allow': 'always',
    'core.longpaths': 'true',
    if (authorization != null)
      'http.https://github.com/.extraHeader': 'Authorization: $authorization',
    ...config,
  };
  return {
    ...checkoutEnvironment(source),
    'LC_ALL': 'C',
    'GIT_TERMINAL_PROMPT': '0',
    'GIT_CONFIG_GLOBAL': '/dev/null',
    'GIT_LFS_SKIP_SMUDGE': '1',
    'GIT_CONFIG_COUNT': '${settings.length}',
    for (final (i, entry) in settings.entries.indexed) ...{
      'GIT_CONFIG_KEY_$i': entry.key,
      'GIT_CONFIG_VALUE_$i': entry.value,
    },
  };
}

/// Git's own output can contain addresses, so callers only see a code.
String cloneProblem(String output) {
  final text = output.toLowerCase();
  if (text.contains('no space left')) return 'space';
  if (text.contains('permission denied') || text.contains('could not create'))
    return 'write';
  if ([
    'not found',
    'could not read username',
    'authentication failed',
    'error: 401',
    'error: 403',
    'error: 404',
    'error: 301',
    'unable to update url base from redirection',
  ].any(text.contains))
    return 'access';
  if ([
    'could not resolve',
    'failed to connect',
    'timed out',
    'too slow',
  ].any(text.contains))
    return 'network';
  return 'clone';
}

Future<void> _gitClone(
  String repository,
  Directory target,
  Map<String, String> environment,
  Cancellation stop,
  void Function(int percent) progress,
) async {
  final git =
      _tool(Platform.isWindows ? 'git.exe' : 'git') ??
      (throw const CheckFailure('git'));
  var tail = '';
  final int code;
  try {
    // Git starts helpers that outlive it. This also stops all of them.
    code =
        await LocalProcesses(
          (text, {required isError}) {
            tail += text;
            if (tail.length > 8192) tail = tail.substring(tail.length - 8192);
            final match = RegExp(r'Receiving objects:\s+(\d+)%')
                .allMatches(tail);
            if (match.isNotEmpty) progress(int.parse(match.last[1]!));
          },
          environment: environment,
          inherit: false,
        ).run(
          Command('.', [
            git,
            'clone',
            '--progress',
            '--no-recurse-submodules',
            // Without a template there are no preinstalled hooks to run.
            '--template=',
            '--origin=origin',
            '--',
            'https://github.com/$repository.git',
            target.path,
          ]),
          target.parent,
          const Duration(minutes: 30),
          stop,
        );
  } on Cancelled {
    throw const CheckFailure('cancelled');
  } on TimeoutException {
    throw const CheckFailure('network');
  }
  if (code != 0) throw CheckFailure(cloneProblem(tail));
}

/// Git helpers may still hold a file for a moment after they were stopped.
Future<void> _discard(Directory dir) async {
  for (var attempt = 0; dir.existsSync(); attempt++) {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      if (attempt == 4) throw const CheckFailure('leftover');
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
}

extension ProjectClone on DesktopCheckouts {
  /// The new folder gets its final name only after it was recognized. A failed
  /// or cancelled clone leaves nothing behind.
  Future<void> _clone(
    String key,
    Directory parent,
    int sid,
    Cancellation stop,
    Future<void> Function() authorize,
  ) async {
    Directory? partial;
    try {
      final repository = app.board.projects[key]!['repository'] as String;
      final name = repository.split('/').last;
      final target = Directory(p.join(parent.path, name));
      partial = Directory(p.join(parent.path, '.$name.${_identifier()}'));
      await _gitClone(
        repository,
        partial,
        cloneEnvironment(
          Platform.environment,
          authorization: app.signIn?.gitAuthorization(sid),
          config: cloneConfig,
        ),
        stop,
        (percent) => _progress?['percent'] = percent,
      );
      await DesktopCheckouts._identify(app.board.projects, partial, key);
      await authorize();
      if (stop.cancelled) throw const CheckFailure('cancelled');
      _ensure(_vacant(target.path), 'exists');
      final before = app.storedLinks();
      _ensure(!before.containsKey(key), 'linked');
      partial.renameSync(target.path);
      partial = target;
      _save(before, {...before, key: target.path});
      partial = null;
      await _installPackages(key, target, stop);
    } catch (error) {
      _failure = switch (error) {
        CheckFailure(:final code) => code,
        Denied() => 'login',
        FileSystemException() => 'write',
        _ => 'clone',
      };
    } finally {
      try {
        if (partial != null) await _discard(partial);
      } on CheckFailure catch (error) {
        _failure = error.code;
      }
      _progress = null;
    }
    if (_closed) return;
    _cancel = false;
    await _scan(app.storedLinks(), null);
  }

  /// Checks run with --no-pub and need the packages. This follows the same
  /// permission as every other Flutter command.
  Future<void> _installPackages(
    String key,
    Directory root,
    Cancellation stop,
  ) async {
    if (!app.checks.enabled || app.flutterMissing) return;
    _progress = {'key': key, 'step': 'packages'};
    var code = 1;
    try {
      final folder = packageRoot(root, app.board.projects[key]!);
      final locked = File(p.join(folder.path, 'pubspec.lock')).existsSync();
      code = await app.checks._execute(
        folder,
        locked ? _installLocked : _install,
        stop,
        (_, {required isError}) {},
      );
    } catch (_) {
      // The project stays connected. The dashboard explains the next step.
    }
    if (code != 0) _failure = 'packages';
  }
}

bool _vacant(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false) ==
    FileSystemEntityType.notFound;
