import 'package:factory_server/container.dart';
import 'package:factory_server/journey_runners.dart';
import 'package:factory_server/src/session_worker.dart' as session_worker;
import 'package:factory_server/src/profile_worker.dart' as drill;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:factory_core/factory_core.dart';
import 'package:factory_reports/factory_reports.dart' as reports;
import 'package:factory_reports/lab.dart' as lab;
import 'package:factory_server/factory_server.dart';
import 'package:factory_server/flutter_remote.dart';
import 'package:factory_server/knowledge.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as io;

String password(String prompt) {
  if (!supportsSecretInput(stdin))
    throw const FormatException('Interactive terminal required');
  stderr.write(prompt);
  final previous = stdin.echoMode;
  try {
    stdin.echoMode = false;
    return stdin.readLineSync(encoding: utf8) ??
        (throw const FormatException('Missing password'));
  } finally {
    stdin.echoMode = previous;
    stderr.writeln();
  }
}

Future<void> desktop(Dashboard app) async {
  final session = DesktopSession(app);
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    stdout.writeln(jsonEncode(await session.dispatch(line)));
  }
}

Future<void> main(List<String> args) async {
  if (args.firstOrNull == 'flutter-remote') {
    final code = await remoteFlutter(
      args.skip(1).toList(),
      output: (data, {required isError}) =>
          (isError ? stderr : stdout).add(data),
    );
    await Future.wait([stdout.flush(), stderr.flush()]);
    exit(code);
  }
  if (args.firstOrNull == 'health') {
    exitCode = args.length == 1 ? (await containerHealthy() ? 0 : 1) : 64;
    return;
  }
  if (args.firstOrNull == '--soak-worker' && args.length == 2) {
    await soakWorker(args[1]);
    return;
  }
  if (args.firstOrNull == '--local-test-worker') {
    session_worker.main(args);
    return;
  }
  if (args.firstOrNull == '--profile-drill-worker') {
    drill.main(args);
    return;
  }
  if (args.length == 1 && args.first == '--flutter-worker') {
    exitCode = await flutterWorker();
    return;
  }
  final env = Platform.environment;
  PortableLaunch? portable;
  if (args.firstOrNull == 'portable') {
    try {
      final options = args.skip(1).toList();
      if (PortableLaunch.parser.parse(options)['help'] == true) {
        stdout.writeln(PortableLaunch.parser.usage);
        return;
      }
      portable = PortableLaunch.parse(options);
    } on FormatException catch (e) {
      stderr.writeln(e.message);
      stderr.writeln(PortableLaunch.parser.usage);
      exitCode = 2;
      return;
    }
  }
  final root = portable == null
      ? Directory(env['FACTORY_ROOT'] ?? Directory.current.path)
      : File(Platform.resolvedExecutable).parent.parent;
  final state =
      portable?.state ??
      Directory(env['FACTORY_STATE'] ?? p.join(root.path, '.factory'));
  final web = Directory(
    p.join(root.path, 'apps', 'factory_dashboard', 'build', 'dart-web'),
  );
  if (portable != null) {
    if (!File(p.join(web.path, 'index.html')).existsSync()) {
      stderr.writeln('Run portable from the complete native distribution.');
      exitCode = 2;
      return;
    }
    stdout.writeln('Data folder: ${state.path}');
  }
  if (args.length == 1 && args.first == 'doctor') {
    final result = await dartDoctor(root);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    if (result['passed'] != true) exitCode = 1;
    return;
  }
  if (args.firstOrNull == 'node') {
    try {
      final catalog = parseProjectRegistry(
        File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
      );
      await NodeClient(
        state,
        catalog,
      ).run(args.skip(1).toList(), prompt: password, show: stdout.writeln);
    } catch (_) {
      stderr.writeln('Check connection, release and local profile.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'cli-contract') {
    try {
      final projects = parseProjectRegistry(
        File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
      );
      if (!(args.length == 3 || args.length == 5 && args[3] == '--exit-code') ||
          !projects.containsKey(args[1]))
        throw const FormatException();
      final tokens = CliPolicy().parse(args[1], args[2]);
      final code = args.length == 5 ? int.parse(args.last) : null;
      stdout.writeln(
        jsonEncode({
          'schema': cliSchema,
          'project': args[1],
          ...describeCli(tokens),
          'code': code,
          'hint': code == null
              ? null
              : cliHint(code == 0 ? 'passed' : 'failed', code),
        }),
      );
    } catch (_) {
      stderr.writeln('Unknown project or command not released');
      exitCode = 2;
    }
    return;
  }
  if ([
    'matrix',
    'nodes',
    'environment',
    'reproduce',
    'stable',
    'proof',
  ].contains(args.firstOrNull)) {
    exitCode = await evidenceCommand(args);
    return;
  }
  if (args.firstOrNull == 'verify') {
    try {
      exitCode = await verifyRelease(root, state, args.skip(1).toList());
    } on ArgParserException catch (e) {
      stderr.writeln(e.message);
      exitCode = 2;
    } catch (e) {
      stderr.writeln('Test blocked: $e');
      exitCode = 1;
    }
    return;
  }
  if (args.firstOrNull == 'campaign') {
    try {
      final projects = parseProjectRegistry(
        File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
      );
      final result = await Campaigns(projects).command(args.skip(1).toList());
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (e) {
      stderr.writeln('Coordination blocked: $e');
      exitCode = 1;
    }
    return;
  }
  if (args.firstOrNull == 'retrieval') {
    try {
      final projects = parseProjectRegistry(
        File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
      );
      exitCode = await CheckoutIndex(
        root,
        state,
        projects,
      ).run(args.skip(1).toList());
    } on FormatException catch (e) {
      stderr.writeln(e.message);
      exitCode = 2;
    } catch (_) {
      stderr.writeln('Checkout or index unavailable');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'knowledge') {
    try {
      final projects = parseProjectRegistry(
        File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
      );
      exitCode = Knowledge(
        root,
        projects.keys.toSet(),
      ).run(args.skip(1).toList(), stdout.writeln);
    } on FormatException catch (e) {
      stderr.writeln(e.message);
      exitCode = 1;
    }
    return;
  }
  if (['sources', 'handoff', 'routing'].contains(args.firstOrNull)) {
    try {
      if (args.length != (args.first == 'handoff' ? 2 : 3))
        throw const FormatException();
      RowData read(String path) =>
          jsonDecode(File(path).readAsStringSync()) as RowData;
      final data = read(args[1]);
      switch (args.first) {
        case 'sources':
          if (!await verifySourceFile(root, Directory(args[2]), data))
            exitCode = 2;
        case 'handoff':
          if (validateHandoff(data) != 4) exitCode = 2;
        case 'routing':
          stdout.writeln(
            const JsonEncoder.withIndent('  ')
                .convert(routingDiff(data, read(args[2]))),
          );
      }
    } catch (_) {
      stderr.writeln('Check the input, project and commit.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'golden' || args.firstOrNull == 'android-sample') {
    try {
      if (args.first == 'golden') {
        final [_, file, commit, widget, renderer, font] = args;
        for (final row in goldenParts(
          File(file).readAsBytesSync(),
          commit,
          widget,
          renderer,
          font,
        )) {
          stdout.writeln(jsonEncode(row));
        }
      } else {
        stdout.writeln(jsonEncode(await collectAndroid(args.skip(1).toList())));
      }
    } catch (_) {
      stderr.writeln('Check the input and measurement options.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'package-links' || args.firstOrNull == 'api-diff') {
    try {
      final data = args.first == 'package-links'
          ? packageSubset(
              jsonDecode(File(args[1]).readAsStringSync()),
              args.skip(2).toList(),
            )
          : await inspectDartApi(
              Directory(args[1]),
              args[2],
              args[3],
              args[4],
              offline: true,
            );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));
    } catch (_) {
      stderr.writeln('Check the input, library, commit and project selection.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'consumer-trial' ||
      args.firstOrNull == 'sdk-matrix') {
    try {
      if (args.first == 'sdk-matrix') {
        final data = await sdkMatrix(args.skip(1).toList());
        stdout.writeln(jsonEncode(data));
        if (data['ready'] == false) exitCode = 1;
      } else {
        if (args.length != 5 || args.last != '--trusted')
          throw const FormatException();
        final profiles = parseProjectRegistry(
          File(p.join(root.path, 'config', 'projects.yaml')).readAsStringSync(),
        );
        final result = await consumerTrial(
          jsonDecode(File(args[1]).readAsStringSync()),
          Directory(args[2]),
          Directory(args[3]),
          profiles,
        );
        stdout.writeln(jsonEncode(result));
      }
    } catch (_) {
      stderr.writeln(
        'Check the trusted checkouts, package inputs and SDK versions.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'waiver') {
    try {
      if (args.length != 2) throw const FormatException();
      stdout.writeln(
        waiverExpiry(
          jsonDecode(File(args[1]).readAsStringSync()),
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ),
      );
    } catch (_) {
      stderr.writeln('Check the exported exception.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'profile-transfer' ||
      args.firstOrNull == 'recovery-drill') {
    try {
      if (args.first == 'profile-transfer') {
        if (args.length != 3 && !(args.length == 5 && args[3] == '--status'))
          throw const FormatException();
        final result = await profileTransfer(
          File(args[1]),
          Directory(args[2]),
          status: args.length == 5 ? File(args[4]) : null,
        );
        stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      } else {
        if (args.length != 1) throw const FormatException();
        final rows = [
          for (final fault in recoveryFaults) await recoveryDrill(fault),
        ];
        stdout.writeln(const JsonEncoder.withIndent('  ').convert(rows));
        if (!rows.every((r) => r['ok'] == true)) exitCode = 1;
      }
    } catch (_) {
      stderr.writeln('Check the input and the unused destination.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'onboard') {
    try {
      final data = await onboardProject(
        File(p.join(root.path, 'config', 'projects.yaml')),
        args.skip(1).toList(),
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));
    } catch (_) {
      stderr.writeln('Check the origin, package, catalog and confirmation.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'acceptance') {
    try {
      if (args.length != 3) throw const FormatException();
      final data = phaseReview(
        args[1],
        jsonDecode(await File(args[2]).readAsString()),
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));
      if (data['openIssues'].isNotEmpty) exitCode = 1;
    } catch (_) {
      stderr.writeln('Check the commit and the phase evidence file.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'release-review') {
    try {
      final opts = (ArgParser()..addOption('commit', mandatory: true)).parse(
        args.skip(1),
      );
      final file = File(opts.rest.single);
      if (await file.length() > 1048576) throw const FormatException();
      final data = auditCandidate(
        decodeUniqueJson(await file.readAsString()),
        opts.option('commit')!,
        DateTime.now().toUtc(),
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));
      if (data['evidenceComplete'] != true || data['decision'] != 'release')
        exitCode = 1;
    } catch (_) {
      stderr.writeln('Review format, candidate SHA and mandatory fields.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'trial') {
    try {
      final opts =
          (ArgParser()
                ..addOption('input')
                ..addFlag('example', negatable: false))
              .parse(args.skip(1));
      final input = opts.option('input');
      if ((input == null) != opts.flag('example'))
        throw const FormatException();
      String? raw;
      if (input != null) {
        final file = File(input);
        if (await file.length() > 262144) throw const FormatException();
        raw = await file.readAsString();
      }
      final result = reports.evaluateTrial(
        int.parse(opts.rest.single, radix: 10),
        raw,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result['failed']?.isNotEmpty == true) exitCode = 1;
    } catch (_) {
      stderr.writeln(
        'Check phase, input size, fields and types against --example.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'reference') {
    try {
      final (code, output) = await referenceCommand(
        root,
        Directory(args[1]),
        args.skip(2).toList(),
      );
      if (output != null) stdout.writeln(output);
      exitCode = code;
    } catch (_) {
      stderr.writeln(
        'Check reference plan, SDK, report, paths and source pins.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'lab') {
    try {
      final parsed = (ArgParser()..addFlag('example', negatable: false)).parse(
        args.skip(1),
      );
      final phase = int.parse(parsed.rest.first, radix: 10);
      final example = lab.labTools[phase]!.example;
      if (parsed.rest.length > 2) throw const FormatException();
      if (parsed.flag('example')) {
        stdout.writeln(example);
        return;
      }
      final custom = parsed.rest.length == 2;
      String raw = example;
      if (custom) {
        final file = File(parsed.rest.last);
        if (await file.length() > 48000) throw const FormatException();
        raw = await file.readAsString();
      }
      stdout.writeln(
        const JsonEncoder.withIndent(
          '  ',
        ).convert({...await lab.evaluateLab(phase, raw), 'example': !custom}),
      );
    } catch (_) {
      stderr.writeln(
        'Check phase, input size, fields and types against --example.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'schema-snapshot') {
    try {
      final file = File(args.skip(1).single);
      if (!file.existsSync() || FileSystemEntity.isLinkSync(file.path))
        throw const FormatException();
      final result = lab.schemaSnapshot(file.absolute.path);
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln('Check SQLite file.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'platform') {
    try {
      final data = await platformInventory(args.skip(1).toList());
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));
      if (data['validated'] == false || data['passed'] == false) exitCode = 1;
    } catch (_) {
      stderr.writeln('Check platform arguments, paths and local tools.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'deliver' || args.firstOrNull == 'tool-digest') {
    try {
      final Object data;
      if (args.first == 'deliver') {
        if (args.length != 8) throw const FormatException();
        data = await prepareDelivery(
          Directory(args[1]),
          File(args[2]),
          File(args[3]),
          File(args[4]),
          args[5],
          args[6],
          File(args[7]),
        );
      } else {
        if (args.length != 4) throw const FormatException();
        data = await toolDigest(args[1], args[2], args[3]);
      }
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));
    } catch (_) {
      stderr.writeln(
        'Check inputs, keyring, signature, commit, file checksums and output path.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'stage-draft') {
    try {
      if (args.length != 5) throw const FormatException();
      final data = await stageDraft(
        args[1],
        Directory(args[2]),
        File(args[3]),
        File(args[4]),
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(data));
    } catch (_) {
      stderr.writeln(
        'Check draft type, approved files, hashes and output path.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'restore-copy' ||
      args.firstOrNull == 'process-drill') {
    try {
      if (args.first == 'restore-copy' && args.length == 3) {
        final result = await restoreProfileCopy(
          File(args[1]),
          Directory(args[2]),
        );
        stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      } else if (args.first == 'process-drill' && args.length == 1) {
        final ok = await interruptedWriterDrill();
        stdout.writeln(jsonEncode(ok));
        if (!ok) exitCode = 1;
      } else {
        throw const FormatException();
      }
    } catch (_) {
      stderr.writeln('Check SQLite source, new destination and permissions.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'sync-drill') {
    try {
      if (args.length != 1) throw const FormatException();
      stdout.writeln(
        const JsonEncoder.withIndent('  ').convert(await syncDrill()),
      );
    } catch (_) {
      stderr.writeln('Local synchronization exercise failed.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'lab-run') {
    try {
      final report = await runFlutterLab(args.skip(1).toList());
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
      if (report['passed'] != true) exitCode = 1;
    } catch (_) {
      stderr.writeln(
        'Check trusted SDK, target, checkout, options and output.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'package-probe') {
    try {
      final report = await packageProbe(args.skip(1).toList());
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
      if (report['logs'].last[1] != 0) exitCode = 1;
    } catch (_) {
      stderr.writeln('Check trusted package, SDK and task.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'feature-kit' ||
      args.firstOrNull == 'feature-patch') {
    try {
      RowData result;
      if (args.first == 'feature-kit') {
        final options =
            (ArgParser()
                  ..addOption(
                    'profile',
                    allowed: ['feature', 'module'],
                    defaultsTo: 'feature',
                  )
                  ..addFlag('apply', negatable: false))
                .parse(args.skip(1));
        if (options.rest.length != 2) throw const FormatException();
        result = await generateFeature(
          Directory(options.rest.first),
          options.rest.last,
          profile: options.option('profile')!,
          apply: options.flag('apply'),
        );
        if (result['conflicts'].isNotEmpty) exitCode = 1;
      } else {
        if (args.length != 5 && !(args.length == 7 && args[5] == '--edits'))
          throw const FormatException();
        result = await featurePatch(
          Directory(args[1]),
          args[2],
          int.parse(args[3]),
          Directory(args[4]),
          edits: args.length == 7
              ? decodeUniqueJson(await File(args[6]).readAsString()) as RowData
              : null,
        );
      }
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln(
        'Check project, identifier, localization, edits and destination.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'first-run') {
    try {
      if (args.length != 2 && !(args.length == 4 && args[2] == '--project'))
        throw const FormatException();
      await seedTrainingBoard(
        root,
        Directory(args[1]),
        project: args.length == 4 ? args[3] : 'softwarefactory',
      );
      stdout.writeln(
        'Test profile created. Set FACTORY_STATE to this new folder.',
      );
    } catch (_) {
      stderr.writeln('Check registered project and select a new folder.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'web-rehearsal') {
    try {
      final parsed = (ArgParser()..addOption('base', defaultsTo: '/')).parse(
        args.skip(1),
      );
      final versions = WebVersions(Directory(parsed.rest.single));
      final base = parsed.option('base')!;
      final listener = await versions.serve(base: base);
      final stop = Completer<void>();
      final interrupts = ProcessSignal.sigint.watch().listen((_) {
        if (!stop.isCompleted) stop.complete();
      });
      try {
        stdout.writeln('http://127.0.0.1:${listener.port}$base');
        await stop.future;
      } finally {
        await listener.close(force: true);
        await interrupts.cancel();
      }
    } catch (_) {
      stderr.writeln('Check web assets and base path.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'web-pair') {
    try {
      if (args.length < 5 || args.last != '--trusted')
        throw const FormatException();
      final parsed =
          (ArgParser()
                ..addOption('base', defaultsTo: '/')
                ..addFlag('profile', negatable: false))
              .parse(args.sublist(4, args.length - 1));
      if (parsed.rest.isNotEmpty) throw const FormatException();
      final result = await buildWebPair(
        Directory(args[1]),
        Directory(args[2]),
        File(File(args[3]).resolveSymbolicLinksSync()),
        base: parsed.option('base')!,
        profile: parsed.flag('profile'),
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln(
        'Check trusted Flutter executable, new output folder, base path, checkout and web support.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'arb-review') {
    try {
      if (args.length != 2) throw const FormatException();
      final report = lab.reviewTranslations(
        decodeUniqueJson(await File(args.last).readAsString()) as RowData,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    } catch (_) {
      stderr.writeln(
        'Check ARB input, timezone, precision and direction samples.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'journey-run' || args.firstOrNull == 'journey-demo') {
    try {
      final demo = args.first == 'journey-demo';
      final fixture = demo ? 3 : 2;
      if (args.length < fixture + 2) throw const FormatException();
      final result = await runJourney(
        File(args[1]),
        File(args[fixture]),
        args.skip(fixture + 1).toList(),
        approvals: demo ? File(args[2]) : null,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result['complete'] != true) exitCode = 1;
    } catch (_) {
      stderr.writeln(
        'Check the journey, approvals, fixture digest and trusted runner assignments.',
      );
      exitCode = 2;
    }
    return;
  }
  final review = lab.reviewCommands[args.firstOrNull];
  if (review != null) {
    try {
      if (args.length != 2) throw const FormatException();
      final report = review(
        decodeUniqueJson(await File(args.last).readAsString()) as RowData,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    } catch (_) {
      stderr.writeln(
        'Check the input file and required fields for ${args.first}.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'generate-dart-client') {
    try {
      if (args.length != 6 && args.length != 7) throw const FormatException();
      final result = await generateDartClient(
        File(args[1]),
        File(args[2]),
        Directory(args[3]),
        version: args[4],
        sha: args[5],
        baseline: args.length == 7 ? Directory(args.last) : null,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln(
        'Check the local OpenAPI 3 contract, generator hash and version, reproducibility and new destination.',
      );
      exitCode = 2;
    }
    return;
  }
  if (const [
    'intake',
    'workspace-review',
    'worker-bundle',
  ].contains(args.firstOrNull)) {
    try {
      final root = Directory(args[1]);
      late final RowData result;
      if (args.first == 'intake') {
        final options =
            (ArgParser()
                  ..addOption('compare')
                  ..addOption('patch'))
                .parse(args.skip(2));
        if (options.rest.isNotEmpty) throw const FormatException();
        result = await inspectCommittedProject(root);
        if (options.option('compare') case final String other) {
          final reference = await inspectCommittedProject(Directory(other));
          if (orderHash(reference) != orderHash(result))
            throw const FormatException();
        }
        if (options.option('patch') case final String name) {
          stdout.write(await newlinePatch(root, result['commit'], name));
          return;
        }
      } else {
        final data =
            decodeUniqueJson(await File(args[2]).readAsString()) as RowData;
        if (args.first == 'workspace-review') {
          if (args.length != 3) throw const FormatException();
          result = await reviewWorkspaces(root, data);
        } else {
          if (args.length != 7) throw const FormatException();
          result = await stageWorkerInputs(
            root,
            data,
            Directory(args[3]),
            approved: args[4],
            limit: int.parse(args[5]),
            seconds: int.parse(args[6]),
          );
        }
      }
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln(
        'Check Git root, revision, approved scope, paths and budgets.',
      );
      exitCode = 2;
    }
    return;
  }
  if (const [
    'candidate-clones',
    'open-diagnostic',
    'golden-patch',
  ].contains(args.firstOrNull)) {
    try {
      final root = Directory(args[1]);
      switch (args.first) {
        case 'candidate-clones':
          final parsed = (ArgParser()..addFlag('test', negatable: false)).parse(
            args.skip(2),
          );
          final report = await combineCandidates(
            root,
            parsed.rest.first,
            parsed.rest.skip(1).toList(),
            test: parsed.flag('test') ? trustedCandidateTest : null,
          );
          stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
          if (!['passed', 'planned'].contains(report['status'])) exitCode = 1;
        case 'golden-patch':
          await exportGoldenPatch(root, File(args[2]), args.skip(3).toList());
        case 'open-diagnostic':
          final parsed =
              (ArgParser()..addOption('editor', allowed: ['cursor', 'code']))
                  .parse(args.skip(3));
          if (parsed.rest.isNotEmpty) throw const FormatException();
          final editor = parsed.option('editor');
          final location = await diagnosticLocation(
            root,
            decodeUniqueJson(await File(args[2]).readAsString()) as RowData,
            editor: editor,
          );
          if (editor == null) stdout.writeln(location);
      }
    } catch (_) {
      stderr.writeln(
        'Check Git root, commits, source positions and selected files.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'toolchain') {
    try {
      final parsed =
          (ArgParser()
                ..addMultiOption('sdk', splitCommas: false)
                ..addOption('lock', mandatory: true)
                ..addOption('host-origins')
                ..addOption('cache')
                ..addFlag('build', negatable: false))
              .parse(args.skip(1));
      final cache = parsed.option('cache'),
          hosts = parsed.option('host-origins');
      final result = await resolveToolchains(
        parsed.rest.map(Directory.new).toList(),
        parsed.multiOption('sdk'),
        File(parsed.option('lock')!),
        build: parsed.flag('build'),
        cache: cache == null ? null : Directory(cache),
        hostOrigins: hosts == null ? null : File(hosts),
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result['both_passed'] == false) exitCode = 1;
    } catch (_) {
      stderr.writeln(
        'Check explicit SDK roots, host policy, project constraints, lock and cache paths.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'dev-cycle') {
    try {
      final parsed =
          (ArgParser()
                ..addOption('run')
                ..addOption('debounce-ms', defaultsTo: '400'))
              .parse(args.skip(1));
      final sdk = parsed.option('run');
      await watchDevelopment(
        Directory(parsed.rest.single),
        sdk: sdk == null ? null : Directory(sdk),
        debounceMs: int.parse(parsed.option('debounce-ms')!),
      );
    } catch (_) {
      stderr.writeln(
        'Check Git project root, manifests, delay and trusted external Flutter SDK.',
      );
      exitCode = 2;
    }
    return;
  }
  if (['variant-gate', 'variant-build'].contains(args.firstOrNull)) {
    try {
      final gate = args.first == 'variant-gate';
      final option = gate ? 'previous' : 'run';
      final parsed = (ArgParser()..addOption(option)).parse(args.skip(1));
      final input = parsed.rest;
      if (input.length != (gate ? 2 : 4)) throw const FormatException();
      final project = Directory(input[0]);
      final plan = readVariantPlan(File(input[1]));
      final path = parsed.option(option);
      final report = gate
          ? reviewVariants(
              project,
              plan,
              previous: path == null ? null : readVariantPlan(File(path)),
            )
          : await buildVariant(
              project,
              plan,
              input[2],
              input[3],
              execute: path == null
                  ? null
                  : trustedFlutterBuild(Directory(path)),
            );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    } catch (error) {
      stderr.writeln(
        error is Denied
            ? error.reason
            : 'Check variant plans, project files and build.',
      );
      exitCode = 2;
    }
    return;
  }
  if ([
    'mutation-check',
    'repeat-flutter',
    'monorepo-workers',
  ].contains(args.firstOrNull)) {
    try {
      final mono = args.first == 'monorepo-workers';
      final parser = ArgParser()..addOption('sdk', mandatory: true);
      if (mono) parser.addOption('workers', defaultsTo: '2');
      final options = parser.parse(args.skip(1));
      final inputs = options.rest;
      final root = Directory(inputs.first);
      final checks = TrustedPackageChecks(Directory(options.option('sdk')!));
      RowData report;
      if (args.first == 'mutation-check') {
        report = await mutationCheck(
          root,
          inputs[1],
          inputs.skip(2).map(int.parse).toList(),
          checks.trial,
        );
        if ((report['mutations'] as List).any((m) => m['result'] != 'killed'))
          exitCode = 1;
      } else {
        if (inputs.length != 2) throw const FormatException();
        final data =
            decodeUniqueJson(await File(inputs[1]).readAsString()) as RowData;
        report = mono
            ? await monorepoChecks(
                root,
                data,
                int.parse(options.option('workers')!),
                checks.run,
              )
            : await repeatFlutter(root, data, checks.run);
        if (report['passed'] != true) exitCode = 1;
      }
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    } catch (error) {
      stderr.writeln(
        error is Denied ? error.reason : 'Check trusted SDK and project, revision, selection and local dependencies.',
      );
      exitCode = 2;
    }
    return;
  }
  if (['offline-journal', 'test-run-history'].contains(args.firstOrNull)) {
    try {
      final history = args.first == 'test-run-history';
      final parser = ArgParser();
      if (history) parser.addOption('minimum', defaultsTo: '3');
      final options = parser.parse(args.skip(1));
      if (options.rest.length != 2) throw const FormatException();
      final file = File(options.rest.first);
      final row = decodeUniqueJson(
        await File(options.rest.last).readAsString(),
      ) as RowData;
      final Object result;
      if (history) {
        final minimum = int.parse(options.option('minimum')!);
        if (minimum < 2) throw const FormatException();
        final runs = TestRunHistory(file)..append(row);
        result = runs.query(row['project'], row['commit'], minimum: minimum);
      } else {
        result = offlineJournal(file, row);
      }
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (error) {
      stderr.writeln(
        error is Denied
            ? error.reason
            : 'Check local journal and input record.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'profile-drill') {
    try {
      final parsed = (ArgParser()..addOption('live')).parse(args.skip(1));
      if (parsed.rest.length != 2) throw const FormatException();
      final live = parsed.option('live');
      final result = await profileDrill(
        File(parsed.rest.first),
        parsed.rest.last,
        live: live == null ? null : File(live),
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result['unchanged'] != true) exitCode = 1;
    } catch (_) {
      stderr.writeln('Check database, schema and checksum');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'sqlite-reader') {
    try {
      if (args.length != 3) throw const FormatException();
      final result = await probeSqliteReader(
        File(args[1]),
        decodeUniqueJson(await File(args[2]).readAsString()) as RowData,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result['compatible'] != true) exitCode = 1;
    } catch (_) {
      stderr.writeln('Check sealed SQLite sample, reader and migration plan.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'order-sizes') {
    try {
      final result = workOrderSizes(File(args.skip(1).single));
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln('Check board and stored orders');
      exitCode = 2;
    }
    return;
  }
  if ([
    'git-pages',
    'phase-queue',
    'portfolio-plan',
  ].contains(args.firstOrNull)) {
    try {
      final RowData result;
      switch (args.first) {
        case 'git-pages':
          final parsed =
              (ArgParser()
                    ..addOption('limit', defaultsTo: '50')
                    ..addOption('cursor'))
                  .parse(args.skip(1));
          result = await commitPage(
            Directory(parsed.rest.single),
            cursor: parsed.option('cursor'),
            limit: int.parse(parsed.option('limit')!),
          );
        case 'phase-queue':
          result = phaseQueueExport(File(args.skip(1).single));
          if (result['unresolved'].isNotEmpty) exitCode = 1;
        default:
          if (args.length != 4) throw const FormatException();
          result = reports.portfolioPlan(
            decodeUniqueJson(await File(args[1]).readAsString()) as RowData,
            args[2],
            args[3],
          );
      }
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln(
        'Check Git checkout and cursor, issue export or trusted portfolio snapshot.',
      );
      exitCode = 2;
    }
    return;
  }
  if (['patch-cost', 'automation-costs'].contains(args.firstOrNull)) {
    try {
      final patch = args.first == 'patch-cost';
      if (args.length != (patch ? 3 : 2)) throw const FormatException();
      final data =
          decodeUniqueJson(await File(args.last).readAsString()) as RowData;
      final result = patch
          ? await inspectPatchCost(Directory(args[1]), data)
          : reports.compareAutomation(data);
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (patch && result['blockers'].isNotEmpty) exitCode = 1;
      if (!patch && result['budget_warning'] == true) exitCode = 2;
    } catch (_) {
      stderr.writeln('Check pilot costs, evidence and attempt identities.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'archive-cache') {
    try {
      final parsed =
          (ArgParser()..addMultiOption('allow-host', splitCommas: false)).parse(
            args.skip(1),
          );
      if (parsed.rest.length != 2) throw const FormatException();
      final entry = decodeUniqueJson(
        await File(parsed.rest.last).readAsString(),
      ) as RowData;
      final result = await cacheArchive(
        Directory(parsed.rest.first),
        entry,
        hosts: parsed.multiOption('allow-host'),
      );
      stdout.writeln(jsonEncode(result));
    } catch (_) {
      stderr.writeln(
        'Check archive digest, local cache and explicitly allowed host.',
      );
      exitCode = 2;
    }
    return;
  }
  if ([
    'apple-evidence',
    'apple-probe',
    'emulator-test',
    'android-rehearsal',
  ].contains(args.firstOrNull)) {
    try {
      final result = await mobileTools(args.first, args.skip(1).toList());
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result is Map && result['passed'] == false) exitCode = 1;
    } catch (error) {
      stderr.writeln(
        error is Denied
            ? error.reason
            : 'Check trusted mobile project, selected test and host SDK tools.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'flutter-host') {
    try {
      final options =
          (ArgParser()
                ..addOption('out', mandatory: true)
                ..addOption('baseline')
                ..addFlag('allow-pub-download', negatable: false))
              .parse(args.skip(1));
      final report = await checkFlutterHost(
        options.rest.first,
        options.rest.skip(1).map(Directory.new).toList(),
        output: File(options.option('out')!),
        baseline: options.option('baseline') == null
            ? null
            : File(options.option('baseline')!),
        offline: !options.flag('allow-pub-download'),
      );
      if ((report['packages'] as Map).values.any(
        (row) => row['passed'] != true,
      ))
        exitCode = 1;
    } catch (_) {
      stderr.writeln(
        'Check host, standalone packages, baseline and new report path.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'local-test-run') {
    final stop = Cancellation();
    final handlers = [
      for (final signal in [
        ProcessSignal.sigint,
        if (!Platform.isWindows) ProcessSignal.sigterm,
      ])
        signal.watch().listen((_) => stop.cancel()),
    ];
    try {
      final options =
          (ArgParser()
                ..addOption('seconds', defaultsTo: '600')
                ..addOption('cpu-seconds')
                ..addOption('memory-mib'))
              .parse(args.skip(1));
      if (options.rest.length != 2) throw const FormatException();
      int? limit(String key) =>
          options.option(key) == null ? null : int.parse(options.option(key)!);
      final result = await localFlutterTest(
        Directory(options.rest.first),
        Directory(options.rest.last),
        seconds: limit('seconds')!,
        cpuSeconds: limit('cpu-seconds'),
        memoryMiB: limit('memory-mib'),
        stop: stop,
      );
      stdout.writeln(jsonEncode(result));
      if (result['status'] != 'passed') exitCode = 1;
    } catch (_) {
      stderr.writeln(
        'Check the POSIX package, external log folder, Flutter and limits.',
      );
      exitCode = 2;
    } finally {
      for (final handler in handlers) await handler.cancel();
    }
    return;
  }
  if (args.firstOrNull == 'flutter-container') {
    final token = Cancellation();
    final handlers = [
      for (final signal in [
        ProcessSignal.sigint,
        if (!Platform.isWindows) ProcessSignal.sigterm,
      ])
        signal.watch().listen((_) => token.cancel()),
    ];
    try {
      final opts =
          (ArgParser()
                ..addOption('cores', defaultsTo: '2')
                ..addOption('memory', defaultsTo: '2048')
                ..addOption('seconds', defaultsTo: '600')
                ..addFlag('run', negatable: false))
              .parse(args.skip(1));
      if (opts.rest.length != 2) throw const FormatException();
      final project = Directory(opts.rest.first);
      final worker = File(
        p.join(
          root.path,
          'packages',
          'factory_server',
          'lib',
          'src',
          'container_worker.dart',
        ),
      );
      final image = opts.rest.last;
      int get(String key) => int.parse(opts.option(key)!);
      if (opts.flag('run')) {
        exitCode = await runFlutterContainer(
          project,
          image,
          worker,
          cores: get('cores'),
          memory: get('memory'),
          seconds: get('seconds'),
          stop: token,
        );
      } else {
        stdout.writeln(
          const JsonEncoder.withIndent('  ').convert(
            flutterContainerPlan(
              project,
              image,
              worker,
              cores: get('cores'),
              memory: get('memory'),
              seconds: get('seconds'),
            ),
          ),
        );
      }
    } on Denied catch (e) {
      stderr.writeln(e.reason);
      exitCode = 2;
    } on Cancelled {
      exitCode = 130;
    } on TimeoutException {
      stderr.writeln('Docker deadline exceeded.');
      exitCode = 2;
    } catch (_) {
      stderr.writeln(
        'Check Docker, the package, image digest, worker and budgets.',
      );
      exitCode = 2;
    } finally {
      for (final handler in handlers) await handler.cancel();
    }
    return;
  }
  if (args.firstOrNull == 'template-trial' ||
      args.firstOrNull == 'template-history') {
    try {
      final trial = args.first == 'template-trial';
      final action = trial ? 'trial' : args[1];
      if (!['record', 'export', 'trial'].contains(action) ||
          (!trial && action == 'trial'))
        throw const FormatException();
      final parser = ArgParser();
      if (action != 'record') parser.addFlag('interactive', negatable: false);
      if (trial) parser.addFlag('test', negatable: false);
      if (action == 'export') parser.addOption('out', mandatory: true);
      final opts = parser.parse(args.skip(trial ? 1 : 2));
      final dirs = opts.rest.map(Directory.new).toList();
      String decide(String path) {
        stderr.write('$path · local or new? ');
        return stdin.readLineSync()?.trim() ?? '';
      }

      final choose = action != 'record' && opts.flag('interactive')
          ? decide
          : null;
      final report = switch (action) {
        'trial' when dirs.length == 3 => await trialTemplate(
          dirs[0],
          dirs[1],
          dirs[2],
          choose: choose,
          test: opts.flag('test') ? trustedCandidateTest : null,
        ),
        'record' when dirs.length == 2 => recordTemplate(dirs[0], dirs[1]),
        'export' when dirs.length >= 3 => exportTemplates(
          dirs.first,
          dirs.skip(1).toList(),
          Directory(opts.option('out')!),
          choose: choose,
        ),
        _ => throw const FormatException(),
      };
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
      if ((report['conflicts'] as List?)?.isNotEmpty == true ||
          report['restored'] == false ||
          (report['tests'] as Map?)?.values.any((code) => code != 0) == true)
        exitCode = 1;
    } on Denied catch (e) {
      stderr.writeln(e.reason);
      exitCode = 2;
    } catch (_) {
      stderr.writeln(
        'Check template roots, origin, version chain, choices and output.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'crash-rehearsal') {
    try {
      if (args.length != 6) throw const FormatException();
      Object? load(String path) =>
          decodeUniqueJson(File(path).readAsStringSync());
      final report = switch (args[1]) {
        'symbolize' => await symbolizeCrash(
          File(args[2]),
          File(args[3]),
          args[5],
          load(args[4]) as Map<String, dynamic>,
        ),
        'reproduce' => reproduceCrash(
          Directory(args[2]),
          args[3],
          args[4],
          load(args[5]) as List,
        ),
        _ => throw const FormatException(),
      };
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    } catch (_) {
      stderr.writeln('Check build, files, input format and SDK.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'soak') {
    try {
      final opts =
          (ArgParser()
                ..addOption('cycles', defaultsTo: '100')
                ..addOption('mib', defaultsTo: '64')
                ..addOption('ms', defaultsTo: '2000')
                ..addFlag('read', negatable: false))
              .parse(args.skip(1));
      int limit(String key) => int.parse(opts.option(key)!);
      final result = await runnerSoak(
        File(opts.rest.single),
        cycles: limit('cycles'),
        mib: limit('mib'),
        ms: limit('ms'),
        read: opts.flag('read'),
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result['passed'] != true) exitCode = 1;
    } catch (_) {
      stderr.writeln('Check log, cycle limits and recovery worker.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'cli-smoke') {
    try {
      if (args.length != 2 || !p.isAbsolute(args.last))
        throw const FormatException();
      final result = await smokeCli(root, File(args.last));
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln(
        'Check the trusted CLI binary, its digest and generator behavior.',
      );
      exitCode = 1;
    }
    return;
  }
  if (args.firstOrNull == 'desktop-session' ||
      args.firstOrNull == 'desktop-bundle') {
    try {
      final report = switch (args) {
        ['desktop-session', ...final rest] => await desktopObservations(rest),
        [
          'desktop-bundle',
          'linux',
          final bundle,
          final executable,
          final desktop,
        ] =>
          await inspectLinuxDesktop(
            Directory(bundle),
            executable,
            File(desktop),
          ),
        ['desktop-bundle', 'entitlements', final plist] => desktopEntitlements(
          File(plist),
        ),
        _ => throw const FormatException(),
      };
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
      if (report['passed'] == false) exitCode = 1;
    } catch (_) {
      stderr.writeln('Check the desktop profile, file, tools and evidence.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'evidence-handoff') {
    try {
      if (args.length != 4 && args.length != 5) throw const FormatException();
      final report = await stageEvidence(
        Directory(args[1]),
        decodeUniqueJson(await File(args[2]).readAsString()) as RowData,
        Directory(args[3]),
        cache: args.length == 5 ? Directory(args[4]) : null,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    } catch (_) {
      stderr.writeln('Check plan, shared files and destination folders.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'api-fixture' || args.firstOrNull == 'sync-fixture') {
    try {
      await runLoopbackFixture(args);
    } catch (_) {
      stderr.writeln('Check the local fixture, port and arguments.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'package-check') {
    try {
      if (args.length != 5 || args.last != '--trusted')
        throw const FormatException();
      final result = await inspectPackage(
        Directory(args[1]),
        args[2],
        args[3],
        trusted: true,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
      if (result['passed'] != true) exitCode = 1;
    } catch (_) {
      stderr.writeln(
        'Check Git status, Dart version, package and offline cache.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'restore-board') {
    try {
      final parser = ArgParser()
        ..addOption('profile', mandatory: true)
        ..addOption('file', mandatory: true)
        ..addOption('sha256', mandatory: true)
        ..addFlag('confirm-restore', negatable: false);
      final opts = parser.parse(args.skip(1));
      if (opts.rest.isNotEmpty) throw const FormatException();
      final confirmed = opts.flag('confirm-restore');
      final result = await restoreOfflineBoard(
        root,
        Directory(opts.option('profile')!),
        opts.option('file')!,
        opts.option('sha256')!,
        confirm: confirmed,
      );
      stdout.writeln(
        "Trial passed · ${result['tasks']} Tasks · ${result['comments']} Comments",
      );
      if (confirmed) {
        stdout.writeln(
          "Restoration. New registration. Backslide copy ${result['safety']}",
        );
      } else {
        stdout.writeln("Sample only. Add --confirm-restore to restore.");
      }
    } catch (_) {
      stderr.writeln(
        'Restoration refused. Check profile, backup and checksum.',
      );
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'device') {
    try {
      stdout.writeln(jsonEncode(await deviceCommand(args.skip(1).toList())));
    } catch (_) {
      stderr.writeln('Check the request, checkout and isolated device.');
      exitCode = 2;
    }
    return;
  }
  if (args.firstOrNull == 'order') {
    try {
      if (!validOrderArgs(args.sublist(1))) throw const FormatException();
      final result = readOrderFile(
        root,
        state,
        args[2],
        plan: args[1] == 'plan',
        board: args.contains('--board'),
        dartFactory: args.contains('--reference')
            ? false
            : args.contains('--dart-engine')
            ? true
            : null,
      );
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    } catch (_) {
      stderr.writeln(
        'Order void or project, checksum or board version do not match.',
      );
      exitCode = 2;
    }
    return;
  }
  final interactive = args.isNotEmpty && args.first == 'access';
  if (interactive &&
      args.elementAtOrNull(1) == 'rename-admin' &&
      !File(p.join(state.path, 'board.sqlite3')).existsSync()) {
    stderr.writeln('No account database in the selected profile');
    exitCode = 2;
    return;
  }
  final AutomationConfig automation;
  try {
    automation = AutomationConfig.environment(env);
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 2;
    return;
  }
  final app = await Dashboard.open(
    root,
    state,
    desktopMode: args.firstOrNull == 'desktop',
    container: args.contains('--container'),
    automation: automation,
    dartFactory: true,
    // Disposable checks run without GitHub. Installed apps never set this.
    githubSignIn: env['FACTORY_LOCAL_SIGN_IN'] != '1',
    web: web.existsSync() ? web : null,
    reports: env['FACTORY_RUNS'] == null
        ? null
        : Directory(env['FACTORY_RUNS']!),
  );
  try {
    switch (portable == null
        ? args
        : [
            'serve',
            if (portable.port == 0)
              '--ephemeral'
            else ...[
              '--port',
              '${portable.port}',
            ],
          ]) {
      case ['access', 'init-admin', _] when app.signIn != null:
        throw const FormatException(
          'No password is needed. Open the dashboard and sign in with GitHub.',
        );
      case ['access', 'init-admin', final name]:
        final first = password('Password (15–256 Characters): ');
        if (first != password('Retry: '))
          throw const FormatException('Passwords do not match');
        await app.access.bootstrap(name, first);
        stdout.writeln('Administrator created.');
      case ['access', 'link-github', final name, final login]:
        final created = await app.access.linkGithub(name, login);
        stdout.writeln(
          created
              ? 'Administrator $name created. Sign in on the dashboard as GitHub user $login.'
              : 'Account $name linked. Sign in on the dashboard as GitHub user $login.',
        );
      case ['access', 'rename-admin', final old, final name]:
        await app.access.renameAdmin(old, name);
        stdout.writeln('Administrator renamed to $name. Please sign in again.');
      case ['pilot', final action, final manifest]
          when ['refresh', 'evidence'].contains(action):
        try {
          final result = await Pilot(app).refresh(File(manifest));
          stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
          if (action == 'evidence' && result['complete'] != true) exitCode = 2;
        } catch (e) {
          stderr.writeln('Pilot test blocked: $e');
          exitCode = 1;
        }
      case ['tasks', ...final options]:
        exitCode = await TaskCommands(app.board).run(
          options,
          (data) =>
              stdout.writeln(const JsonEncoder.withIndent('  ').convert(data)),
          stderr.writeln,
        );
      case ['desktop']:
        await app.operations.recover();
        app.security.start();
        app.startSampling(0);
        await desktop(app);
      case ['serve', ...final options]:
        final (:port, :container) = serveOptions(options);
        final github = app.signIn;
        if (container && github == null) {
          await containerAccount(
            app.access,
            interactive: supportsSecretInput(stdin),
            prompt: password,
            show: stdout.writeln,
          );
        }
        final host = container
            ? InternetAddress.anyIPv4
            : InternetAddress.loopbackIPv4;
        final server = await HttpServer.bind(host, port);
        final boundPort = server.port;
        try {
          File? plan;
          if (portable != null) {
            plan = portable.manifest(root);
            if (github == null)
              await portableAccount(
                app.access,
                secret: password,
                show: stdout.writeln,
              );
          }
          await github?.start();
          io.serveRequests(server, app.handler(boundPort));
          await app.operations.recover();
          app.security.start();
          app.startSampling(boundPort);
          if (portable == null)
            stderr.writeln('Dashboard http://127.0.0.1:$boundPort');
          final done = Completer<void>();
          final signals = [
            for (final signal in [
              ProcessSignal.sigint,
              if (!Platform.isWindows) ProcessSignal.sigterm,
            ])
              signal.watch().listen((_) {
                if (!done.isCompleted) done.complete();
              }),
          ];
          final welcome = portable == null
              ? null
              : portable.welcome(app, plan!, boundPort);
          await done.future;
          for (final sub in signals) {
            await sub.cancel();
          }
          await welcome;
        } finally {
          await server.close(force: true);
        }
      default:
        throw const FormatException(
          'factory_server health | serve [--port PORT] [--container] | serve --ephemeral | desktop | tasks COMMAND | access init-admin NAME | access rename-admin OLD NEW | access link-github NAME GITHUB_USER',
        );
    }
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 2;
  } finally {
    await app.close();
  }
}

({int port, bool container}) serveOptions(List<String> args) {
  final options = args.toList();
  final container = options.remove('--container');
  if (!container && options.length == 1 && options.single == '--ephemeral') {
    return (port: 0, container: false);
  }
  final port = switch (options) {
    [] => 8765,
    ['--port', final value] => int.tryParse(value),
    _ => null,
  };
  if (port == null || port < 1 || port > 65535) {
    throw const FormatException('Invalid port');
  }
  return (port: port, container: container);
}
