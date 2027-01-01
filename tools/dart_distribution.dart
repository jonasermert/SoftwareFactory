import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'containers/container_inputs.dart';
import 'web/web_manifest.dart';
import 'windows/windows_archive.dart';
import 'windows/windows_probe.dart' show checkWindow;
import 'windows/windows_resources.dart';

const dashboard = 'apps/factory_dashboard';
const windows = 'apps/factory_windows';
const server = 'packages/factory_server';
final build = Directory('.factory/dart-windows').absolute;

Future<void> run(
  String tool,
  List<String> args, {
  String? cwd,
  Map<String, String>? env,
  Duration? timeout,
}) async {
  final child = await Process.start(
    tool,
    args,
    workingDirectory: cwd,
    environment: env,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = timeout == null
      ? await child.exitCode
      : await child.exitCode.timeout(
          timeout,
          onTimeout: () {
            child.kill();
            throw ProcessException(tool, args, 'Timed out');
          },
        );
  if (code != 0) throw ProcessException(tool, args, 'Build step failed', code);
}

void copyTree(String source, String target) {
  final dest = Directory(target)..createSync(recursive: true);
  for (final entry in Directory(source).listSync(followLinks: false)) {
    final next = p.join(dest.path, p.basename(entry.path));
    if (entry is Directory) {
      copyTree(entry.path, next);
    } else if (entry is File) {
      entry.copySync(next);
    } else {
      throw FileSystemException('Unexpected link in distribution', entry.path);
    }
  }
}

Future<void> verifyDesktop(Directory stage) async {
  final temp = await Directory.systemTemp.createTemp('factory-smoke');
  final engine = p.join(stage.path, 'engine');
  try {
    final process = await Process.start(
      p.join(
        engine,
        'bin',
        Platform.isWindows ? 'factory_server.exe' : 'factory_server',
      ),
      ['desktop'],
      environment: {
        'FACTORY_ROOT': engine,
        'FACTORY_LOCAL_SIGN_IN': '1',
        'FACTORY_STATE': temp.path,
      },
    );
    final output = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .toList();
    final errors = process.stderr.drain<void>();
    try {
      process.stdin.writeln(jsonEncode({'path': 'snapshot', 'body': ''}));
      for (final request in [
        ('updates', {'action': 'version'}),
        ('setup', {'name': 'admin', 'password': 'disposable profile test'}),
        ('updates', {'action': 'version'}),
      ]) {
        process.stdin.writeln(
          jsonEncode({'path': request.$1, 'body': jsonEncode(request.$2)}),
        );
      }
      await process.stdin.close();
      final code = await process.exitCode.timeout(const Duration(seconds: 45));
      await errors;
      final rows = (await output).map(jsonDecode).toList();
      if (code != 0 ||
          rows.length != 4 ||
          rows[0]['status'] != 401 ||
          rows[0]['body']['error'] != 'setup' ||
          rows[1]['status'] != 401 ||
          rows[2]['status'] != 200 ||
          rows[3]['status'] != 200 ||
          rows[3]['body']['status'] != 'idle' ||
          rows[3]['body']['installed'] !=
              RegExp(r'^version: (\S+)', multiLine: true)
                  .firstMatch(
                    File('apps/factory_windows/pubspec.yaml')
                        .readAsStringSync(),
                  )!
                  .group(1)!
                  .split('+')
                  .first)
        throw StateError('Invalid desktop handshake or packaged version');
    } finally {
      process.kill();
      await process.exitCode;
    }
  } finally {
    await temp.delete(recursive: true);
  }
}

// Only label clean checkouts. Local experiments must never count as a
// verified build of HEAD in the acceptance dashboard.
Future<String> sourceRevision() async {
  try {
    final status = await Process.run('git', [
      'status',
      '--porcelain',
      '--untracked-files=normal',
    ]);
    if (status.exitCode != 0 || status.stdout.toString().isNotEmpty) return '';
    final result = await Process.run('git', [
      'rev-parse',
      '--verify',
      'HEAD^{commit}',
    ]);
    final sha = result.stdout.toString().trim();
    if (result.exitCode == 0 && RegExp(r'^[0-9a-f]{40}$').hasMatch(sha))
      return sha;
  } on ProcessException {
    return '';
  }
  return '';
}

/// Both native installers consume the dashboard as a dependency. A web-style
/// family name silently falls back to a system font in the Windows runner.
void checkWindowsFonts(Directory assets) {
  const prefix = 'packages/factory_dashboard';
  const base = '$prefix/assets/fonts';
  File asset(String name) => File(p.joinAll([assets.path, ...name.split('/')]));
  final manifest =
      jsonDecode(asset('FontManifest.json').readAsStringSync()) as List;
  for (final family in ['Geist', 'GeistMono']) {
    final path = '$base/$family.ttf';
    if (!manifest.any(
          (entry) =>
              entry['family'] == '$prefix/$family' &&
              (entry['fonts'] as List).any((font) => font['asset'] == path),
        ) ||
        !asset(path).existsSync() ||
        asset(path).lengthSync() == 0) {
      throw StateError('Missing Windows font $family');
    }
  }
  final license = asset('$base/OFL.txt');
  if (!license.existsSync() || license.readAsStringSync().trim().isEmpty) {
    throw StateError('Missing Windows font license');
  }
}

String windowsResources() {
  final png = File('$dashboard/web/favicon.png').readAsBytesSync();
  final icon = File('$windows/windows/runner/resources/app_icon.ico');
  icon.parent.createSync(recursive: true);
  final size = ByteData(8)
    ..setUint32(0, png.length, Endian.little)
    ..setUint32(4, 22, Endian.little);
  icon.writeAsBytesSync([
    0,
    0,
    1,
    0,
    1,
    0,
    128,
    128,
    0,
    0,
    1,
    0,
    32,
    0,
    ...size.buffer.asUint8List(),
    ...png,
  ]);
  final version = RegExp(
    r'^version: (\d+\.\d+\.\d+-rc\.\d+)\s*$',
    multiLine: true,
  ).firstMatch(File('$windows/pubspec.yaml').readAsStringSync())?.group(1);
  if (version == null)
    throw const FormatException('Expected Windows release candidate');
  return version;
}

/// Stage the production engine layout in an empty destination. Reused by
/// the local protocol check without building an installer or desktop UI.
Future<void> stageDesktopEngine(
  Directory bundle,
  Directory stage,
  String revision,
) async {
  if (FileSystemEntity.typeSync(
        p.join(stage.path, 'engine'),
        followLinks: false,
      ) !=
      FileSystemEntityType.notFound) {
    throw StateError('Engine destination must be empty');
  }
  final engine = Directory(p.join(stage.path, 'engine'));
  copyTree(bundle.path, engine.path);
  copyWindowsResources(Directory.current, engine);
  await File(p.join(engine.path, 'factory-commit.txt')).writeAsString(revision);
}

Future<void> packageWindows({
  bool installer = true,
  bool testWindow = true,
}) async {
  if (!Platform.isWindows)
    throw UnsupportedError('Build on native Windows x64');
  final revision = await sourceRevision();
  build.createSync(recursive: true);
  final version = windowsResources();
  final work = build.createTempSync('build-');
  try {
    final stage = Directory(p.join(work.path, 'payload'));
    await run(Platform.resolvedExecutable, [
      'build',
      'cli',
      '-o',
      p.join(work.path, 'server'),
    ], cwd: server);
    await run('flutter.bat', [
      'build',
      'windows',
      '--release',
      '--no-pub',
    ], cwd: windows);
    copyTree('$windows/build/windows/x64/runner/Release', stage.path);
    checkWindowsFonts(Directory(p.join(stage.path, 'data', 'flutter_assets')));
    await stageDesktopEngine(
      Directory(p.join(work.path, 'server', 'bundle')),
      stage,
      revision,
    );
    for (final name in ['LICENSE', 'THIRD_PARTY_NOTICES.md']) {
      File(name == 'LICENSE' ? name : 'docs/$name')
          .copySync(p.join(stage.path, name));
    }
    File('docs/architecture/pure-dart-progress.md')
        .copySync(p.join(stage.path, 'README.md'));
    await verifyDesktop(stage);
    if (testWindow) await checkWindow(stage);
    final zip = p.join(work.path, 'SoftwareFactory-Dart-Windows-x64.zip');
    await run('tar.exe', ['-a', '-cf', zip, '-C', stage.path, '.']);
    await verifyWindowsArchive(File(zip), revision);
    if (installer) {
      final compiler = p.join(
        Platform.environment['ProgramFiles(x86)']!,
        'Inno Setup 6',
        'ISCC.exe',
      );
      await run(compiler, [
        '/DDartTrial',
        '/DFactoryVersion=$version',
        '/DPayload=${stage.path}',
        '/O${work.path}',
        'scripts/windows.iss',
      ]);
    }
    final artifacts = [
      File(zip),
      if (installer)
        File(p.join(work.path, 'SoftwareFactory-Dart-Setup-x64.exe')),
    ];
    final checksums = StringBuffer();
    for (final file in artifacts) {
      final name = p.basename(file.path);
      if (file.lengthSync() == 0) throw StateError('Empty distribution file');
      checksums.writeln('${await sha256.bind(file.openRead()).first}  $name');
    }
    if (revision.isNotEmpty && revision != await sourceRevision()) {
      throw StateError('Checkout changed during Windows build');
    }
    final target = installer
        ? build
        : (Directory(p.join(build.path, 'portable'))..createSync());
    for (final file in artifacts) {
      await file.rename(p.join(target.path, p.basename(file.path)));
    }
    await File(p.join(target.path, 'SHA256SUMS.txt'))
        .writeAsString(checksums.toString());
  } finally {
    await work.delete(recursive: true);
  }
}

Future<String> prepareContainer(String arch) async {
  if (!Platform.isLinux || !['amd64', 'arm64'].contains(arch))
    throw UnsupportedError('Linux amd64 or arm64 required');
  final revision = await sourceRevision();
  final target = arch == 'amd64' ? 'x64' : 'arm64';
  final output = Directory('.factory/server-$arch').absolute;
  final manifest = await buildWithWebManifest(
    Directory('$dashboard/build/dart-web'),
    revision,
    File('VERSION'),
    () => run(Platform.resolvedExecutable, [
      'build',
      'cli',
      '--target-arch=$target',
      '-o',
      output.path,
    ], cwd: server),
  );
  final checksums = await preparedChecksums(
    Directory.current,
    Directory(p.join(output.path, 'bundle', 'lib')),
    arch,
    revision,
    manifest,
  );
  if (revision.isNotEmpty && revision != await sourceRevision()) {
    throw StateError('Checkout changed during build');
  }
  await File(p.join(output.path, 'web-version.json')).writeAsString(manifest);
  await File(p.join(output.path, 'factory-commit.txt')).writeAsString(revision);
  await File(p.join(output.path, 'inputs-$arch.sha256'))
      .writeAsString(checksums);
  return manifest;
}

Future<String> container(String arch) async {
  final manifest = await prepareContainer(arch);
  final revision = File('.factory/server-$arch/factory-commit.txt')
      .readAsStringSync()
      .trim();
  await run('docker', [
    'buildx',
    'build',
    '--load',
    '--platform',
    'linux/$arch',
    '-t',
    'factory-migration:$arch',
    '--label',
    'org.opencontainers.image.source=https://github.com/jonasermert/softwarefactory',
    if (revision.isNotEmpty) ...[
      '--label',
      'org.opencontainers.image.revision=$revision',
    ],
    '-f',
    'infrastructure/Dockerfile.dart',
    '.',
  ]);
  return manifest;
}

Future<void> main(List<String> args) async {
  if (!File('config/projects.yaml').existsSync())
    throw StateError('Run at repository root');
  switch (args) {
    case ['windows']:
      await packageWindows();
    case ['windows', '--portable'] ||
        ['windows', '--portable', '--test-window']:
      await packageWindows(installer: false, testWindow: args.length == 3);
    case ['prepare-container', final arch]:
      await prepareContainer(arch);
    case ['container', final arch]:
      await container(arch);
    default:
      throw const FormatException(
        'windows [--portable [--test-window]] | [prepare-container | container] amd64 | arm64',
      );
  }
}
