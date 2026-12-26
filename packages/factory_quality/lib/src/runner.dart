part of '../factory_quality.dart';

class QualityEngine {
  QualityEngine(
    this.projects,
    this.policy,
    this.executor, {
    this.python = 'python3',
  });
  final Map<String, Json> projects;
  final FactoryPolicy policy;
  final Executor executor;
  final String python;

  Future<Json> check(
    Directory checkout, {
    String? project,
    String member = '.',
    bool run = false,
    bool preview = false,
    List<String> suites = const [],
    String? device,
    int? minimum,
    bool repair = false,
    bool? dartFactory,
    bool offline = false,
    Cancellation? cancellation,
    Duration? timeout,
  }) async {
    dartFactory ??=
        project != null && projects[project]?['type'] == 'warp-factory';
    final root = Directory(checkout.resolveSymbolicLinksSync());
    final Json profile, identity;
    if (project == null) {
      profile = localProfile(root, member);
      identity = {
        ...inspectCheckout(root, profile),
        'local': true,
        'head': null,
      };
      if (run) {
        final gitRoot = await checkoutGit(root, [
          'rev-parse',
          '--show-toplevel',
        ]);
        if (!p.equals(Directory(gitRoot).resolveSymbolicLinksSync(), root.path))
          throw const FormatException('Checkout root required');
        identity['head'] = await checkoutGit(root, ['rev-parse', 'HEAD']);
      }
    } else {
      if (member != '.')
        throw const FormatException(
          'Registered projects use their stored package folder',
        );
      profile =
          projects[project] ??
          (throw const FormatException('Project is not registered'));
      identity = await identifyCheckout(
        root,
        profile,
        dartFactory: dartFactory,
      );
    }
    final package = packageRoot(root, profile);
    final folder = profile['directory'] as String? ?? '.';
    final kind = profile['type'] as String;
    if ((suites.isNotEmpty ||
            minimum != null ||
            (device?.isNotEmpty ?? false)) &&
        !kind.startsWith('flutter-')) {
      throw const FormatException(
        'Advanced Flutter control tests require a Flutter target',
      );
    }
    if (minimum != null && (minimum < 0 || minimum > 100))
      throw const FormatException('Coverage boundary outside 0 until 100');
    if (repair && (!run || kind == 'warp-factory'))
      throw const FormatException(
        'Format repair requires --run and a Dart or Flutter project',
      );
    final commands = profilePlan(
      profile,
      preview: preview,
      suites: selectTests(package, suites, device),
      python: python,
      offline: offline,
      dartFactory: dartFactory,
    );
    final steps = commands
        .map<Json>((cmd) => <String, dynamic>{...cmd.toJson()})
        .toList();
    final repairs = <Json>[];
    final report = <String, dynamic>{
      ...identity,
      'project': project ?? profile['name'],
      'status': 'planned',
      if (dartFactory) 'factoryEngine': 'dart',
      if (offline) 'offline': true,
      'steps': steps,
      'minimum': minimum,
      'repairs': repairs,
    };
    if (!run) return report;
    if ((await checkoutGit(root, [
      'status',
      '--porcelain',
      '--untracked-files=normal',
    ])).isNotEmpty) {
      throw const FormatException(
        'Use a clean checkout for a reproducible run',
      );
    }
    final signal = cancellation ?? Cancellation();
    final clock = Stopwatch()..start();
    final limit = timeout ?? Duration(minutes: policy.timeoutMinutes);
    Duration remaining() {
      if (signal.cancelled) throw const Cancelled();
      if (clock.elapsed >= limit) throw TimeoutException('deadline');
      return limit - clock.elapsed;
    }

    List<int>? measured;
    for (final (index, command) in commands.indexed) {
      final step = steps[index], start = clock.elapsed;
      try {
        final directory = Directory(
          p.normalize(p.join(root.path, command.cwd)),
        );
        if (!directory.existsSync() ||
            !p.equals(directory.resolveSymbolicLinksSync(), directory.path) ||
            !(p.equals(package.path, directory.path) ||
                p.isWithin(package.path, directory.path))) {
          throw const FormatException('Invalid test list');
        }
        remaining();
        final collect = command.argv.contains('--coverage');
        final previous = collect ? _stamp(_coverageFile(package)) : null;
        var code = await executor(command, directory, remaining(), signal);
        if (code == 1 &&
            repair &&
            const ListEquality<String>().equals(command.argv, formatCheck)) {
          step['initial_exit'] = code;
          code = await _repair(
            package,
            command,
            executor,
            remaining,
            policy.maxRepairAttempts,
            repairs,
            signal,
          );
        }
        if (collect && code == 0) {
          final file = _coverageFile(package);
          if (!file.existsSync() || _stamp(file) == previous)
            throw const FormatException('No new LCOV report for this run');
          measured = file.readAsBytesSync();
          final summary = coverageSummary(utf8.decode(measured), minimum ?? 0);
          report['coverage'] = summary;
          if (summary['passed'] != true) {
            step.addAll({
              'status': 'failed',
              'exit_code': 0,
              'reason': 'Coverage below minimum',
            });
            return report..addAll({
              'status': 'failed',
              'diagnosis': 'coverage',
              'advice': 'Complete and re-check missing test cases.',
            });
          }
        }
        step.addAll({
          'exit_code': code,
          'status': code == 0 ? 'passed' : 'failed',
        });
      } on TimeoutException {
        step['status'] = 'timeout';
      } on Cancelled {
        step['status'] = 'cancelled';
      } on Exception catch (error) {
        step.addAll({
          'status': 'blocked',
          'reason': error is FormatException ? error.message : error.toString(),
        });
      } finally {
        step['seconds'] = reportSeconds(
          (clock.elapsed - start).inMicroseconds / 1e6,
        );
      }
      if (step['status'] != 'passed') {
        final (diagnosis, advice) = diagnose(command.argv, step['status']);
        if (measured != null && !_matches(package, measured))
          report.remove('coverage');
        return report..addAll({
          'status': step['status'],
          'diagnosis': diagnosis,
          'advice': advice,
        });
      }
    }
    final changed = await _names(root, ['diff', '--name-only', '-z', 'HEAD']);
    String relative(String name) =>
        p.posix.normalize(p.posix.join(folder, name));
    final allowed = repairs.isEmpty
        ? <String>{}
        : (repairs.first['files'] as List<String>).map(relative).toSet();
    final untracked = await _names(root, [
      'ls-files',
      '--others',
      '--exclude-standard',
      '-z',
    ]);
    Json blocked(String reason) =>
        report..addAll({'status': 'blocked', 'reason': reason});
    if (measured != null) {
      if (!_matches(package, measured)) {
        report.remove('coverage');
        return blocked(
          'LCOV report after measurement modified or not readable',
        );
      }
      untracked.remove(relative('coverage/lcov.info'));
    }
    if ((await _names(root, [
      'diff',
      '--cached',
      '--name-only',
      '-z',
      'HEAD',
    ])).isNotEmpty)
      return blocked('Git index changed during the test');
    if (untracked.isNotEmpty)
      return blocked('New unversioned files in the checkout');
    if (await checkoutGit(root, ['rev-parse', 'HEAD']) != identity['head'] ||
        changed.difference(allowed).isNotEmpty) {
      return blocked('HEAD or versioned files have been modified');
    }
    if (changed.isNotEmpty)
      return report..addAll({
        'status': 'repaired',
        'changed': changed.toList()..sort(),
        'reason': 'Check local diff, commit and re-test the new stand',
      });
    report['status'] = 'passed';
    if (dartFactory) requireDartSelfCheck(report, project!, identity, profile);
    return report;
  }
}
