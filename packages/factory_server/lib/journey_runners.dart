import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:factory_core/factory_core.dart';
import 'package:factory_reports/lab.dart'
    show journeyParity, journeyCriteria, journeyDigest;
import 'package:path/path.dart' as p;

typedef _Row = Map<String, dynamic>;

void _check(bool ok) {
  if (!ok) throw const FormatException('Invalid journey configuration');
}

bool _label(Object? value) =>
    value is String &&
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,95}$').hasMatch(value);

List<int> _read(File file) {
  _check(
    FileSystemEntity.typeSync(file.path, followLinks: false) ==
        FileSystemEntityType.file,
  );
  final input = file.openSync();
  try {
    final bytes = input.readSync(1024 * 1024 + 1);
    _check(bytes.isNotEmpty && bytes.length <= 1024 * 1024);
    return bytes;
  } finally {
    input.closeSync();
  }
}

/// Only the local operator can select executables. Neither a submitted journey
/// nor a worker's reply can add command-line arguments, paths or environment.
Future<_Row> runJourney(
  File plan,
  File fixture,
  List<String> assignments, {
  Duration timeout = const Duration(minutes: 5),
  File? approvals,
}) async {
  final order =
      decodeUniqueJson(utf8.decode(_read(plan)), maxDepth: 12) as _Row;
  final data = approvals == null ? order : _demoPlan(order, approvals);
  final payload = _read(fixture);
  final digest = sha256.convert(payload).toString();
  final targets = data['targets'] as _Row;
  final steps = (data['steps'] as List).cast<_Row>();
  _check(
    data.keys.every(
          {'api', 'commit', 'fixture', 'targets', 'steps', 'runs'}.contains,
        ) &&
        _label(data['api']) &&
        RegExp(r'^[0-9a-f]{40}$').hasMatch(data['commit'] as String) &&
        digest == data['fixture'] &&
        (data['runs'] == null || (data['runs'] as Map).isEmpty) &&
        targets.isNotEmpty &&
        targets.length <= 12 &&
        steps.isNotEmpty &&
        steps.length <= 100,
  );
  final names = <String>{};
  for (final entry in targets.entries) {
    _check(
      _label(entry.key) &&
          entry.value is _Row &&
          entry.value.length == 1 &&
          _label(entry.value['account']),
    );
  }
  for (final step in steps) {
    final actions = step['actions'] as _Row;
    _check(
      _label(step['name']) &&
          names.add(step['name']) &&
          _label(step['expected']) &&
          actions.keys.every(targets.containsKey) &&
          actions.values.every(_label),
    );
  }
  final runs = <String, List<_Row>>{};
  final initial = journeyParity({...data, 'runs': runs});
  final selected = <String, String>{};
  for (final pair in assignments) {
    final index = pair.indexOf('=');
    _check(index > 0);
    final target = pair.substring(0, index);
    final path = pair.substring(index + 1);
    _check(
      targets.containsKey(target) &&
          !selected.containsKey(target) &&
          p.isAbsolute(path) &&
          FileSystemEntity.typeSync(path, followLinks: false) ==
              FileSystemEntityType.file,
    );
    final exe = File(path).resolveSymbolicLinksSync();
    _check(!Platform.isWindows || p.extension(exe).toLowerCase() == '.exe');
    selected[target] = exe;
  }
  _check(selected.isNotEmpty);
  final statuses = <String, String>{
    for (final key in targets.keys)
      key: initial['targets'][key]['state'] == 'unsupported'
          ? 'unsupported'
          : 'unassigned',
  };
  final random = Random.secure();
  Future<void> worker(String target, String executable) async {
    if (statuses[target] == 'unsupported') return;
    final folder = await Directory.systemTemp.createTemp('journey-');
    try {
      final nonce = base64Url.encode(
        List.generate(24, (_) => random.nextInt(256)),
      );
      final binding = {
        'target': target,
        'nonce': nonce,
        'api': data['api'],
        'fixture': digest,
        'commit': data['commit'],
      };
      final input = File(p.join(folder.path, 'request.json'));
      await File(p.join(folder.path, 'fixture.bin'))
          .writeAsBytes(payload, flush: true);
      await input.writeAsString(
        jsonEncode({
          ...binding,
          'account': targets[target]['account'],
          'steps': [
            for (final step in steps)
              {'name': step['name'], 'action': step['actions'][target]},
          ],
        }),
        flush: true,
      );
      final output = <int>[];
      final stop = Cancellation();
      var overflow = false;
      final runner = LocalProcesses(
        (_, {required isError}) {},
        inherit: false,
        environment: {
          for (final key in ['PATH', 'SystemRoot', 'WINDIR', 'LANG', 'LC_ALL'])
            if (Platform.environment[key] != null)
              key: Platform.environment[key]!,
          for (final key in ['HOME', 'USERPROFILE', 'TMP', 'TEMP', 'TMPDIR'])
            key: folder.path,
        },
        onBytes: (bytes, {required isError}) {
          if (isError) return;
          if (output.length + bytes.length > 65536) {
            overflow = true;
            stop.cancel();
          } else if (!overflow) {
            output.addAll(bytes);
          }
        },
      );
      final code = await runner.run(
        Command('.', [executable, input.path]),
        folder,
        timeout,
        stop,
      );
      if (overflow || code != 0) {
        statuses[target] = 'failed';
        return;
      }
      final reply = decodeUniqueJson(utf8.decode(output), maxDepth: 6) as _Row;
      _check(
        reply.length == binding.length + 1 &&
            binding.entries.every((e) => reply[e.key] == e.value),
      );
      final actual = reply['steps'] as List;
      _check(
        actual.length <= 101 &&
            actual.every((s) => s is List && s.length == 2 && s.every(_label)),
      );
      _check(
        sha256
                .convert(_read(File(p.join(folder.path, 'fixture.bin'))))
                .toString() ==
            digest,
      );
      runs[target] = [
        {
          'number': 1,
          'api': data['api'],
          'commit': data['commit'],
          'fixture': digest,
          'steps': actual,
        },
      ];
      statuses[target] = 'received';
    } on TimeoutException {
      statuses[target] = 'timeout';
    } catch (_) {
      statuses[target] = 'failed';
    } finally {
      await folder.delete(recursive: true);
    }
  }

  await Future.wait([for (final e in selected.entries) worker(e.key, e.value)]);
  final result = journeyParity({...data, 'runs': runs});
  return {
    'schema': approvals == null
        ? 'softwarefactory.journey-dispatch.v1'
        : 'softwarefactory.journey-demo.v1',
    if (approvals != null) ...{
      'order': journeyDigest(order),
      'evidence': [
        for (final step in (order['steps'] as List).cast<_Row>())
          {
            'id': step['id'],
            'issues': step['issues'],
            'revision': journeyDigest(step),
            'demonstrated': result['complete'],
          },
      ],
    },
    'api': data['api'],
    'commit': data['commit'],
    'fixture': digest,
    'dispatch': statuses,
    ...result,
  };
}

/// Translate only an externally reviewed order into actions. The operator
/// keeps the approvals separately. A digest identifies content, not a person.
_Row _demoPlan(_Row order, File approvals) {
  final approved =
      decodeUniqueJson(utf8.decode(_read(approvals)), maxDepth: 3) as _Row;
  _check(
    order.length == 2 &&
        order.containsKey('steps') &&
        order.containsKey('issues'),
  );
  final goals = (order['steps'] as List).cast<_Row>();
  _check(
    goals.isNotEmpty && goals.length <= 50 && approved.length == goals.length,
  );
  final issues = <int>{};
  final actions = <_Row>[];
  _Row? scope;
  for (final (index, goal) in goals.indexed) {
    final String id = goal['id'];
    _check(
      _label(id) &&
          id.length <= 86 &&
          goal['position'] == index + 1 &&
          (goal['issues'] as List).every((n) => n is int && n > 0) &&
          approved[id] == journeyDigest(goal),
    );
    issues.addAll((goal['issues'] as List).cast<int>());
    final current = goal['scope'] as _Row;
    _check(
      current.length == 4 &&
          current.keys.every({'api', 'commit', 'fixture', 'targets'}.contains),
    );
    scope ??= current;
    _check(journeyDigest(scope) == journeyDigest(current));
    final examples = (goal['examples'] as List).cast<_Row>();
    _check(examples.length == 2);
    for (final (index, kind) in ['positive', 'negative'].indexed) {
      final example = examples[index];
      final input = example['input'] as _Row;
      final commands = input['actions'] as _Row;
      _check(
        input['case'] == kind &&
            input.length == 2 &&
            example.length == 2 &&
            commands.length == (current['targets'] as Map).length,
      );
      actions.add({
        'name': '$id.$kind',
        'expected': example['output'],
        'actions': commands,
      });
    }
    for (final target in (current['targets'] as Map).keys) {
      _check(
        examples.first['input']['actions'][target] !=
            examples.last['input']['actions'][target],
      );
    }
  }
  final declared = (order['issues'] as List).cast<int>();
  _check(
    declared.length == issues.length &&
        issues.containsAll(declared) &&
        declared.toSet().length == issues.length,
  );
  final check = journeyCriteria({...order, 'approved': approved});
  _check(check['ready'] == true);
  return {...scope!, 'steps': actions};
}
