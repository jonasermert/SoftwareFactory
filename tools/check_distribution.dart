import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:path/path.dart' as p;

import 'container_acceptance.dart' show checkArmTransfer;
import 'dart_distribution.dart' show build, verifyDesktop, run;

import 'desktop_recovery.dart' show verifyDesktopRecovery;
import 'windows_acceptance.dart' show measureInstall, installedDisplayVersion;
import 'windows_probe.dart' show verifyEngine;

Future<void> checkWindows({bool trial = true}) async {
  final env = Platform.environment;
  if (!Platform.isWindows ||
      env['FACTORY_CI_ENVIRONMENT'] != 'github-hosted' ||
      env['GITHUB_ACTIONS'] != 'true') {
    throw StateError('Requires a fresh hosted Windows runner');
  }
  final link = File(
    p.join(
      env['APPDATA']!,
      'Microsoft',
      'Windows',
      'Start Menu',
      'Programs',
      trial ? 'Software Factory Dart Trial.lnk' : 'Software Factory.lnk',
    ),
  );
  if (installedDisplayVersion(trial) != null || link.existsSync()) {
    throw StateError(
      'Existing installation or unable to check Windows registry',
    );
  }
  final temp = Directory.systemTemp.createTempSync('installer-');
  final app = Directory(p.join(temp.path, 'Software Factory'));
  final exe = File(p.join(app.path, 'SoftwareFactory.exe'));
  final setup = trial
      ? p.join(build.path, 'SoftwareFactory-Dart-Setup-x64.exe')
      : p.absolute(
          '.factory',
          'windows-build',
          'SoftwareFactory-Setup-x64.exe',
        );
  final engine = File(
    trial
        ? p.join(app.path, 'engine', 'bin', 'factory_server.exe')
        : p.join(app.path, 'engine', 'FactoryEngine.exe'),
  );
  const flags = ['/VERYSILENT', '/NORESTART', '/SUPPRESSMSGBOXES', '/SP-'];
  try {
    Future<void> install() async {
      await run(setup, [
        ...flags,
        '/DIR=${app.path}',
      ], timeout: const Duration(minutes: 3));
      if (!exe.existsSync() || !link.existsSync())
        throw StateError('Installation incomplete');
      if (trial) await verifyDesktop(app);
    }

    Future<void> uninstall() async {
      final remover = File(p.join(app.path, 'unins000.exe'));
      await run(remover.path, flags, timeout: const Duration(minutes: 2));
      // The uninstaller deletes itself shortly after it exits. Installing
      // earlier would leave the new installation without its uninstaller.
      final deadline = Stopwatch()..start();
      while (remover.existsSync()) {
        if (deadline.elapsed > const Duration(seconds: 30))
          throw StateError('Uninstaller was not removed');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      if (exe.existsSync() ||
          link.existsSync() ||
          installedDisplayVersion(trial) != null)
        throw StateError('Uninstall incomplete');
    }

    await measureInstall(engine, install, trial: trial, mode: 'vm');
    if (trial) {
      await verifyDesktopRecovery(
        engine,
        root: engine.parent.parent,
        reinstall: () async {
          await uninstall();
          await install();
        },
      );
    }
    await verifyEngine(
      engine,
      trial: trial,
      reinstall: install,
      uninstall: uninstall,
    );
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<void> checkContainer(String arch) async {
  if (!['amd64', 'arm64'].contains(arch)) throw ArgumentError.value(arch);
  final name = 'factory-test-$pid';
  const address = '127.0.0.1:8765';
  await run('docker', [
    'run',
    '--detach',
    '--name',
    name,
    '--platform',
    'linux/$arch',
    '--read-only',
    '--cap-drop',
    'ALL',
    '--security-opt',
    'no-new-privileges:true',
    '--tmpfs',
    '/data:uid=10001,gid=10001,mode=700',
    '--env',
    'FACTORY_LOCAL_SIGN_IN=1',
    '-p',
    '$address:8765',
    'factory-migration:$arch',
  ]);
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..findProxy = (_) => 'DIRECT';
  try {
    Future<void> check(String path, int status, {bool reject = false}) async {
      final req = await client.getUrl(Uri.http(address, path));
      req.followRedirects = false;
      if (reject) req.headers.set('Host', 'example.invalid');
      final res = await req.close().timeout(const Duration(seconds: 10));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != status ||
          (status == 200 && body.isEmpty) ||
          (path == '/api/health' &&
              !reject &&
              jsonDecode(body)['status'] != 'ok')) {
        throw StateError('$path expected $status received ${res.statusCode}');
      }
    }

    for (var i = 0; ; i++) {
      try {
        await check('/api/health', 200);
        break;
      } on IOException {
        if (i >= 30) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    await run('docker', ['exec', name, '/app/bin/factory_server', 'health']);
    await check('/', 200);
    await check('/status', 200);
    await check('/flutter_bootstrap.js', 200);
    await check('/main.dart.js', 200);
    await check('/factory.js', 404);
    await check('/api/status', 200);
    await check('/api/snapshot', 401);
    await check('/api/health', 403, reject: true);
  } catch (_) {
    final log = await Process.run('docker', ['logs', name]);
    stderr.write(log.stdout);
    stderr.write(log.stderr);
    rethrow;
  } finally {
    client.close(force: true);
    // Keep an exited container long enough to diagnose startup errors.
    await run('docker', ['rm', '--force', name]);
  }
}

Future<void> main(List<String> args) async {
  switch (args) {
    case ['windows-compatibility']:
      await checkWindows(trial: false);
    case ['windows']:
      await checkWindows();
    case ['container', final arch]:
      await checkContainer(arch);
    case ['restart-arm64', final manifest]:
      await checkArmTransfer(
        await File(manifest).readAsString(),
        environment: Platform.environment,
        host: ffi.Abi.current(),
      );
    default:
      throw const FormatException(
        'windows | windows-compatibility | container amd64 | container arm64 | restart-arm64 MANIFEST',
      );
  }
}
