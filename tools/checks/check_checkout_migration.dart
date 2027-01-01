import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:factory_core/factory_core.dart' show checkoutEnvironment;

/// Run from a trusted SoftwareFactory checkout with two Flutter SDK roots.
/// All edits, commits, registration data and test files stay in a private clone.
Future<void> main(List<String> args) async {
  if (args.length != 2)
    throw const FormatException('FLUTTER_ROOT_A FLUTTER_ROOT_B');
  final sdks = [
    for (final path in args) Directory(path).resolveSymbolicLinksSync(),
  ];
  final temp = await Directory.systemTemp.createTemp('checkout-pilot-');
  final clone = Directory(p.join(temp.path, 'repository'));
  String path(String name) => p.join(clone.path, name);
  Future<String> checked(
    String tool,
    List<String> args, {
    Directory? cwd,
    Map<String, String>? env,
    bool mustFail = false,
  }) async {
    final result = await Process.run(
      tool,
      args,
      workingDirectory: (cwd ?? clone).path,
      includeParentEnvironment: false,
      environment: {...checkoutEnvironment(Platform.environment), ...?env},
    );
    if ((result.exitCode == 0) == mustFail) {
      throw StateError(
        'Unexpected exit ${result.exitCode} in ${p.basename(tool)} ${args.first}',
      );
    }
    return result.stdout.toString().trim();
  }

  Future<String> git(List<String> args) => checked('git', args);
  Future<String> commit(String subject) async {
    await git([
      '-c',
      'user.name=Checkout migration fixture',
      '-c',
      'user.email=fixture@example.invalid',
      'commit',
      '-am',
      subject,
    ]);
    return git(['rev-parse', 'HEAD']);
  }

  void rename(String file, int count) {
    final source = File(path(file));
    final text = source.readAsStringSync();
    if ('identifyDartCheckout('.allMatches(text).length != count)
      throw StateError('Review $file call sites');
    source.writeAsStringSync(
      text.replaceAll('identifyDartCheckout(', 'inspectRegisteredDartProject('),
    );
  }

  try {
    final base = await checked('git', [
      'rev-parse',
      'HEAD',
    ], cwd: Directory.current);
    await checked('git', [
      'clone',
      '--shared',
      '--no-checkout',
      '--',
      Directory.current.absolute.path,
      clone.path,
    ], cwd: temp);
    await git([
      'remote',
      'set-url',
      'origin',
      'https://github.com/jonasermert/SoftwareFactory.git',
    ]);
    await git(['checkout', '--detach', base]);
    for (final member in ['factory_cli', 'factory_server']) {
      if (!File(path('packages/$member/pubspec.yaml'))
          .readAsStringSync()
          .contains('\n  factory_core:')) {
        throw StateError('Missing actual dependency in $member');
      }
    }
    const cli = 'packages/factory_cli/lib/operator.dart';
    const retrieval = 'packages/factory_server/lib/src/knowledge/retrieval.dart';
    const campaign = 'packages/factory_server/lib/src/board/campaign.dart';
    final versions = <String>{};
    for (final sdk in sdks) {
      final dart = p.join(
        sdk,
        'bin',
        'cache',
        'dart-sdk',
        'bin',
        Platform.isWindows ? 'dart.exe' : 'dart',
      );
      final flutter = p.join(
        sdk,
        'bin',
        Platform.isWindows ? 'flutter.bat' : 'flutter',
      );
      final env = {
        'PATH':
            '${p.join(sdk, "bin")}${Platform.isWindows ? ";" : ":"}${Platform.environment["PATH"]}',
        'FLUTTER_ROOT': sdk,
        'FACTORY_ROOT': clone.path,
        'FACTORY_LOCAL_SIGN_IN': '1',
        'FACTORY_STATE': p.join(temp.path, 'profile'),
      };
      final version = File(p.join(sdk, 'bin', 'cache', 'dart-sdk', 'version'))
          .readAsStringSync()
          .trim();
      if (!versions.add(version))
        throw StateError('Need two different SDK versions');
      final cached = Directory('.dart_tool/hooks_runner/shared/sqlite3/build');
      if (cached.existsSync()) {
        for (final sub
            in cached.listSync(followLinks: false).whereType<Directory>()) {
          if (!p.basename(sub.path).startsWith('download-')) continue;
          final file = File(p.join(sub.path, 'libsqlite3.so'));
          if (file.existsSync()) {
            final dest = File(path(file.path));
            await dest.parent.create(recursive: true);
            await file.copy(dest.path);
          }
        }
      }
      await checked(flutter, [
        'pub',
        'get',
        '--offline',
        '--enforce-lockfile',
      ], env: env);
      Future<void> check(
        String step,
        String revision, {
        bool broken = false,
      }) async {
        final log = await checked(
          dart,
          ['analyze', '--format=machine', cli, retrieval, campaign],
          env: env,
          mustFail: broken,
        );
        final errors = log
            .split('\n')
            .where((l) => l.startsWith('ERROR|'))
            .toList();
        if (broken) {
          if (errors.length != 4 ||
              errors.any((l) => !l.contains('identifyDartCheckout')) ||
              errors.where((l) => l.contains('operator.dart')).length != 2 ||
              !errors.any((l) => l.contains('campaign.dart')) ||
              !errors.any((l) => l.contains('retrieval.dart'))) {
            throw StateError('Unexpected diagnostics for $step');
          }
          print(
            '$version $step $revision 4 expected errors across both consumers',
          );
          return;
        }
        final cliResult = jsonDecode(
          await checked(dart, [
            'packages/factory_cli/bin/factory.dart',
            'analyze',
            'softwarefactory',
            clone.path,
          ], env: env),
        );
        if (cliResult['head'] != revision || (cliResult['tests'] as int) < 1)
          throw StateError('Wrong CLI revision or count');
        final summary = await checked(
          dart,
          ['test', '-r', 'expanded', 'test/knowledge/retrieval_test.dart'],
          env: env,
          cwd: Directory(path('packages/factory_server')),
        );
        if (!summary.endsWith('All tests passed!'))
          throw StateError('Retrieval tests missing');
        print(
          '$version $step $revision CLI ${cliResult["tests"]} files, Shelf ${summary.split("\n").last}',
        );
      }

      await check('baseline', base);
      rename('packages/factory_core/lib/src/checkout.dart', 1);
      final provider = await commit(
        'test: rename the checkout inspection entry point',
      );
      await check('provider', provider, broken: true);
      rename(cli, 2);
      rename(campaign, 1);
      rename(retrieval, 1);
      final candidate = await commit('test: adapt CLI and Shelf call sites');
      await check('candidate', candidate);
      await git(['checkout', '--detach', base]);
      await git(['diff', '--exit-code', base, '--']);
      await check('rollback', base);
    }
  } finally {
    await temp.delete(recursive: true);
  }
}
