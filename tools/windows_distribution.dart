import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'dart_distribution.dart'
    show
        checkWindowsFonts,
        copyTree,
        run,
        sourceRevision,
        windows,
        windowsResources;
import 'windows_probe.dart';
import 'windows_stage.dart' show stageWindows;
import 'windows_release.dart' as release;

Future<String> digest(File file) async {
  if (file.lengthSync() == 0) throw StateError('Empty distribution file');
  return (await sha256.bind(file.openRead()).first).toString();
}

// Compatibility build only. The trial uses dart_distribution.dart and never
// runs a Python tool or writes to this installation's output directory.
Future<void> package({
  required bool installer,
  required bool testWindow,
}) async {
  final revision = await sourceRevision();
  final root = Directory.current.path;
  final work = Directory('.factory/windows-build').absolute
    ..createSync(recursive: true);
  final version = windowsResources();
  final tmp = work.createTempSync('stage-');
  try {
    final commit = File(p.join(tmp.path, 'factory-commit.txt'))
      ..writeAsStringSync('$revision\n');
    final venv = p.join(work.path, 'venv');
    final python = p.join(venv, 'Scripts', 'python.exe');
    if (!File(python).existsSync()) await run('python', ['-m', 'venv', venv]);
    await run(python, [
      '-m',
      'pip',
      'install',
      '-r',
      'requirements-dev.txt',
      'pyinstaller>=6.16,<7',
      'pywin32>=308',
    ]);
    await run(python, [
      '-m',
      'PyInstaller',
      '--noconfirm',
      '--clean',
      '--onedir',
      '--console',
      '--collect-submodules',
      'scripts.extensions',
      '--hidden-import',
      'win32job',
      '--hidden-import',
      'win32cred',
      '--name',
      'FactoryEngine',
      '--python-option',
      'X utf8',
      '--paths',
      root,
      '--distpath',
      p.join(tmp.path, 'dist'),
      '--specpath',
      tmp.path,
      '--workpath',
      p.join(tmp.path, 'temp'),
      '--add-data',
      '${commit.path}:.',
      for (final item in ['config', 'factory', 'campaigns']) ...[
        '--add-data',
        '${p.join(root, item)}:$item',
      ],
      '--add-data',
      '${p.absolute(windows, 'pubspec.yaml')}:apps/factory_windows',
      'scripts/desktop.py',
    ]);
    final engine = p.join(tmp.path, 'dist', 'FactoryEngine');
    await verifyEngine(File(p.join(engine, 'FactoryEngine.exe')));
    await run('flutter.bat', ['pub', 'get'], cwd: windows);
    await run(Platform.resolvedExecutable, ['analyze', 'lib'], cwd: windows);
    await run('flutter.bat', [
      'build',
      'windows',
      '--release',
      '--no-pub',
      '--dart-define=FACTORY_DART_ENGINE=false',
    ], cwd: windows);
    final stage = Directory(p.join(tmp.path, 'portable'));
    copyTree('$windows/build/windows/x64/runner/Release', stage.path);
    checkWindowsFonts(Directory(p.join(stage.path, 'data', 'flutter_assets')));
    if (Directory(p.join(stage.path, 'engine')).existsSync()) {
      throw StateError('Unexpected engine in Flutter output');
    }
    copyTree(engine, p.join(stage.path, 'engine'));
    for (final name in ['LICENSE', 'THIRD_PARTY_NOTICES.md']) {
      File(name).copySync(p.join(stage.path, name));
    }
    File('docs/windows.md').copySync(p.join(stage.path, 'README.md'));
    final previews = Directory(p.join(stage.path, 'previews'))..createSync();
    for (final file in Directory(
      'docs/previews',
    ).listSync(followLinks: false).whereType<File>()) {
      final name = p.basename(file.path);
      if (name.startsWith('windows-') && name.endsWith('.png'))
        file.copySync(p.join(previews.path, name));
    }
    if (!File(p.join(stage.path, 'SoftwareFactory.exe')).existsSync() ||
        previews.listSync().isEmpty) {
      throw StateError('Incomplete desktop package');
    }
    if (testWindow) await checkWindow(stage);
    final zip = File(p.join(tmp.path, release.portable));
    await run('tar.exe', ['-a', '-cf', zip.path, '-C', stage.path, '.']);
    if (installer) {
      final payload = tmp.createTempSync('payload-');
      await run('tar.exe', ['-xf', zip.path, '-C', payload.path]);
      for (final entry in [
        'SoftwareFactory.exe',
        'engine/FactoryEngine.exe',
        'flutter_windows.dll',
        'data/app.so',
        'data/icudtl.dat',
      ]) {
        if (File(p.join(payload.path, entry)).lengthSync() == 0)
          throw StateError('Missing $entry');
      }
      final compiler = File(
        p.join(
          Platform.environment['ProgramFiles(x86)']!,
          'Inno Setup 6',
          'ISCC.exe',
        ),
      );
      await run(compiler.existsSync() ? compiler.path : 'ISCC.exe', [
        '/DFactoryVersion=$version',
        '/DPayload=${payload.path}',
        '/O${tmp.path}',
        'scripts/windows.iss',
      ]);
    }
    final files = [
      if (installer) File(p.join(tmp.path, release.installer)),
      zip,
    ];
    final hashes = StringBuffer();
    for (final file in files) {
      hashes.writeln('${await digest(file)}  ${p.basename(file.path)}');
    }
    final checksums = File(p.join(work.path, release.sums));
    if (checksums.existsSync()) checksums.deleteSync();
    for (final file in files) {
      await file.rename(p.join(work.path, p.basename(file.path)));
    }
    if (installer) checksums.writeAsStringSync(hashes.toString());
    stdout.write(hashes);
  } finally {
    await tmp.delete(recursive: true);
  }
}

Future<void> publish() async {
  await run('gh', ['auth', 'status', '--hostname', 'github.com']);
  final tmp = await Directory.systemTemp.createTemp('factory-rc-');
  try {
    await run('gh', [
      'repo',
      'clone',
      release.repository,
      tmp.path,
      '--',
      '--depth',
      '1',
      '--branch',
      'main',
    ]);
    final head = await Process.run('git', [
      '-C',
      tmp.path,
      'rev-parse',
      'HEAD',
    ]);
    if (head.exitCode != 0) throw StateError('Missing commit');
    final sha = head.stdout.toString().trim();
    release.validateSource(tmp.path, sha);
    // Always invoke main's packaging entry point, including during transition.
    await run('pwsh.exe', [
      '-NoProfile',
      '-File',
      p.join(tmp.path, 'scripts', 'package-windows.ps1'),
    ], cwd: tmp.path);
    final native = Directory(p.join(tmp.path, '.factory', 'dart-windows'));
    final dir = p.join(native.path, 'release');
    await stageWindows(native, Directory(dir), sha);
    await run('gh', await release.publication(tmp.path, sha, dir, digest));
  } finally {
    await tmp.delete(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  if (!Platform.isWindows) throw UnsupportedError('Native Windows required');
  Directory.current = File.fromUri(Platform.script).parent.parent;
  switch (args.map((a) => a.toLowerCase()).toList()) {
    case ['build'] || ['build', '-testwindow']:
      await package(installer: false, testWindow: args.length == 2);
    case ['package']:
      await package(installer: true, testWindow: true);
    case ['publish']:
      await publish();
    default:
      throw const FormatException('build [-TestWindow] | package | publish');
  }
}
