// Report seven independent checks without publishing any images.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:args/args.dart';
import 'package:factory_browser/compatibility.dart';
import 'package:factory_browser/dart_contracts.dart'
    show runFlutterContracts, withFlutterBoard;
import 'package:factory_browser/reference_board.dart';
import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart'
    show acceptanceSummary, writeWebAcceptance;
import 'package:path/path.dart' as p;

import 'host.dart';
import 'web_manifest.dart';
import 'web_smoke.dart' show WebProbe;
import 'reference_browsers.dart' show playwrightVersion;

typedef Outcome = ({String status, String reason});
typedef Revision = ({String? sha, bool clean});
typedef Execute = Future<String> Function(
  List<String> args,
  Directory cwd,
  int seconds,
);

final class _Exit implements Exception {
  const _Exit(this.code);
  final int code;
}

Future<String> _execute(List<String> args, Directory cwd, int seconds) async {
  final text = StringBuffer();
  final result = await LocalProcesses((line, {required isError}) {
    if (!isError && text.length < 8192) text.write(line);
  }).run(Command('.', args), cwd, Duration(seconds: seconds), Cancellation());
  if (result != 0) throw _Exit(result);
  return text.toString().trim();
}

const _archs = ['amd64', 'arm64'];

class WebAcceptance {
  WebAcceptance(this.root, {this.command = _execute, this.reference = false});
  final bool reference;
  bool get native => false;
  final Directory root;
  final Execute command;
  Directory get web => Directory(p.join(root.path, 'apps', 'web'));

  Future<Revision> revision() async {
    try {
      if (FileSystemEntity.typeSync(
            p.join(root.path, '.git'),
            followLinks: false,
          ) ==
          FileSystemEntityType.notFound) {
        return (sha: null, clean: false);
      }
      final sha = await command(['git', 'rev-parse', 'HEAD'], root, 5);
      if (!RegExp(r'^[a-f0-9]{40}$').hasMatch(sha))
        return (sha: null, clean: false);
      final changes = await command(
        ['git', 'status', '--porcelain', '--untracked-files=normal'],
        root,
        5,
      );
      return (sha: sha, clean: changes.isEmpty);
    } catch (_) {
      return (sha: null, clean: false);
    }
  }

  Future<String?> _version(List<String> args) async {
    try {
      final text = (await command(args, root, 15)).split('\n').last.trim();
      return RegExp(
            r'^[\p{L}\p{N}_.+,:() /-]{1,160}$',
            unicode: true,
          ).hasMatch(text)
          ? text
          : null;
    } catch (_) {
      return null;
    }
  }

  String get _npm => Platform.isWindows ? 'npm.cmd' : 'npm';
  Future<Map<String, String?>> versions() async {
    final python = await _version([
      Platform.isWindows ? 'python' : 'python3',
      '--version',
    ]);
    return {
      'python': python?.replaceFirst(RegExp('^Python '), ''),
      'git': await _version(['git', '--version']),
      'node': await _version(['node', '--version']),
      'npm': await _version([_npm, '--version']),
      'playwright': await playwrightVersion(),
      'docker': await _version([
        'docker',
        'version',
        '--format',
        '{{.Server.Version}}',
      ]),
      'buildx': await _version(['docker', 'buildx', 'version']),
    };
  }

  Future<Outcome> build() async {
    await command([_npm, 'run', 'build'], web, 300);
    return (status: 'passed', reason: 'TypeScript and Vite');
  }

  Future<Outcome> http() {
    final serve = reference
        ? withReferenceBoard<Outcome>
        : withCompatibilityBoard<Outcome>;
    return serve(root, (port) async {
      final client = WebProbe(port);
      try {
        await client.smoke(flutter: false).timeout(const Duration(seconds: 45));
      } finally {
        client.close();
      }
      return (status: 'passed', reason: 'Web files, status and access checked');
    });
  }

  Future<Outcome> browser(String name) =>
      runContracts(root, name, reference: reference);

  /// The v1 schema covers the reference image. Keep the two platform-specific
  /// trials independent and use only randomly named, disposable local images.
  Future<Outcome> container(String arch, String? sha) async {
    if (!_archs.contains(arch)) throw const FormatException();
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final name = 'factory-acceptance-$id', target = 'linux/$arch';
    Future<String> docker(List<String> args, int seconds) =>
        command(['docker', ...args], root, seconds);
    try {
      await docker([
        'buildx',
        'build',
        '--platform',
        target,
        '--load',
        '--build-arg',
        'FACTORY_BUILD_SHA=${sha ?? ""}',
        '-f',
        'infrastructure/Dockerfile',
        '-t',
        name,
        '.',
      ], 1500);
      await docker([
        'run',
        '-d',
        '--name',
        name,
        '--platform',
        target,
        '--read-only',
        '--cap-drop',
        'ALL',
        '--security-opt',
        'no-new-privileges:true',
        '--tmpfs',
        '/data:uid=10001,gid=10001',
        name,
      ], 300);
      for (var attempt = 0; ; attempt++) {
        try {
          await docker(['exec', name, 'python', '-m', 'scripts.web_smoke'], 45);
          break;
        } on _Exit {
          if (attempt == 20) rethrow;
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
      return (
        status: 'passed',
        reason: '$target · Pass the HTTP test in the container',
      );
    } finally {
      for (final cleanup in [
        ['rm', '-f', name],
        ['image', 'rm', name],
      ]) {
        try {
          await docker(cleanup, 30);
        } catch (_) {
          stderr.writeln('Check Docker cleanup for $name');
        }
      }
    }
  }

  Future<Map<String, dynamic>> run({
    bool skipBrowsers = false,
    bool skipDocker = false,
  }) async {
    final start = await revision(), tools = await versions();
    final checks = <String, dynamic>{};
    Future<void> record(
      String name,
      Future<Outcome> Function() task, {
      List<String> needs = const [],
      String? skip,
    }) async {
      final watch = Stopwatch()..start();
      final missing = needs.where((name) => tools[name] == null).toList();
      Outcome result;
      try {
        if (skip != null) {
          result = (status: 'skipped', reason: skip);
        } else if (missing.isNotEmpty) {
          result = (
            status: 'missing',
            reason: 'Not available · ${missing.join(", ")}',
          );
        } else {
          result = await task();
        }
      } on ProcessException {
        result = (status: 'missing', reason: 'Programme missing');
      } on TimeoutException {
        result = (status: 'failed', reason: 'Time limit exceeded');
      } on _Exit catch (error) {
        result = (status: 'failed', reason: 'Exit code ${error.code}');
      } catch (error, stack) {
        stderr.writeln('$name failed (${error.runtimeType})');
        stderr.writeln(stack);
        result = (status: 'failed', reason: 'Test or result invalid');
      }
      checks[name] = {
        'status': result.status,
        'reason': result.reason,
        'seconds': (watch.elapsedMilliseconds / 10).round() / 100,
      };
      stdout.writeln('$name ${result.status} · ${result.reason}');
    }

    await record(
      'build',
      build,
      needs: native ? ['dart', 'flutter'] : ['node', 'npm'],
    );
    final blocked = checks['build']['status'] == 'passed'
        ? null
        : 'Web build missing';
    await record('http', http, needs: [if (reference) 'python'], skip: blocked);
    for (final name in browsers) {
      await record(
        name,
        () => browser(name),
        needs: [if (!native) 'node', 'playwright', if (reference) 'python'],
        skip: skipBrowsers ? 'Manual skipping' : blocked,
      );
    }
    for (final arch in _archs) {
      await record(
        arch,
        () => container(arch, start.sha),
        needs: ['docker', 'buildx'],
        skip: skipDocker ? 'Manual skipping' : (native ? blocked : null),
      );
    }
    final report = <String, dynamic>{
      'schema': native
          ? 'softwarefactory.web-acceptance.v2'
          : 'softwarefactory.web-acceptance.v1',
      'commit': start.sha,
      'clean': start.clean && await revision() == start,
      'host': '$hostSystem $hostArchitecture',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'tools': tools,
      'checks': checks,
    };
    acceptanceSummary(report, start.sha);
    return report;
  }
}

class FlutterAcceptance extends WebAcceptance {
  FlutterAcceptance(super.root, {super.command});
  String? _builtManifest;
  Directory get _output => Directory(p.join(web.path, 'build', 'dart-web'));
  File get _stamp => File(p.join(_output.path, 'version.json'));

  // A second clean build can replace ignored output between otherwise valid
  // browser and container runs. Each result must describe the original build.
  Future<void> _verifyBuild([String? revision]) async {
    final manifest = _builtManifest;
    if (manifest == null) throw StateError('Missing Flutter build manifest');
    final metadata = jsonDecode(manifest) as Map;
    if (revision != null && metadata['commit'] != revision) {
      throw StateError('Flutter revision changed');
    }
    final observed = await webManifest(
      _output,
      metadata['commit'],
      File(p.join(root.path, 'VERSION')).readAsStringSync().trim(),
    );
    if (jsonEncode(observed) != manifest ||
        await _stamp.readAsString() != manifest) {
      throw StateError('Flutter build changed during acceptance');
    }
  }

  @override
  bool get native => true;
  @override
  Directory get web =>
      Directory(p.join(root.path, 'apps', 'factory_dashboard'));
  String get flutter => Platform.isWindows ? 'flutter.bat' : 'flutter';

  @override
  Future<Map<String, String?>> versions() async {
    String? sdk;
    try {
      final metadata = jsonDecode(
        await command([flutter, '--version', '--machine'], root, 60),
      );
      final version = metadata['frameworkVersion'];
      if (version is String &&
          RegExp(r'^[0-9][0-9a-zA-Z.+-]{1,79}$').hasMatch(version))
        sdk = version;
    } on Exception {
      // The report records an unavailable SDK and blocks dependent steps.
    }
    return {
      'dart': Platform.version.split(' ').first,
      'flutter': sdk,
      'git': await _version(['git', '--version']),
      'playwright': await playwrightVersion(),
      'docker': await _version([
        'docker',
        'version',
        '--format',
        '{{.Server.Version}}',
      ]),
      'buildx': await _version(['docker', 'buildx', 'version']),
    };
  }

  @override
  Future<Outcome> build() async {
    _builtManifest = null;
    await command(
      [
        flutter,
        'build',
        'web',
        '--release',
        '--no-pub',
        '--no-web-resources-cdn',
        '--output=build/dart-web',
      ],
      web,
      900,
    );
    final metadata = await webManifest(
      _output,
      (await revision()).sha ?? '',
      File(p.join(root.path, 'VERSION')).readAsStringSync().trim(),
    );
    final manifest = jsonEncode(metadata);
    await _stamp.writeAsString(manifest);
    _builtManifest = manifest;
    return (status: 'passed', reason: 'Flutter release with local assets');
  }

  @override
  Future<Outcome> http() => withFlutterBoard(root, (port) async {
    final manifest = _builtManifest;
    if (manifest == null) throw StateError('Missing Flutter build manifest');
    final client = WebProbe(port);
    try {
      await client
          .smoke(flutter: true, expectedManifest: manifest)
          .timeout(const Duration(minutes: 2));
      return (
        status: 'passed',
        reason: 'Shelf, Flutter checksums, public status and denied anonymous access',
      );
    } finally {
      client.close();
    }
  });

  @override
  Future<Outcome> browser(String name) async {
    await _verifyBuild();
    final count = await runFlutterContracts(root, name);
    await _verifyBuild();
    return (
      status: 'passed',
      reason: '$count Flutter contracts with isolated profiles',
    );
  }

  @override
  Future<Outcome> container(String arch, String? sha) async {
    if (!_archs.contains(arch) || sha == null)
      throw const FormatException('Unknown target or revision');
    await _verifyBuild(sha);
    await command(
      [
        Platform.resolvedExecutable,
        'run',
        'tools/container_acceptance.dart',
        arch == 'amd64' ? 'web-amd64' : 'pi-arm64',
        '--mode',
        'emulated',
        '--isolated',
      ],
      root,
      1800,
    );
    await _verifyBuild(sha);
    return (
      status: 'passed',
      reason:
          'linux/$arch Dart image, sign-in and persistence after recreation',
    );
  }
}

Future<void> main(List<String> args) async {
  final root = File.fromUri(Platform.script).parent.parent;
  try {
    final options =
        (ArgParser()
              ..addOption('out')
              ..addFlag('reference', negatable: false)
              ..addFlag('react', negatable: false)
              ..addFlag('skip-docker', negatable: false)
              ..addFlag('skip-browsers', negatable: false))
            .parse(args);
    if (options.rest.isNotEmpty) throw const FormatException();
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(RegExp('[:-]'), '')
        .replaceFirst('T', '-');
    final target = File(
      options.option('out') ??
          p.join(root.path, '.factory', 'acceptance', '$stamp.json'),
    );
    if (FileSystemEntity.typeSync(target.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw const FormatException('Please select a new filename');
    }
    if (options.flag('reference') && options.flag('react'))
      throw const FormatException('Choose one comparison');
    final runner = options.flag('reference') || options.flag('react')
        ? WebAcceptance(root, reference: options.flag('reference'))
        : FlutterAcceptance(root);
    final report = await runner.run(
      skipBrowsers: options.flag('skip-browsers'),
      skipDocker: options.flag('skip-docker'),
    );
    final result = acceptanceSummary(report, report['commit'])['result'];
    await writeWebAcceptance(target, report);
    stdout.writeln('$result · ${target.path}');
    exitCode = switch (result) {
      'passed' => 0,
      'failed' => 1,
      _ => 2,
    };
  } catch (e) {
    stderr.writeln(
      'Check web_acceptance.dart [--reference | --react] [--out NEW_FILE] [--skip-browsers] [--skip-docker] (${e.runtimeType})',
    );
    exitCode = 2;
  }
}
