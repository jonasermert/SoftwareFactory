import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:factory_core/desktop_probe.dart';
import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;

import '../containers/container_inputs.dart';
import '../release/desktop_recovery.dart' show verifiedSafetyCopy;
import '../web/web_manifest.dart' show validWebAsset;
import '../web/web_smoke.dart';

void require(bool ok, String step) {
  if (!ok) throw StateError('Linux transfer failed at $step');
}

void checkArchitecture(File file, String arch) {
  final stream = file.openSync();
  try {
    checkDockerLibrary(stream.readSync(64), arch);
  } finally {
    stream.closeSync();
  }
}

const baseline = {'project': 'demobooks', 'title': 'Baseline München'};
const firstComment = 'Geprüft · ÄÖÜ';
const armComment = 'Übernahme ARM64';
const _filters = {
  'project': 'demobooks',
  'milestone': '',
  'sort': 'due',
  'priority': '',
  'search': 'München',
  'agent': '',
  'archive': false,
  'overdue': false,
  'blocked': false,
};

/// Bind every persisted board field, including event IDs and timestamps.
/// Session IDs and runtime diagnostics change at each process boundary.
String transferDigest(Map snapshot) {
  const keys = ['tasks', 'views', 'milestones'];
  require(keys.every((key) => snapshot[key] is List), 'board sections');
  return orderHash({for (final key in keys) key: snapshot[key]});
}

/// Compare logical rows, not file sizes or SQLite page layout. In particular
/// a restore that only removes the second card must not count as a rollback.
void verifyTransfer(
  Map snapshot,
  int id, {
  required bool afterArmWrite,
  int? armId,
  String? expected,
}) {
  final rows = snapshot['tasks'] as List;
  final titles = {baseline['title']!, if (afterArmWrite) 'ARM64'};
  require(
    rows.length == titles.length &&
        rows.map((r) => r['title']).toSet().containsAll(titles) &&
        rows.every((r) => r['project'] == baseline['project']),
    'persisted tasks',
  );
  if (afterArmWrite) {
    final second = rows.singleWhere((r) => r['title'] == 'ARM64');
    final history = second['events'];
    require(
      second['id'] is int &&
          second['id'] > 0 &&
          second['id'] != id &&
          (armId == null || second['id'] == armId) &&
          second['revision'] == 1 &&
          second['state'] == 'todo' &&
          history is List &&
          history.length == 1 &&
          history.single['kind'] == 'created' &&
          history.single['message'] == 'Task created',
      'ARM card identity and creation',
    );
  }
  final card = rows.singleWhere((r) => r['title'] == baseline['title']);
  final events = card['events'] as List;
  final messages = [if (afterArmWrite) armComment, firstComment];
  require(
    card['id'] == id &&
        card['state'] == 'todo' &&
        card['archived'] == false &&
        card['revision'] == messages.length + 1 &&
        card['due'] == '2028-02-29' &&
        card['labels'].length == 1 &&
        card['labels'].single == 'Übergabe' &&
        card['checklist'].length == 1 &&
        card['checklist'].single['title'] == 'Daten prüfen' &&
        card['checklist'].single['done'] == true,
    'card identity, revision and details',
  );
  require(
    events.length == messages.length + 1 &&
        events.last['kind'] == 'created' &&
        events.last['message'] == 'Task created' &&
        messages.indexed.every(
          (entry) =>
              events[entry.$1]['kind'] == 'comment' &&
              events[entry.$1]['message'] == entry.$2,
        ),
    'ordered history',
  );
  if (expected != null) {
    require(transferDigest(snapshot) == expected, 'complete saved board');
  }
}

/// Only report capability names. The full doctor response includes host paths.
void verifyTransferDoctor(String arch, int exitCode, String output) {
  Object? report;
  try {
    report = jsonDecode(output);
  } on FormatException {
    throw StateError('Linux transfer failed at $arch doctor output');
  }
  if (report is! Map)
    throw StateError('Linux transfer failed at $arch doctor output');
  final runtime = arch == 'arm64' ? 'linux_arm64' : 'linux_x64';
  final version = report['dart'];
  final failed = [
    for (final check in ['git', 'flutter', 'workspace', 'sqlite3', 'fts5'])
      if (report[check] != true) check,
    if (version is! String || !version.contains('"$runtime"')) 'Dart $runtime',
  ];
  require(failed.isEmpty, '$arch doctor (${failed.join(', ')})');
  require(exitCode == 0 && report['passed'] == true, '$arch doctor status');
}

Future<void> _webTransfer(
  List<String> command,
  Directory root,
  Directory profile,
  String manifest,
  String password,
  void Function(Map) verify,
) async {
  final child = await Process.start(
    command.first,
    [...command.skip(1), 'serve', '--ephemeral'],
    workingDirectory: profile.path,
    includeParentEnvironment: false,
    environment: {
      ...checkoutEnvironment(Platform.environment),
      'FACTORY_ROOT': root.path,
      'FACTORY_LOCAL_SIGN_IN': '1',
      'FACTORY_STATE': profile.path,
    },
  );
  final output = child.stdout.drain<void>();
  final listening = Completer<int?>();
  final marker = RegExp(r'^Dashboard http://127\.0\.0\.1:([1-9][0-9]{0,4})$');
  final errors = child.stderr
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(
        (line) {
          final match = marker.firstMatch(line);
          if (match != null && !listening.isCompleted) {
            listening.complete(int.parse(match[1]!));
          }
        },
        onDone: () {
          if (!listening.isCompleted) {
            listening.complete(null);
          }
        },
        onError: (Object _) {
          if (!listening.isCompleted) listening.complete(null);
        },
      );
  WebProbe? web;
  late int code;
  try {
    await child.stdin.close();
    final port = await listening.future.timeout(const Duration(seconds: 45));
    require(port != null, 'server terminated before listening');
    web = WebProbe(port!);
    await web.smoke(expectedManifest: manifest);
    await web.login(password);
    verify(await web.snapshot());
  } finally {
    web?.close();
    child.kill(ProcessSignal.sigterm);
    code = await child.exitCode.timeout(
      const Duration(seconds: 15),
      onTimeout: () async {
        child.kill(ProcessSignal.sigkill);
        await child.exitCode;
        return -1;
      },
    );
    await errors.cancel();
    await output;
  }
  require(code == 0, 'server shutdown');
}

/// Use trusted builds from one clean checkout. The cross-compiler packages a
/// host launcher even for arm64, so stage the target launcher just as Docker
/// does. Never modify the source bundles or open the operator's database.
Future<void> main(List<String> args) async {
  final web = args.length == 5 && args.last == '--web';
  if (!Platform.isLinux || (args.length != 4 && !web)) {
    throw const FormatException(
      'CHECKOUT QEMU_AARCH64 ARM64_SYSROOT ARM64_DARTCLIRUNTIME [--web]',
    );
  }
  final root = Directory(args.first).absolute;
  final qemu = File(args[1]).absolute;
  final sysroot = Directory(args[2]).absolute;
  final runtime = File(args[3]).absolute;
  checkArchitecture(runtime, 'arm64');
  final head = await Process.run('git', [
    'rev-parse',
    'HEAD',
  ], workingDirectory: root.path);
  final status = await Process.run('git', [
    'status',
    '--porcelain',
  ], workingDirectory: root.path);
  require(
    status.exitCode == 0 && status.stdout.toString().isEmpty,
    'clean checkout',
  );
  final revision = head.stdout.toString().trim();
  require(
    head.exitCode == 0 && RegExp(r'^[a-f0-9]{40}$').hasMatch(revision),
    'revision',
  );
  final temp = await Directory.systemTemp.createTemp('factory-architecture-');
  try {
    final commands = <String, List<String>>{};
    final manifests = <String, String>{};
    final profile = Directory(p.join(temp.path, 'state'))..createSync();
    for (final arch in ['amd64', 'arm64']) {
      final target = p.join(temp.path, arch);
      final source = p.join(root.path, '.factory', 'server-$arch');
      require(
        File(p.join(source, 'factory-commit.txt')).readAsStringSync() ==
            revision,
        '$arch revision',
      );
      final bin = Directory(p.join(target, 'bin'))..createSync(recursive: true);
      final lib = Directory(p.join(target, 'lib'))..createSync();
      final launcher = arch == 'amd64'
          ? File(p.join(source, 'bundle', 'bin', 'factory_server'))
          : runtime;
      checkArchitecture(launcher, arch);
      final exe = launcher.copySync(p.join(bin.path, 'factory_server'));
      for (final name in containerLibraries) {
        final library = File(p.join(source, 'bundle', 'lib', name));
        checkArchitecture(library, arch);
        library.copySync(p.join(lib.path, name));
      }
      final manifest = File(p.join(source, 'web-version.json'))
          .readAsStringSync();
      manifests[arch] = manifest;
      final recorded = File(p.join(source, 'inputs-$arch.sha256'))
          .readAsStringSync();
      require(
        recorded ==
            await preparedChecksums(root, lib, arch, revision, manifest),
        '$arch staged input checksums',
      );
      final command = commands[arch] = [
        if (arch == 'arm64') ...[qemu.path, '-L', sysroot.path],
        exe.path,
      ];
      final result = await Process.run(
        command.first,
        [...command.skip(1), 'doctor'],
        includeParentEnvironment: false,
        workingDirectory: temp.path,
        environment: {
          ...checkoutEnvironment(Platform.environment),
          'FACTORY_ROOT': root.path,
          'FACTORY_LOCAL_SIGN_IN': '1',
          'FACTORY_STATE': profile.path,
        },
      );
      verifyTransferDoctor(arch, result.exitCode, result.stdout as String);
      stdout.writeln('$arch runtime, SQLite and FTS5 passed');
    }
    final random = Random.secure();
    final admin = {
      'name': 'admin',
      'password': base64Url.encode(
        List.generate(32, (_) => random.nextInt(256)),
      ),
    };
    Future<void> run(
      String arch,
      Future<void> Function(DesktopProbe) exercise,
    ) async {
      final pipe = await DesktopProbe.launch(
        [...commands[arch]!, 'desktop'],
        profile,
        root: root,
        timeout: const Duration(minutes: 2),
      );
      try {
        await exercise(pipe);
      } finally {
        await pipe.close();
      }
    }

    late int cardId, armId, viewId, viewRevision;
    late String original, updated;
    Map editView() => {
      'action': 'saveView',
      'view': viewId,
      'revision': viewRevision,
      'name': 'Übergabe ARM64',
      'filters': {..._filters, 'search': 'ARM64', 'sort': 'oldest'},
    };
    late String safety;
    late String backup;
    await run('amd64', (pipe) async {
      await pipe.expectStatus('snapshot', 401);
      await pipe.call('setup', admin);
      final created = await pipe.call('tasks', {
        ...baseline,
        'due': '2028-02-29',
        'labels': ['Übergabe'],
        'checklist': [
          {'title': 'Daten prüfen', 'done': true},
        ],
      });
      cardId = created['tasks'].single['id'] as int;
      await pipe.call('tasks', {
        'id': cardId,
        'revision': 1,
        'comment': firstComment,
      });
      final saved = await pipe.call('tasks', {
        'action': 'saveView',
        'view': null,
        'revision': null,
        'name': 'Übergabe AMD64',
        'filters': _filters,
      });
      final view = saved['views'].single;
      viewId = view['id'];
      final selected = await pipe.call('tasks', {
        'action': 'defaultView',
        'view': viewId,
        'revision': view['revision'],
      });
      final start = selected['views'].single;
      viewRevision = start['revision'];
      require(
        start['id'] == viewId &&
            start['startup'] == true &&
            start['name'] == 'Übergabe AMD64' &&
            orderHash(start['filters']) == orderHash(_filters),
        'startup view',
      );
      original = transferDigest(selected);
      verifyTransfer(
        await pipe.call('snapshot'),
        cardId,
        afterArmWrite: false,
        expected: original,
      );
      final info = await pipe.call('storage', {'action': 'backup'});
      require(info['integrity'] == true, 'manual backup');
      backup = (info['backups'] as List).singleWhere(
        (r) => r['file'].startsWith('manual-'),
      )['file'];
    });
    Future<void> login(DesktopProbe pipe, {required bool afterArmWrite}) async {
      await pipe.expectStatus('snapshot', 401);
      await pipe.call('login', admin);
      verifyTransfer(
        await pipe.call('snapshot'),
        cardId,
        afterArmWrite: afterArmWrite,
        armId: afterArmWrite ? armId : null,
        expected: afterArmWrite ? updated : original,
      );
    }

    await run('arm64', (pipe) async {
      await login(pipe, afterArmWrite: false);
      await pipe.call('tasks', {
        'id': cardId,
        'revision': 2,
        'comment': armComment,
      });
      final created = await pipe.call('tasks', {...baseline, 'title': 'ARM64'});
      armId =
          (created['tasks'] as List).singleWhere(
                (r) => r['title'] == 'ARM64',
              )['id']
              as int;
      verifyTransfer(created, cardId, afterArmWrite: true, armId: armId);
      final changed = await pipe.call('tasks', editView());
      final view = changed['views'].single;
      require(
        view['id'] == viewId &&
            view['revision'] == viewRevision + 1 &&
            view['name'] == editView()['name'] &&
            view['startup'] == true &&
            orderHash(view['filters']) == orderHash(editView()['filters']) &&
            orderHash(changed['tasks']) == orderHash(created['tasks']),
        'ARM view revision',
      );
      updated = transferDigest(changed);
    });
    await run('amd64', (pipe) async {
      await login(pipe, afterArmWrite: true);
      await pipe.expectStatus('tasks', 409, editView());
      await pipe.expectStatus('tasks', 409, {
        'id': cardId,
        'revision': 2,
        'comment': 'stale',
      });
      verifyTransfer(
        await pipe.call('snapshot'),
        cardId,
        afterArmWrite: true,
        armId: armId,
        expected: updated,
      );
      final request = {'action': 'restore', 'file': backup};
      await pipe.expectStatus('storage', 400, request);
      verifyTransfer(
        await pipe.call('snapshot'),
        cardId,
        afterArmWrite: true,
        armId: armId,
        expected: updated,
      );
      final restored = await pipe.call('storage', {
        ...request,
        'confirm': true,
      });
      safety = await verifiedSafetyCopy(profile, restored);
      await pipe.expectStatus('snapshot', 401);
    });
    await run('arm64', (pipe) async {
      await login(pipe, afterArmWrite: false);
      // The safety copy was written by AMD64 before the rollback. ARM64
      // must be able to undo that rollback without losing its own card.
      final restored = await pipe.call('storage', {
        'action': 'restore',
        'file': safety,
        'confirm': true,
      });
      final redo = await verifiedSafetyCopy(profile, restored);
      require(redo != safety, 'distinct safety receipts');
      await pipe.expectStatus('snapshot', 401);
    });
    await run('amd64', (pipe) => login(pipe, afterArmWrite: true));
    if (web) {
      const assets = 'apps/factory_dashboard/build/dart-web';
      final staged = Directory(p.join(temp.path, 'web-root'))..createSync();
      final manifest = manifests['amd64']!;
      require(manifest == manifests['arm64'], 'same prepared web build');
      final hashes = (decodeUniqueJson(manifest) as Map)['hashes'] as Map;
      final names = hashes.keys.cast<String>();
      require(names.every(validWebAsset), 'prepared asset names');
      final resources = await containerResources(root);
      final paths = [
        'VERSION',
        ...resources.keys,
        for (final name in names) '$assets/$name',
      ];
      for (final name in paths) {
        final file = File(p.join(staged.path, name));
        file.parent.createSync(recursive: true);
        File(p.join(root.path, name)).copySync(file.path);
      }
      File(p.join(staged.path, 'factory-commit.txt'))
          .writeAsStringSync(revision);
      File(p.join(staged.path, assets, 'version.json'))
          .writeAsStringSync(manifest);
      for (final arch in ['amd64', 'arm64']) {
        await _webTransfer(
          commands[arch]!,
          staged,
          profile,
          manifest,
          admin['password']!,
          (snapshot) => verifyTransfer(
            snapshot,
            cardId,
            afterArmWrite: true,
            armId: armId,
            expected: updated,
          ),
        );
        stdout.writeln(
          '$arch served the prepared app and verified the restored board',
        );
      }
    }
    stdout.writeln(
      '$revision · native AMD64 and emulated ARM64 passed the shared profile, restart, restore and undo checks',
    );
  } finally {
    await temp.delete(recursive: true);
  }
}
