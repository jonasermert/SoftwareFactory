import 'dart:convert';
import 'dart:io';

import 'package:factory_core/factory_core.dart';
import 'package:factory_quality/factory_quality.dart';
import 'package:args/args.dart';

const factoryVersion = '2.0.0-rc.14';

const help = '''
Software Factory · local operator
  factory --version | init | doctor [--dart-engine | --reference]
  factory projects list | projects add KEY CHECKOUT | projects remove KEY
  factory analyzer-diff BASE.json HEAD.json
  factory analyze KEY [CHECKOUT]
  factory plan|run|test --local CHECKOUT [--member DIR] [quality options]
  factory plan|run|test softwarefactory [CHECKOUT] [--dart-engine [--offline] | --reference]
  factory plan KEY [CHECKOUT] [quality options]
  factory run KEY [CHECKOUT] [quality options]
  factory test KEY [CHECKOUT] [quality options]
  factory status | logs [--follow] | report [--last 30d]
    Optional filters: --project KEY --status STATE
  factory knowledge index KEY [--compact] [--partitioned]
  factory knowledge status KEY
  factory knowledge find|bundle KEY QUERY [--mode hybrid|literal] [--limit N]
  factory knowledge audit | sync [--write]
  factory knowledge search|context KEY QUERY [--limit N]
  factory release verify DIR [--template FILE | --evidence FILE] [--require-ready]
  factory release prepare KEY [CHECKOUT] --base REF --report FILE [--current X.Y.Z] [--out DIR]
  factory tasks list | add | show | edit | check | comment | archive | restore
  factory tasks add PROJECT TITLE [--depends-on ID ...]
  factory tasks edit ID [--depends-on ID ... | --clear-dependencies] [--revision N]
  factory tasks list [--blocked] [--backlog | --milestone ID]
  factory tasks milestones PROJECT
  factory tasks plan PROJECT GOAL START END [--card ID ...] [--edit ID --token TOKEN]
  factory tasks preview ID [--target ID]
  factory tasks close ID [--target ID] --confirm PREVIEW
  factory matrix FILE
  factory reproduce FILE DIR [--run STEP] [--corrected]
  factory environment DIR
  factory node profile
  factory node pair|heartbeat PROJECT NODE PORT [--slots N]
  factory node claim|run|upload|stopped PROJECT NODE PORT --run ID
  factory nodes FILE
  factory stable [FILE]
  factory proof MANIFEST ARTIFACT COMMIT
  factory order read FILE [--board]
  factory order plan FILE [--board] [--dart-engine | --reference]
  factory package-links EXPORT --project KEY [--project KEY ...]
  factory api-diff CHECKOUT LIBRARY FROM TO
  factory consumer-trial PLAN CONSUMER PROVIDER --trusted
  factory sdk-matrix CHECKOUT SDK SDK --versions MIN REF TARGET --trusted [--preflight] [--parallel] [--web] [--directory DIR]
  factory waiver FILE
  factory profile-transfer BOARD NEW_DIRECTORY [--status DATABASE]
  factory recovery-drill
  factory onboard CHECKOUT REPOSITORY [--key KEY --scope DESCRIPTION --manifest FILE --confirm SHA --trusted-test]
  factory acceptance COMMIT FILE
  factory release-review INPUT --commit SHA
  factory trial PHASE --example | trial PHASE --input FILE
  factory reference plan [--app DIR [--member PATH]] [--plan FILE]
  factory reference sources DIR [--offline]
  factory reference capture --host HOST --app DIR --package DIR --monorepo DIR --windows DIR --sdk DIR --out FILE [--plan FILE] [--baseline FILE]
  factory reference check FILE
  factory lab PHASE [FILE] [--example]
  factory schema-snapshot DATABASE
  factory platform android ROOT | xcarchive ROOT | xcode
  factory platform bundle BUNDLETOOL.jar APP.aab --trusted
  factory platform apk APP.apk APKANALYZER --application-id ID --proofs FILE --trusted
  factory deliver ROOT MANIFEST SIGNATURE KEYRING IDENTITY COMMIT NEW_ZIP
  factory tool-digest FILE VERSION SOURCE
  factory stage-draft bundle|store ROOT PLAN NEW_ZIP
  factory restore-copy SQLITE NEW_DIRECTORY
  factory process-drill
  factory sync-drill
  factory lab-run REPO COMMIT SDK [--target checks|web|wasm|linux|windows|macos|ios|apk] [--package DIR] [--integration DEVICE] [--timeout SECONDS] [--patch FILE ...] --trusted
  factory package-probe ROOT SDK minimum|generate|docs|snippets|dry|example --trusted
  factory feature-kit ROOT TERM [--profile feature|module] [--apply]
  factory feature-patch ROOT TERM ISSUE NEW_DIRECTORY [--edits FILE]
  factory first-run NEW_DIRECTORY [--project KEY]
  factory web-rehearsal BUILD [--base /demo/]
  factory web-pair ROOT NEW_DIRECTORY FLUTTER [--base /demo/] [--profile] --trusted
  factory arb-review FILE
  factory theme-tokens|frame-budgets|semantics-review FILE
  factory component-status FILE
  factory error-groups FILE
  factory github-review-state FILE
  factory integration-waves FILE
  factory worker-scope FILE
  factory device-reservations FILE
  factory flutter-selection FILE
  factory golden-regions FILE
  factory layout-session FILE
  factory library-map FILE
  factory staged-distribution FILE
  factory suite-stability FILE
  factory journey-criteria|journey-parity|route-replay FILE
  factory journey-run PLAN FIXTURE TARGET=ABSOLUTE_EXECUTABLE ...
  factory journey-demo CRITERIA APPROVALS FIXTURE TARGET=ABSOLUTE_EXECUTABLE ...
  factory api-compatibility FILE
  factory generate-dart-client SPEC TRUSTED_JAR NEW_DIR --version VERSION --sha SHA256 [--baseline DIR]
  factory intake ROOT [--compare ROOT] [--patch PATH]
  factory workspace-review ROOT PLAN
  factory worker-bundle ROOT PLAN NEW_DIR --approved SHA256 [--limit BYTES] [--seconds N]
  factory candidate-clones ROOT BASE HEAD... [--test]
  factory golden-patch ROOT NEW_PATCH PNG...
  factory open-diagnostic ROOT REPORT [--editor cursor|code]
  factory toolchain --sdk ORIGIN=ABS_PATH --lock FILE [--cache DIR] [--host-origins FILE] [--build] A B
  factory dev-cycle ROOT [--run FLUTTER_SDK] [--debounce-ms N]
  factory variant-gate ROOT PLAN [--previous PLAN]
  factory variant-build ROOT PLAN ROLE TARGET [--run FLUTTER_SDK]
  factory mutation-check ROOT SOURCE LINE... --sdk FLUTTER_SDK
  factory repeat-flutter ROOT PLAN --sdk FLUTTER_SDK
  factory monorepo-workers ROOT PLAN --sdk FLUTTER_SDK [--workers N]
  factory test-run-history DATABASE RECORD [--minimum N]
  factory offline-journal DATABASE EVENT
  factory profile-drill BACKUP SHA256 [--live BOARD]
  factory sqlite-reader DATABASE PLAN
  factory order-sizes BOARD
  factory git-pages ROOT [--cursor CURSOR] [--limit N]
  factory verify-closeout EXPORT [--register CSV]
  factory phase-queue ISSUES
  factory portfolio-plan SNAPSHOT ROLE PLATFORM
  factory patch-cost FOLDER OBSERVATIONS
  factory automation-costs EXPORT
  factory archive-cache CACHE ENTRY [--allow-host HOST]
  factory apple-evidence resolve ROOT [--scheme NAME]
  factory apple-evidence failures TREE MAPPING
  factory apple-probe ROOT RUNTIME DEVICE [--scheme NAME] [--language CODE] [--region CODE] [--test PATH]
  factory emulator-test ROOT --avd NAME --snapshot NAME --test PATH [--port NUMBER]
  factory android-rehearsal PLAN --avd NAME --trusted [--rounds N] [--port NUMBER]
  factory flutter-host LABEL PACKAGE... --out FILE [--baseline FILE] [--allow-pub-download]
  factory local-test-run PACKAGE OUTPUT [--seconds N] [--cpu-seconds N --memory-mib N]
  factory flutter-container PACKAGE IMAGE@sha256:DIGEST [--cores N] [--memory MIB] [--seconds N] [--run]
  factory template-trial BASE PROJECT NEXT [--interactive] [--test]
  factory template-history record PROJECT BASE
  factory template-history export PROJECT BASE NEXT... --out NEW_DIR [--interactive]
  factory crash-rehearsal symbolize TRACE SYMBOLS MANIFEST BUILD
  factory crash-rehearsal reproduce NEW_DIRECTORY SDK type|index INPUT
  factory soak LOG [--cycles N] [--read] [--mib N] [--ms N]
  factory cli-smoke ABSOLUTE_BINARY
  factory desktop-session observe FILE SHA256 PLAN | compare REPORT...
  factory desktop-bundle linux ROOT EXECUTABLE ENTRY | entitlements PLIST
  factory evidence-handoff SOURCE PLAN NEW_DIR [--cache DIR]
  factory sync-fixture [--port PORT]
  factory api-fixture ROUTES_JSON
  factory package-check ROOT VERSION doc|snippets|generate|publish-preview --trusted
  factory restore-board --profile DIR --file NAME --sha256 HASH [--confirm-restore]
  factory golden PNG COMMIT WIDGET RENDERER FONT
  factory android-sample COMPONENT COMMIT MODE ALIAS SCENARIO --approved-test-device DEVICE [--samples N]
  factory device adb-profile --approved-test-device SERIAL --screen compact|medium|wide
  factory device profile INDEX SCREEN [--authorized]
  factory device run REQUEST CHECKOUT --approved-isolated-test-device DEVICE
  factory sources FILE CHECKOUT
  factory handoff FILE
  factory routing EXPECTED ACTUAL
  factory access init-admin NAME
  factory access rename-admin OLD NEW
  factory access link-github NAME GITHUB_USER
  factory dashboard [--dart-engine | --reference] [--port PORT]
  factory campaign plan|status|refresh|evidence MANIFEST
  factory campaign stage MANIFEST --project KEY --checkout DIR --out NEW_DIR
  factory analytics [--unit day|week|month] [--project KEY] [--format json|csv]
  factory sync [--write]
  factory setup-labels [KEY]
  factory github KEY
  factory review KEY PR_NUMBER
Quality options: --min-coverage N, --suite NAME, --device ID,
                 --package-preview, --repair-format (run/test only).
Use FACTORY_ROOT outside the repository. No remote agent starts or publication.
''';

String get python => Platform.environment['FACTORY_PYTHON'] ?? 'python3';

Directory findRoot({bool localPreview = false}) {
  final override = Platform.environment['FACTORY_ROOT'];
  for (var dir
      in override == null
          ? [Directory.current, File.fromUri(Platform.script).parent]
          : [Directory(override).absolute]) {
    while (true) {
      // A read-only local plan may use an explicitly selected policy directory.
      // Automatic discovery still requires a complete Factory installation.
      if (((localPreview && override != null && override.trim().isNotEmpty) ||
              File('${dir.path}/config/projects.yaml').existsSync()) &&
          File('${dir.path}/config/settings.yaml').existsSync())
        return dir;
      if (dir.parent.path == dir.path || override != null) break;
      dir = dir.parent;
    }
  }
  throw const FormatException(
    'Software Factory folder not found. Run this in the repository or set FACTORY_ROOT to it.',
  );
}

void require(bool valid, String message) {
  if (!valid) throw ArgumentError(message);
}

class Operator {
  late final Directory root = findRoot();
  late final Directory state = Directory(
    Platform.environment['FACTORY_STATE'] ?? '${root.path}/.factory',
  );
  late final File links = File('${state.path}/projects.json');
  late final Directory history = Directory('${state.path}/runs');

  String get now => DateTime.now().toUtc().toIso8601String();
  void printJson(Object data) =>
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));

  Map<String, String> linked() {
    if (!links.existsSync()) return {};
    return Map<String, String>.from(
      jsonDecode(links.readAsStringSync()) as Map,
    );
  }

  Future<Map<String, Map<String, Object?>>> profiles() async {
    return parseProjectRegistry(
      await File('${root.path}/config/projects.yaml').readAsString(),
    );
  }

  Future<int> invoke(
    String executable,
    List<String> args, {
    bool interruptible = false,
  }) async {
    final child = await Process.start(
      executable,
      args,
      workingDirectory: root.path,
      environment: {'FACTORY_STATE': state.absolute.path},
      mode: ProcessStartMode.inheritStdio,
    );
    if (!interruptible) return child.exitCode;
    // A terminal interrupts the whole group. Callers may also signal the
    // operator directly. Keep the parent alive until the loopback port closes.
    final interrupts = ProcessSignal.sigint.watch().listen((_) {
      if (!Platform.isWindows) child.kill(ProcessSignal.sigint);
    });
    try {
      return await child.exitCode;
    } finally {
      await interrupts.cancel();
    }
  }

  // The standalone operator stays compilable. SQLite and Drift share one
  // native assets bundle with the dashboard, or run from the workspace.
  Future<int> engine(String action, List<String> args) {
    final binary = Platform.environment['FACTORY_DART_BINARY'];
    if (binary != null && binary.isNotEmpty) {
      return invoke(File(binary).absolute.path, [
        action,
        ...args,
      ], interruptible: action == 'web-rehearsal');
    }
    return invoke('dart', [
      'run',
      'packages/factory_server/bin/factory_server.dart',
      action,
      ...args,
    ], interruptible: action == 'web-rehearsal');
  }

  Future<int> module(String name, List<String> args) =>
      invoke(python, ['-m', 'scripts.$name', ...args]);

  Future<int> doctor() async {
    var failed = false;
    final result = <String, Object>{
      'root': root.path,
      'dart': Platform.version,
    };
    for (final entry
        in {
          python: [
            '-c',
            'import yaml,sqlite3; sqlite3.connect(":memory:").execute("CREATE VIRTUAL TABLE t USING fts5(x)"); print(yaml.__version__)',
          ],
          'git': ['--version'],
          'flutter': ['--version'],
          'gh': ['--version'],
        }.entries) {
      var ok = false;
      try {
        final process = await Process.run(
          entry.key,
          entry.value,
          workingDirectory: root.path,
        );
        ok = process.exitCode == 0;
      } on ProcessException {
        ok = false;
      }
      result[entry.key] = ok;
      if (!ok && (entry.key == python || entry.key == 'git')) failed = true;
    }
    printJson(result);
    return failed ? 1 : 0;
  }

  Future<int> projects(List<String> args) async {
    final catalog = await profiles();
    final paths = linked();
    if (args.length == 1 && args.first == 'list') {
      printJson({
        for (final key in catalog.keys)
          key: {
            'repository': catalog[key]!['repository'],
            'checkout': paths[key],
          },
      });
      return 0;
    }
    require(
      args.length >= 2,
      'projects add KEY CHECKOUT | projects remove KEY',
    );
    final key = args[1];
    if (args.first == 'add' && args.length == 3) {
      require(catalog.containsKey(key), 'Unknown project');
      final path = Directory(args[2]).resolveSymbolicLinksSync();
      printJson(await identifyDartCheckout(Directory(path), catalog[key]!));
      paths[key] = path;
    } else if (args.first == 'remove' && args.length == 2) {
      require(paths.remove(key) != null, 'No local link');
    } else {
      throw ArgumentError('projects list | add KEY CHECKOUT | remove KEY');
    }
    state.createSync(recursive: true);
    final tmp = File('${links.path}.$pid.tmp');
    tmp.writeAsStringSync(jsonEncode(paths), flush: true);
    tmp.renameSync(links.path);
    return 0;
  }

  Future<int> quality(
    String? key,
    String checkout,
    List<String> options,
    bool execute,
  ) async {
    require(
      !options.any(
        (arg) =>
            ['--r', '--ru', '--run'].contains(arg) || arg.startsWith('--run='),
      ),
      'Zum Starten factory run.',
    );
    final parser =
        ArgParser()
          ..addFlag('dart-engine', negatable: false)
          ..addFlag('offline', negatable: false)
          ..addFlag('reference', negatable: false)
          ..addFlag('repair-format', negatable: false)
          ..addFlag('package-preview', negatable: false)
          ..addOption('device')
          ..addOption('member', defaultsTo: '.')
          ..addOption('min-coverage')
          ..addMultiOption(
            'suite',
            allowed: ['golden', 'accessibility', 'integration'],
            splitCommas: false,
          );
    late ArgResults args;
    int? minimum;
    try {
      args = parser.parse(options);
      if (args.flag('reference') &&
          (args.flag('dart-engine') || args.flag('offline'))) {
        throw const FormatException('Choose one Factory engine');
      }
      if (args.rest.isNotEmpty)
        throw const FormatException('Unexpected quality arguments');
      if (args.option('min-coverage') case final value?)
        minimum = int.parse(value, radix: 10);
    } on FormatException catch (error) {
      stderr.writeln(error.message);
      return 2;
    }
    final cancel = Cancellation();
    final interrupts =
        Platform.isWindows || !execute
            ? null
            : ProcessSignal.sigint.watch().listen((_) => cancel.cancel());
    Json result;
    try {
      final localPreview = key == null && !execute;
      final policyRoot = localPreview ? findRoot(localPreview: true) : root;
      final catalog =
          localPreview
              ? const <String, Map<String, Object?>>{}
              : await profiles();
      final factory = catalog[key]?['type'] == 'warp-factory';
      if (args.flag('reference') && !factory) {
        throw const FormatException(
          'Use --reference alone for a Factory checkout',
        );
      }
      final dartFactory =
          args.flag('dart-engine') || (factory && !args.flag('reference'));
      final engine = QualityEngine(
        catalog,
        FactoryPolicy.parse(
          File('${policyRoot.path}/config/settings.yaml').readAsStringSync(),
        ),
        LocalProcesses(
          (text, {required isError}) => stderr.write(text),
          inherit: !dartFactory,
          environment:
              dartFactory
                  ? {
                    ...checkoutEnvironment(Platform.environment),
                    'FACTORY_DART_SELF_CHECK': '1',
                  }
                  : null,
        ).run,
        python: python,
      );
      result = await engine.check(
        Directory(checkout),
        project: key,
        member: args.option('member')!,
        run: execute,
        offline: args.flag('offline'),
        preview: args.flag('package-preview'),
        repair: args.flag('repair-format'),
        dartFactory: dartFactory,
        suites: args.multiOption('suite'),
        device: args.option('device'),
        minimum: minimum,
        cancellation: cancel,
      );
    } on Exception catch (error) {
      result = {
        'status': 'blocked',
        'reason': error is FormatException ? error.message : error.toString(),
      };
    } finally {
      await interrupts?.cancel();
    }
    printJson(result);
    if (execute && (key != null || result['project'] != null)) {
      history.createSync(recursive: true);
      final file = File(
        '${history.path}/${DateTime.now().microsecondsSinceEpoch}-$pid.json',
      );
      File('${file.path}.tmp').writeAsStringSync(
        jsonEncode({
          ...result,
          'recordedAt': now,
          'project': key ?? result['project'],
        }),
        flush: true,
      );
      File('${file.path}.tmp').renameSync(file.path);
      stderr.writeln('Report: ${file.path}');
    }
    return ['planned', 'passed'].contains(result['status']) ? 0 : 1;
  }

  Future<int> showHistory(String command, List<String> args) async {
    final parser =
        ArgParser()
          ..addOption('project')
          ..addOption('status', allowed: runStates)
          ..addOption('last')
          ..addFlag('follow', negatable: false);
    try {
      final options = parser.parse(args);
      final last = options.option('last'),
          project = options.option('project'),
          status = options.option('status');
      final follow = options.flag('follow');
      if (options.rest.isNotEmpty ||
          (follow && command != 'logs') ||
          (last != null &&
              (command != 'report' ||
                  !RegExp(r'^[1-9][0-9]{0,3}d$').hasMatch(last)))) {
        throw const FormatException(
          'logs [--follow] | status | report [--last 30d]',
        );
      }
      final seen = <String>{};
      do {
        final runs =
            readRuns(history.absolute, seen: seen)
                .where(
                  (r) =>
                      (project == null || r.row['project'] == project) &&
                      (status == null || r.row['status'] == status),
                )
                .toList();
        if (follow) {
          for (final run in runs.reversed) {
            stdout.writeln(jsonEncode({...run.row, 'file': run.path}));
            seen.add(run.path);
          }
          await stdout.flush();
          await Future<void>.delayed(const Duration(seconds: 1));
        } else if (command == 'report') {
          final days =
              last == null ? 30 : int.parse(last.substring(0, last.length - 1));
          final cutoff = DateTime.now().toUtc().subtract(Duration(days: days));
          final counts = <String, int>{};
          for (final run in runs.where((r) => !r.stamp.isBefore(cutoff))) {
            counts.update(run.row['status'], (v) => v + 1, ifAbsent: () => 1);
          }
          printJson({
            'days': days,
            'runs': counts.values.fold(0, (a, b) => a + b),
            'counts': counts,
          });
        } else {
          printJson([
            for (final run in command == 'status' ? runs.take(1) : runs)
              {...run.row, 'file': run.path},
          ]);
        }
      } while (follow);
      return 0;
    } on FormatException catch (error) {
      stderr.writeln(error.message);
      return 2;
    }
  }

  Future<int> dispatch(List<String> input) async {
    if (input.length == 1 && input.single == '--version') {
      stdout.writeln(factoryVersion);
      return 0;
    }
    if (input.isEmpty || ['help', '--help', '-h'].contains(input.first)) {
      stdout.write(help);
      return 0;
    }
    final args = input.toList();
    final command = args.removeAt(0);
    switch (command) {
      case 'init':
        require(args.isEmpty, 'init');
        state.createSync(recursive: true);
        printJson({'state': state.path});
        return 0;
      case 'doctor':
        if (args.isEmpty || args.length == 1 && args.first == '--dart-engine')
          return engine('doctor', []);
        require(
          args.length == 1 && args.first == '--reference',
          'doctor [--dart-engine | --reference]',
        );
        return doctor();
      case 'projects':
        return projects(args);
      case 'logs':
      case 'status':
      case 'report':
        return showHistory(command, args);
      case 'analytics':
        final catalog = (await profiles()).keys.toSet();
        final parser =
            ArgParser()
              ..addOption('unit', allowed: periods, defaultsTo: 'day')
              ..addOption('project', allowed: catalog)
              ..addOption(
                'format',
                allowed: ['json', 'csv'],
                defaultsTo: 'json',
              );
        try {
          final options = parser.parse(args);
          if (options.rest.isNotEmpty)
            throw const FormatException('Unexpected argument');
          final workers =
              Directory('${root.path}/factory/workers')
                  .listSync(followLinks: false)
                  .whereType<Directory>()
                  .where((d) => File('${d.path}/worker.md').existsSync())
                  .map((d) => d.path.split(Platform.pathSeparator).last)
                  .toSet();
          final report = analyzeRuns(
            Directory(
              Platform.environment['FACTORY_RUNS'] ?? history.absolute.path,
            ),
            catalog: catalog,
            workers: workers,
            unit: options.option('unit')!,
            project: options.option('project'),
          );
          if (options.option('format') == 'csv') {
            stdout.write(analyticsCsv(report));
          } else {
            printJson(report);
          }
          return 0;
        } on FormatException catch (error) {
          stderr.writeln(error.message);
          return 2;
        }
      case 'sync':
        require(
          args.isEmpty || args.length == 1 && args.single == '--write',
          'sync [--write]',
        );
        final changed = synchronizeRouting(root, write: args.isNotEmpty);
        stdout.writeln(
          changed.isEmpty
              ? 'Profiles and Warp Files Match.'
              : changed.join('\n'),
        );
        return changed.isNotEmpty && args.isEmpty ? 1 : 0;
      case 'setup-labels':
        require(args.length <= 1, 'setup-labels [KEY]');
        final repo =
            (await profiles())[args.firstOrNull ??
                'softwarefactory']?['repository'];
        require(repo is String, 'Unknown project');
        await setupLabels(repo as String);
        return 0;
      case 'github':
        require(args.length == 1, 'github KEY');
        final projects = await profiles();
        if (!projects.containsKey(args.single)) {
          stderr.writeln('Unknown project');
          return 2;
        }
        final summary = await GitHubView(
          projects,
          args,
          repositoryIds(root),
        ).get(args.single);
        printJson(summary);
        return summary['status'] == 'ok' ? 0 : 1;
      case 'matrix':
        require(args.length == 1, 'matrix FILE');
        return engine('matrix', [File(args.first).absolute.path]);
      case 'reproduce':
        require(
          args.length >= 2,
          'reproduce FILE DIR [--run STEP] [--corrected]',
        );
        return engine('reproduce', [
          File(args[0]).absolute.path,
          Directory(args[1]).absolute.path,
          ...args.skip(2),
        ]);
      case 'environment':
        require(args.length == 1, 'environment DIR');
        return engine('environment', [File(args.first).absolute.path]);
      case 'node':
        return engine('node', args);
      case 'nodes':
        require(args.length == 1, 'nodes FILE');
        return engine('nodes', [File(args.first).absolute.path]);
      case 'stable':
        require(args.length <= 1, 'stable [FILE]');
        return engine('stable', [
          if (args.isNotEmpty) File(args.first).absolute.path,
        ]);
      case 'proof':
        require(args.length == 3, 'proof MANIFEST ARTIFACT COMMIT');
        return engine('proof', [
          File(args[0]).absolute.path,
          File(args[1]).absolute.path,
          args[2],
        ]);
      case 'package-links':
        require(args.length >= 2, 'package-links EXPORT --project KEY');
        return engine(command, [
          File(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'api-diff':
        require(args.length == 4, 'api-diff CHECKOUT LIBRARY FROM TO');
        return engine(command, [
          Directory(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'consumer-trial':
        require(
          args.length == 4 && args.last == '--trusted',
          'consumer-trial PLAN CONSUMER PROVIDER --trusted',
        );
        return engine(command, [
          File(args.first).absolute.path,
          Directory(args[1]).absolute.path,
          Directory(args[2]).absolute.path,
          '--trusted',
        ]);
      case 'sdk-matrix':
        require(
          args.length >= 8 && args.contains('--trusted'),
          'sdk-matrix CHECKOUT SDK SDK --versions MIN REF TARGET --trusted',
        );
        return engine(command, [
          Directory(args[0]).absolute.path,
          File(args[1]).absolute.path,
          File(args[2]).absolute.path,
          ...args.skip(3),
        ]);
      case 'waiver':
        require(args.length == 1, 'waiver FILE');
        return engine(command, [File(args.first).absolute.path]);
      case 'profile-transfer':
        require(
          args.length == 2 || args.length == 4 && args[2] == '--status',
          'profile-transfer BOARD NEW_DIRECTORY [--status DATABASE]',
        );
        return engine(command, [
          File(args[0]).absolute.path,
          Directory(args[1]).absolute.path,
          if (args.length == 4) ...['--status', File(args[3]).absolute.path],
        ]);
      case 'recovery-drill':
        require(args.isEmpty, 'recovery-drill');
        return engine(command, []);
      case 'onboard':
        require(args.length >= 2, 'onboard CHECKOUT REPOSITORY');
        return engine(command, [
          Directory(args[0]).absolute.path,
          ...args.skip(1),
        ]);
      case 'acceptance':
        require(args.length == 2, 'acceptance COMMIT FILE');
        return engine(command, [args.first, File(args.last).absolute.path]);
      case 'release-review':
        require(
          args.length == 3 && args[1] == '--commit',
          'release-review INPUT --commit SHA',
        );
        return engine(command, [
          File(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'trial':
        require(
          args.length == 2 && args.last == '--example' ||
              args.length == 3 && args[1] == '--input',
          'trial PHASE --example | trial PHASE --input FILE',
        );
        return engine(command, [
          args.first,
          args[1],
          if (args.length == 3) File(args.last).absolute.path,
        ]);
      case 'reference':
        require(args.isNotEmpty, 'reference plan|sources|capture|check');
        return engine(command, [Directory.current.absolute.path, ...args]);
      case 'lab':
        final rest = args.where((v) => v != '--example').toList();
        require(
          rest.isNotEmpty && rest.length <= 2 && args.length - rest.length <= 1,
          'lab PHASE [FILE] [--example]',
        );
        return engine(command, [
          rest.first,
          if (rest.length == 2) File(rest.last).absolute.path,
          if (args.contains('--example')) '--example',
        ]);
      case 'schema-snapshot':
        require(args.length == 1, 'schema-snapshot DATABASE');
        return engine(command, [File(args.single).absolute.path]);
      case 'platform':
        if (args.firstOrNull == 'apk') {
          final options = (ArgParser()
                ..addOption('application-id', mandatory: true)
                ..addOption('proofs', mandatory: true)
                ..addFlag('trusted', negatable: false))
              .parse(args.skip(1));
          require(
            options.rest.length == 2 && options.flag('trusted'),
            'platform apk APP.apk APKANALYZER --application-id ID --proofs FILE --trusted',
          );
          return engine(command, [
            'apk',
            File(options.rest.first).absolute.path,
            File(options.rest.last).absolute.path,
            options.option('application-id')!,
            File(options.option('proofs')!).absolute.path,
            '--trusted',
          ]);
        }
        require(
          args.length == 1 && args.first == 'xcode' ||
              args.length == 2 &&
                  ['android', 'xcarchive'].contains(args.first) ||
              args.length == 4 &&
                  args.first == 'bundle' &&
                  args.last == '--trusted',
          'platform android ROOT | xcarchive ROOT | xcode | bundle JAR AAB --trusted',
        );
        return engine(command, [
          args.first,
          for (final file in args.skip(1))
            file == '--trusted' ? file : File(file).absolute.path,
        ]);
      case 'deliver':
        require(
          args.length == 7,
          'deliver ROOT MANIFEST SIGNATURE KEYRING IDENTITY COMMIT NEW_ZIP',
        );
        return engine(command, [
          for (final path in args.take(4)) File(path).absolute.path,
          args[4],
          args[5],
          File(args.last).absolute.path,
        ]);
      case 'tool-digest':
        require(args.length == 3, 'tool-digest FILE VERSION SOURCE');
        return engine(command, [
          File(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'stage-draft':
        require(
          args.length == 4 && ['store', 'bundle'].contains(args.first),
          'stage-draft bundle|store ROOT PLAN NEW_ZIP',
        );
        return engine(command, [
          args.first,
          for (final file in args.skip(1)) File(file).absolute.path,
        ]);
      case 'restore-copy':
        require(args.length == 2, 'restore-copy SQLITE NEW_DIRECTORY');
        return engine(command, [
          File(args.first).absolute.path,
          Directory(args.last).absolute.path,
        ]);
      case 'process-drill':
        require(args.isEmpty, 'process-drill');
        return engine(command, []);
      case 'sync-drill':
        require(args.isEmpty, 'sync-drill');
        return engine(command, []);
      case 'lab-run':
        require(
          args.length >= 4 && args.last == '--trusted',
          'lab-run REPO COMMIT SDK [OPTIONS] --trusted',
        );
        final values = [
          Directory(args[0]).absolute.path,
          args[1],
          File(args[2]).absolute.path,
          ...args.skip(3),
        ];
        for (int i = 3; i < values.length; i++) {
          if (values[i] == '--patch' && i + 1 < values.length) {
            i++;
            values[i] = File(values[i]).absolute.path;
          } else if (values[i].startsWith('--patch=')) {
            values[i] = '--patch=${File(values[i].substring(8)).absolute.path}';
          }
        }
        return engine(command, values);
      case 'package-probe':
        require(
          args.length == 4 && args.last == '--trusted',
          'package-probe ROOT SDK TASK --trusted',
        );
        return engine(command, [
          Directory(args[0]).absolute.path,
          File(args[1]).absolute.path,
          ...args.skip(2),
        ]);
      case 'feature-kit':
        require(
          args.length >= 2,
          'feature-kit ROOT TERM [--profile feature|module] [--apply]',
        );
        return engine(command, [
          Directory(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'feature-patch':
        require(
          args.length == 4 || args.length == 6 && args[4] == '--edits',
          'feature-patch ROOT TERM ISSUE NEW_DIRECTORY [--edits FILE]',
        );
        return engine(command, [
          Directory(args[0]).absolute.path,
          args[1],
          args[2],
          Directory(args[3]).absolute.path,
          if (args.length == 6) ...['--edits', File(args[5]).absolute.path],
        ]);
      case 'first-run':
        require(
          args.length == 1 || args.length == 3 && args[1] == '--project',
          'first-run NEW_DIRECTORY [--project KEY]',
        );
        return engine(command, [
          Directory(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'web-rehearsal':
        if (args.isEmpty) return 64;
        return engine(command, [
          Directory(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'web-pair':
        if (args.length < 4 || args.last != '--trusted') return 64;
        return engine(command, [
          Directory(args[0]).absolute.path,
          Directory(args[1]).absolute.path,
          File(args[2]).absolute.path,
          ...args.skip(3),
        ]);
      case 'analyzer-diff':
        try {
          if (args.length != 2) throw const FormatException();
          Map input(String path) =>
              decodeUniqueJson(File(path).readAsStringSync()) as Map;
          printJson(compareAnalyzer(input(args.first), input(args.last)));
          return 0;
        } catch (_) {
          stderr.writeln(
            'Check analyzer-diff BASE.json HEAD.json and diagnostic ranges.',
          );
          return 2;
        }
      case 'arb-review':
        require(args.length == 1, 'arb-review FILE');
        return engine(command, [File(args.single).absolute.path]);
      case 'journey-demo':
        require(
          args.length >= 4,
          'journey-demo CRITERIA APPROVALS FIXTURE TARGET=ABSOLUTE_EXECUTABLE ...',
        );
        return engine(command, [
          for (final path in args.take(3)) File(path).absolute.path,
          ...args.skip(3),
        ]);
      case 'journey-run':
        require(
          args.length >= 3,
          'journey-run PLAN FIXTURE TARGET=ABSOLUTE_EXECUTABLE ...',
        );
        return engine(command, [
          File(args.first).absolute.path,
          File(args[1]).absolute.path,
          ...args.skip(2),
        ]);
      case 'journey-criteria':
      case 'journey-parity':
      case 'component-status':
      case 'error-groups':
      case 'github-review-state':
      case 'integration-waves':
      case 'worker-scope':
      case 'device-reservations':
      case 'flutter-selection':
      case 'golden-regions':
      case 'layout-session':
      case 'library-map':
      case 'staged-distribution':
      case 'suite-stability':
      case 'route-replay':
      case 'api-compatibility':
      case 'theme-tokens':
      case 'frame-budgets':
      case 'semantics-review':
        require(args.length == 1, '$command FILE');
        return engine(command, [File(args.single).absolute.path]);
      case 'generate-dart-client':
        final options = (ArgParser()
              ..addOption('version', mandatory: true)
              ..addOption('sha', mandatory: true)
              ..addOption('baseline'))
            .parse(args);
        final paths = options.rest;
        require(
          paths.length == 3,
          'generate-dart-client SPEC TRUSTED_JAR NEW_DIR --version VERSION --sha SHA256 [--baseline DIR]',
        );
        return engine(command, [
          File(paths[0]).absolute.path,
          File(paths[1]).absolute.path,
          Directory(paths[2]).absolute.path,
          options.option('version')!,
          options.option('sha')!,
          if (options.option('baseline') case final String base)
            Directory(base).absolute.path,
        ]);
      case 'intake':
        final options = (ArgParser()
              ..addOption('compare')
              ..addOption('patch'))
            .parse(args);
        require(
          options.rest.length == 1,
          'intake ROOT [--compare ROOT] [--patch PATH]',
        );
        return engine(command, [
          Directory(options.rest.single).absolute.path,
          if (options.option('compare') case final String other)
            '--compare=${Directory(other).absolute.path}',
          if (options.option('patch') case final String path) '--patch=$path',
        ]);
      case 'workspace-review':
        require(args.length == 2, 'workspace-review ROOT PLAN');
        return engine(command, [
          Directory(args[0]).absolute.path,
          File(args[1]).absolute.path,
        ]);
      case 'worker-bundle':
        final options = (ArgParser()
              ..addOption('approved', mandatory: true)
              ..addOption('limit', defaultsTo: '16777216')
              ..addOption('seconds', defaultsTo: '60'))
            .parse(args);
        final paths = options.rest;
        require(
          paths.length == 3,
          'worker-bundle ROOT PLAN NEW_DIR --approved SHA256 [--limit BYTES] [--seconds N]',
        );
        return engine(command, [
          Directory(paths[0]).absolute.path,
          File(paths[1]).absolute.path,
          Directory(paths[2]).absolute.path,
          options.option('approved')!,
          options.option('limit')!,
          options.option('seconds')!,
        ]);
      case 'candidate-clones':
        require(
          args.length >= 3,
          'candidate-clones ROOT BASE HEAD... [--test]',
        );
        return engine(command, [
          Directory(args[0]).absolute.path,
          ...args.skip(1),
        ]);
      case 'golden-patch':
      case 'open-diagnostic':
        require(
          args.length >= (command == 'golden-patch' ? 3 : 2),
          '$command ROOT FILE ...',
        );
        return engine(command, [
          Directory(args[0]).absolute.path,
          File(args[1]).absolute.path,
          ...args.skip(2),
        ]);
      case 'toolchain':
        final parsed = (ArgParser()
              ..addMultiOption('sdk', splitCommas: false)
              ..addOption('lock', mandatory: true)
              ..addOption('host-origins')
              ..addOption('cache')
              ..addFlag('build', negatable: false))
            .parse(args);
        require(
          parsed.rest.length == 2 && parsed.multiOption('sdk').isNotEmpty,
          'toolchain --sdk ORIGIN=PATH --lock FILE A B',
        );
        return engine(command, [
          for (final sdk in parsed.multiOption('sdk')) '--sdk=$sdk',
          '--lock=${File(parsed.option('lock')!).absolute.path}',
          if (parsed.option('cache') case final String cache)
            '--cache=${Directory(cache).absolute.path}',
          if (parsed.option('host-origins') case final String origins)
            '--host-origins=${File(origins).absolute.path}',
          if (parsed.flag('build')) '--build',
          for (final project in parsed.rest) Directory(project).absolute.path,
        ]);
      case 'dev-cycle':
        final options = (ArgParser()
              ..addOption('run')
              ..addOption('debounce-ms', defaultsTo: '400'))
            .parse(args);
        require(
          options.rest.length == 1,
          'dev-cycle ROOT [--run FLUTTER_SDK] [--debounce-ms N]',
        );
        return engine(command, [
          Directory(options.rest.single).absolute.path,
          '--debounce-ms=${options.option('debounce-ms')}',
          if (options.option('run') case final String sdk)
            '--run=${Directory(sdk).absolute.path}',
        ]);
      case 'variant-gate':
      case 'variant-build':
        final gate = command == 'variant-gate';
        final key = gate ? 'previous' : 'run';
        final parsed = (ArgParser()..addOption(key)).parse(args);
        final input = parsed.rest;
        require(
          input.length == (gate ? 2 : 4),
          'Check project, variant plan and options.',
        );
        return engine(command, [
          Directory(input[0]).absolute.path,
          File(input[1]).absolute.path,
          ...input.skip(2),
          if (parsed.option(key) case final String value)
            '--$key=${File(value).absolute.path}',
        ]);
      case 'mutation-check':
      case 'repeat-flutter':
      case 'monorepo-workers':
        final mono = command == 'monorepo-workers',
            mutation = command == 'mutation-check';
        final parser = ArgParser()..addOption('sdk', mandatory: true);
        if (mono) parser.addOption('workers', defaultsTo: '2');
        final parsed = parser.parse(args);
        final input = parsed.rest;
        require(
          mutation ? input.length >= 3 : input.length == 2,
          'Check project, SDK and test plan.',
        );
        return engine(command, [
          '--sdk=${Directory(parsed.option('sdk')!).absolute.path}',
          if (mono) '--workers=${parsed.option('workers')}',
          Directory(input[0]).absolute.path,
          if (mutation) ...input.skip(1) else File(input[1]).absolute.path,
        ]);
      case 'offline-journal':
      case 'test-run-history':
        final history = command == 'test-run-history';
        final parser = ArgParser();
        if (history) parser.addOption('minimum', defaultsTo: '3');
        final parsed = parser.parse(args);
        require(parsed.rest.length == 2, 'Check database and record.');
        return engine(command, [
          for (final path in parsed.rest) File(path).absolute.path,
          if (history) '--minimum=${parsed.option('minimum')}',
        ]);
      case 'profile-drill':
        final parsed = (ArgParser()..addOption('live')).parse(args);
        require(
          parsed.rest.length == 2,
          'profile-drill BACKUP SHA256 [--live BOARD]',
        );
        return engine(command, [
          File(parsed.rest.first).absolute.path,
          parsed.rest.last,
          if (parsed.option('live') case final String live)
            '--live=${File(live).absolute.path}',
        ]);
      case 'sqlite-reader':
        require(args.length == 2, 'sqlite-reader DATABASE PLAN');
        return engine(command, [
          for (final path in args) File(path).absolute.path,
        ]);
      case 'order-sizes':
        require(args.length == 1, 'order-sizes BOARD');
        return engine(command, [File(args.single).absolute.path]);
      case 'git-pages':
        final parsed = (ArgParser()
              ..addOption('limit', defaultsTo: '50')
              ..addOption('cursor'))
            .parse(args);
        require(
          parsed.rest.length == 1,
          'git-pages ROOT [--cursor CURSOR] [--limit N]',
        );
        return engine(command, [
          Directory(parsed.rest.single).absolute.path,
          '--limit=${parsed.option('limit')}',
          if (parsed.option('cursor') case final String cursor)
            '--cursor=$cursor',
        ]);
      case 'verify-closeout':
        try {
          final options = (ArgParser()..addOption('register')).parse(args);
          final result = verifyCloseout(
            File(
              options.option('register') ??
                  '${root.path}/docs/closeout/issues.csv',
            ),
            File(options.rest.single),
          );
          printJson(result);
          return [
                'missing',
                'mismatch',
                'extraOpen',
              ].any((key) => (result[key] as List).isNotEmpty)
              ? 1
              : 0;
        } catch (_) {
          stderr.writeln('Check register or GitHub export.');
          return 2;
        }
      case 'phase-queue':
      case 'portfolio-plan':
        require(
          args.length == (command == 'phase-queue' ? 1 : 3),
          'Check issue export or trusted portfolio snapshot, role and platform.',
        );
        return engine(command, [
          File(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'patch-cost':
      case 'automation-costs':
        require(
          args.length == (command == 'patch-cost' ? 2 : 1),
          'Check patch folder or automation costs export.',
        );
        return engine(command, [
          for (final path in args) File(path).absolute.path,
        ]);
      case 'archive-cache':
        final parsed = (ArgParser()
              ..addMultiOption('allow-host', splitCommas: false))
            .parse(args);
        require(
          parsed.rest.length == 2,
          'archive-cache CACHE ENTRY [--allow-host HOST]',
        );
        return engine(command, [
          Directory(parsed.rest.first).absolute.path,
          File(parsed.rest.last).absolute.path,
          for (final host in parsed.multiOption('allow-host'))
            '--allow-host=$host',
        ]);
      case 'apple-evidence':
        if (args.firstOrNull == 'failures') {
          require(args.length == 3, 'apple-evidence failures TREE MAPPING');
          return engine(command, [
            'failures',
            for (final path in args.skip(1)) File(path).absolute.path,
          ]);
        }
        require(
          args.length >= 2 && args.first == 'resolve',
          'apple-evidence resolve ROOT [--scheme NAME]',
        );
        return engine(command, [
          'resolve',
          Directory(args[1]).absolute.path,
          ...args.skip(2),
        ]);
      case 'apple-probe':
      case 'emulator-test':
        require(
          args.isNotEmpty && !args.first.startsWith('-'),
          'Provide the trusted mobile project first.',
        );
        return engine(command, [
          Directory(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'android-rehearsal':
        require(
          args.isNotEmpty && !args.first.startsWith('-'),
          'android-rehearsal PLAN --avd NAME --trusted',
        );
        return engine(command, [
          File(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'flutter-host':
        final options = (ArgParser()
              ..addOption('out', mandatory: true)
              ..addOption('baseline')
              ..addFlag('allow-pub-download', negatable: false))
            .parse(args);
        require(
          options.rest.length >= 2,
          'flutter-host LABEL PACKAGE... --out FILE',
        );
        return engine(command, [
          options.rest.first,
          for (final project in options.rest.skip(1))
            Directory(project).absolute.path,
          '--out',
          File(options.option('out')!).absolute.path,
          if (options.option('baseline') case final String file) ...[
            '--baseline',
            File(file).absolute.path,
          ],
          if (options.flag('allow-pub-download')) '--allow-pub-download',
        ]);
      case 'local-test-run':
        require(
          args.length >= 2 &&
              !args[0].startsWith('-') &&
              !args[1].startsWith('-'),
          'local-test-run PACKAGE OUTPUT',
        );
        return engine(command, [
          Directory(args[0]).absolute.path,
          Directory(args[1]).absolute.path,
          ...args.skip(2),
        ]);
      case 'flutter-container':
        require(
          args.length >= 2 && !args[0].startsWith('-'),
          'flutter-container PACKAGE IMAGE@sha256:DIGEST',
        );
        return engine(command, [
          Directory(args[0]).absolute.path,
          ...args.skip(1),
        ]);
      case 'template-trial':
      case 'template-history':
        final trial = command == 'template-trial';
        final action = trial ? 'trial' : args.firstOrNull;
        require(
          trial || action == 'export' || action == 'record',
          'template-history record|export',
        );
        final parser = ArgParser();
        if (action != 'record') parser.addFlag('interactive', negatable: false);
        if (trial) parser.addFlag('test', negatable: false);
        if (action == 'export') parser.addOption('out', mandatory: true);
        final opts = parser.parse(args.skip(trial ? 0 : 1));
        return engine(command, [
          if (!trial) action!,
          for (final name in opts.rest) Directory(name).absolute.path,
          if (action != 'record' && opts.flag('interactive')) '--interactive',
          if (trial && opts.flag('test')) '--test',
          if (action == 'export') ...[
            '--out',
            Directory(opts.option('out')!).absolute.path,
          ],
        ]);
      case 'crash-rehearsal':
        require(
          args.length == 5 && ['symbolize', 'reproduce'].contains(args.first),
          'crash-rehearsal symbolize|reproduce',
        );
        return engine(command, [
          args.first,
          if (args.first == 'symbolize') ...[
            for (final path in args.skip(1).take(3)) File(path).absolute.path,
            args.last,
          ] else ...[
            Directory(args[1]).absolute.path,
            args[2],
            args[3],
            File(args.last).absolute.path,
          ],
        ]);
      case 'soak':
        require(args.isNotEmpty && !args.first.startsWith('-'), 'soak LOG');
        return engine(command, [
          File(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'cli-smoke':
        require(
          args.length == 1 && File(args.first).isAbsolute,
          'cli-smoke ABSOLUTE_BINARY',
        );
        return engine(command, args);
      case 'desktop-session':
        if (args.length == 4 && args.first == 'observe') {
          return engine(command, [
            'observe',
            File(args[1]).absolute.path,
            args[2],
            File(args[3]).absolute.path,
          ]);
        }
        require(
          args.length >= 2 && args.first == 'compare',
          'desktop-session observe FILE SHA256 PLAN | compare REPORT...',
        );
        return engine(command, [
          'compare',
          for (final name in args.skip(1)) File(name).absolute.path,
        ]);
      case 'desktop-bundle':
        if (args.length == 4 && args.first == 'linux') {
          return engine(command, [
            'linux',
            Directory(args[1]).absolute.path,
            args[2],
            File(args[3]).absolute.path,
          ]);
        }
        require(
          args.length == 2 && args.first == 'entitlements',
          'desktop-bundle linux ROOT EXECUTABLE ENTRY | entitlements PLIST',
        );
        return engine(command, ['entitlements', File(args.last).absolute.path]);
      case 'evidence-handoff':
        final options = (ArgParser()..addOption('cache')).parse(args);
        require(
          options.rest.length == 3,
          'evidence-handoff SOURCE PLAN NEW_DIR [--cache DIR]',
        );
        return engine(command, [
          for (final path in options.rest) File(path).absolute.path,
          if (options.option('cache') case final String name)
            Directory(name).absolute.path,
        ]);
      case 'api-fixture':
        require(args.length == 1, 'api-fixture ROUTES_JSON');
        return engine(command, [File(args.first).absolute.path]);
      case 'sync-fixture':
        final options = (ArgParser()..addOption('port', defaultsTo: '0')).parse(
          args,
        );
        require(options.rest.isEmpty, 'sync-fixture [--port PORT]');
        return engine(command, ['--port', options.option('port')!]);
      case 'package-check':
        require(
          args.length == 4 && args.last == '--trusted',
          'package-check ROOT VERSION ACTION --trusted',
        );
        return engine(command, [
          Directory(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'restore-board':
        final opts = (ArgParser()
              ..addOption('profile', mandatory: true)
              ..addOption('file', mandatory: true)
              ..addOption('sha256', mandatory: true)
              ..addFlag('confirm-restore', negatable: false))
            .parse(args);
        require(
          opts.rest.isEmpty,
          'restore-board --profile DIR --file NAME --sha256 HASH [--confirm-restore]',
        );
        return engine(command, [
          '--profile',
          Directory(opts.option('profile')!).absolute.path,
          '--file',
          opts.option('file')!,
          '--sha256',
          opts.option('sha256')!,
          if (opts.flag('confirm-restore')) '--confirm-restore',
        ]);
      case 'golden':
        require(args.length == 5, 'golden PNG COMMIT WIDGET RENDERER FONT');
        return engine('golden', [
          File(args.first).absolute.path,
          ...args.skip(1),
        ]);
      case 'android-sample':
        require(
          args.length >= 6,
          'android-sample COMPONENT COMMIT MODE ALIAS SCENARIO --approved-test-device DEVICE [--samples N]',
        );
        return engine('android-sample', args);
      case 'device':
        if (args.firstOrNull == 'adb-profile') return engine('device', args);
        if (args.firstOrNull == 'profile') {
          require(
            args.length == 3 || args.length == 4 && args.last == '--authorized',
            'device profile INDEX SCREEN [--authorized]',
          );
          return engine('device', args);
        }
        require(
          args.length == 5 &&
              args.first == 'run' &&
              args[3] == '--approved-isolated-test-device',
          'device run REQUEST CHECKOUT --approved-isolated-test-device DEVICE',
        );
        return engine('device', [
          'run',
          File(args[1]).absolute.path,
          Directory(args[2]).absolute.path,
          ...args.skip(3),
        ]);
      case 'sources':
      case 'routing':
      case 'handoff':
        require(
          args.length == (command == 'handoff' ? 1 : 2),
          'sources FILE CHECKOUT | handoff FILE | routing EXPECTED ACTUAL',
        );
        return engine(command, [
          for (final arg in args) File(arg).absolute.path,
        ]);
      case 'order':
        require(
          validOrderArgs(args),
          'order read FILE [--board] | order plan FILE [--board] [--dart-engine | --reference]',
        );
        args[1] = File(args[1]).absolute.path;
        return engine('order', args);
      case 'tasks':
        return engine('tasks', args);
      case 'access':
        final validName = RegExp(r'^[a-z][a-z0-9._-]{2,39}$');
        require(
          ((args.length == 2 && args.first == 'init-admin') ||
                      (args.length == 3 && args.first == 'rename-admin')) &&
                  args.skip(1).every(validName.hasMatch) ||
              args.length == 3 &&
                  args.first == 'link-github' &&
                  validName.hasMatch(args[1]) &&
                  RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}$').hasMatch(args[2]),
          'access init-admin NAME | access rename-admin OLD NEW | access link-github NAME GITHUB_USER',
        );
        return engine('access', args);
      case 'dashboard':
        final dartEngine = args.firstOrNull != '--reference';
        if (!dartEngine || args.firstOrNull == '--dart-engine')
          args.removeAt(0);
        require(
          args.isEmpty ||
              (args.length == 2 &&
                  args.first == '--port' &&
                  (int.tryParse(args.last) ?? 0) > 0 &&
                  int.parse(args.last) <= 65535),
          'dashboard [--dart-engine | --reference] [--port PORT]',
        );
        return dartEngine ? engine('serve', args) : module('dashboard', args);
      case 'campaign':
        if (args.isNotEmpty && ['refresh', 'evidence'].contains(args.first)) {
          require(args.length == 2, 'campaign refresh|evidence MANIFEST');
          return engine('pilot', [args.first, File(args.last).absolute.path]);
        }
        require(
          args.length >= 2 && ['plan', 'stage', 'status'].contains(args.first),
          'campaign plan|stage|status|refresh|evidence MANIFEST',
        );
        args[1] = File(args[1]).absolute.path;
        for (var i = 2; i < args.length; i += 2) {
          require(
            ['--project', '--checkout', '--out'].contains(args[i]) &&
                i + 1 < args.length,
            '--project KEY --checkout DIR --out NEW_DIR',
          );
          if (args[i] != '--project')
            args[i + 1] = Directory(args[i + 1]).absolute.path;
        }
        return engine('campaign', args);
      case 'knowledge':
        if (args.isNotEmpty &&
            ['index', 'status', 'find', 'bundle'].contains(args.first)) {
          return engine('retrieval', args);
        }
        return engine('knowledge', args);
      case 'review':
        require(
          args.length == 2 && RegExp(r'^[1-9][0-9]*$').hasMatch(args[1]),
          'review KEY PR_NUMBER',
        );
        final catalog = await profiles();
        require(catalog.containsKey(args.first), 'Unknown project');
        return invoke('gh', [
          'pr',
          'view',
          args[1],
          '--repo',
          catalog[args.first]!['repository'] as String,
          '--json',
          'number,title,headRefOid,reviewDecision,files,url',
        ]);
      case 'release':
        if (args.isNotEmpty && args.first == 'verify') {
          args.removeAt(0);
          require(
            args.isNotEmpty && !args.first.startsWith('-'),
            'release verify DIR',
          );
          args[0] = Directory(args.first).absolute.path;
          for (var i = 1; i < args.length; i++) {
            if (args[i] == '--require-ready') continue;
            require(
              ['--template', '--evidence'].contains(args[i]) &&
                  i + 1 < args.length,
              '--template FILE | --evidence FILE',
            );
            i++;
            args[i] = File(args[i]).absolute.path;
          }
          return engine('verify', args);
        }
        require(
          args.isNotEmpty && args.removeAt(0) == 'prepare',
          'release prepare KEY ...',
        );
        break;
      case 'plan':
      case 'run':
      case 'test':
      case 'analyze':
        break;
      default:
        throw ArgumentError('Unknown order. factory --help');
    }
    if (['plan', 'run', 'test'].contains(command) &&
        args.firstOrNull == '--local') {
      require(args.length >= 2, '--local CHECKOUT [--member DIR]');
      return quality(null, args[1], args.skip(2).toList(), command != 'plan');
    }
    require(args.isNotEmpty, 'Project key missing');
    final key = args.removeAt(0);
    require((await profiles()).containsKey(key), 'Unknown project');
    final checkout =
        args.isNotEmpty && !args.first.startsWith('-')
            ? Directory(args.removeAt(0)).absolute.path
            : linked()[key] ?? (key == 'softwarefactory' ? root.path : null);
    if (checkout == null)
      throw ArgumentError('Specify checkout or use projects add.');
    if (command == 'release') {
      final parser =
          ArgParser()
            ..addOption('base', mandatory: true)
            ..addOption('report', mandatory: true)
            ..addOption('current')
            ..addOption('out');
      try {
        final options = parser.parse(args);
        if (options.rest.isNotEmpty)
          throw const FormatException('Unknown option');
        final dir = Directory(checkout);
        final report = jsonDecode(await File(options['report']).readAsString());
        final draft = await prepareRelease(
          key,
          (await profiles())[key]!,
          dir,
          options['base'],
          options['current'],
          report,
        );
        if (options['out'] != null)
          exportRelease(draft, dir, Directory(options['out']));
        printJson(draft);
        return 0;
      } on ArgParserException catch (e) {
        stderr.writeln(e.message);
        return 2;
      } on FormatException catch (e) {
        stderr.writeln('Release blocked: ${e.message}');
        return 1;
      } on Exception catch (e) {
        stderr.writeln('Release blocked: $e');
        return 1;
      }
    }
    if (command == 'analyze') {
      require(args.isEmpty, 'analyze KEY [CHECKOUT]');
      final profile = (await profiles())[key]!;
      printJson(await identifyDartCheckout(Directory(checkout), profile));
      return 0;
    }
    return quality(key, checkout, args, command != 'plan');
  }
}
