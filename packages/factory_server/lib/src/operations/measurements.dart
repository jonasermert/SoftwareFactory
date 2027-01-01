part of '../../factory_server.dart';

final _profiles = [
  for (final width in [320, 1200])
    for (final scale in [1, 2])
      for (final theme in ['light', 'dark'])
        for (final orientation in ['portrait', 'landscape'])
          '$width · $scale · $theme · $orientation',
];
List<String> scanLayout(List nodes) {
  final issues = <String>[];
  num last = -1;
  for (final row in nodes) {
    final key = _safeLabel(row['location']);
    if (row['overflow']) issues.add('$key · Overflow');
    if (row['interactive']) {
      if (row['label'].trim().isEmpty) issues.add('$key · Label missing');
      if (min<num>(row['width'], row['height']) < 48)
        issues.add('$key · Operating surface under 48 dp');
      if (row['focus'] <= last) issues.add('$key · Checking focus order');
      last = row['focus'];
    }
  }
  return issues;
}

const _metrics = ['coldMs', 'frameMs', 'memoryMiB'];
RowData? measurementStats(List values, int warm) {
  _allowed(warm >= 0 && warm <= values.length);
  final sample = values.skip(warm).cast<num>().sorted();
  _allowed(sample.every((x) => x.isFinite && x >= 0));
  final n = sample.length;
  if (n < 3) return null;
  final mean = sample.map((v) => v / n).sum;
  final variance = sample.map((v) => pow(v - mean, 2) / n).sum;
  return {
    'n': n,
    'median': n.isOdd
        ? sample[n ~/ 2]
        : (sample[n ~/ 2 - 1] + sample[n ~/ 2]) / 2,
    'p95': sample[(.95 * n).ceil() - 1],
    'deviation': double.parse(sqrt(variance).toStringAsFixed(3)),
  };
}

RowData _measurement(RowData row) {
  _allowed(
    ['profile', 'release'].contains(row['mode']) &&
        ['hardware', 'emulator'].contains(row['deviceKind']),
  );
  _sha(row['commit']);
  return {
    'profile': {
      for (final k in ['scenario', 'mode', 'deviceKind', 'device', 'method'])
        k: _safeLabel(row[k]),
    },
    'head': row['commit'],
    'warmup': row['warmup'],
    'metrics': {
      for (final k in _metrics)
        k: reports.populated(row[k])
            ? measurementStats(row[k], row['warmup'])
            : null,
    },
  };
}

List<String> _compareMetrics(RowData base, RowData current, RowData limits) {
  if (!const DeepCollectionEquality().equals(
        base['profile'],
        current['profile'],
      ) ||
      base['warmup'] != current['warmup']) {
    return ['Non-comparable environment'];
  }
  final result = <String>[];
  for (final key in _metrics) {
    final before = base['metrics'][key], after = current['metrics'][key];
    if (before == null || after == null) {
      result.add('$key · Too few measurements');
      continue;
    }
    final num delta = after['p95'] - before['p95'];
    final change = "${delta.isNegative ? '' : '+'}${delta.toStringAsFixed(2)}";
    result.add(
      "$key · n=${after['n']} · Median ${after['median']} · σ ${after['deviation']} · p95 ${after['p95']} · Δ $change · Limit ${limits[key]} · ${after['p95'] > limits[key] ? 'Exceeding' : 'eingehalten'}",
    );
  }
  return result;
}

extension _Measurements on _OperationsPage {
  Future<List<RowData>> layoutProfiles() async {
    final head = app.links().containsKey(project)
        ? await app.checkoutHead(project)
        : null;
    if (head == null) return [_card('No confirmed commit', [])];
    final cards = <RowData>[];
    if (operator)
      cards.add(
        _card(
          'Layout profiles',
          ['Width · Text factor · Colour scheme · Alignment'],
          actions: [
            _choice('Testing for measurement', 'scan', '', {
              'Profile': _profiles,
              'Enter JSON': '{"nodes":[{"location":"Login","interactive":true,"width":44,"height":48,"label":"","focus":1,"overflow":true}]}',
            }),
            _choice('Documentation of keyboard', 'keyboard', '', {
              'Profile': _profiles,
              'Result': 'Tab Order and Focus',
            }),
            _choice('Documentation of screen readers', 'manual', '', {
              'Profile': _profiles,
              'Result': 'Manual observation',
            }),
          ],
        ),
      );
    if (['scan', 'manual', 'keyboard'].contains(op)) {
      final String label = fields['Profile'];
      _allowed(_profiles.contains(label));
      if (op == 'scan') {
        final nodes = objectField()['nodes'] as List;
        _allowed(nodes.isNotEmpty);
        await save('layout', head + label, scanLayout(nodes));
      } else {
        final String result = fields['Result'];
        _allowed(result.trim().isNotEmpty);
        await save(
          op == 'keyboard' ? 'keyboard' : 'reader',
          head + label,
          String.fromCharCodes(result.runes.take(500)),
        );
      }
    }
    for (final label in _profiles) {
      final List? findings = await stored('layout', head + label);
      final keyboard = await stored('keyboard', head + label) ?? 'Open',
          manual = await stored('reader', head + label) ?? 'Open';
      final actions = <RowData>[];
      for (final issue in findings ?? []) {
        final key = _orderHash([label, head, issue]);
        if (op == 'add' && ref == key)
          await _link(key, issue, '$label · $head');
        if (operator && await linked(key) == null)
          actions.add(_choice('Creating a task · $issue', 'add', key));
      }
      cards.add(
        _report(
          label,
          {
            'commit': head,
            'profile': label,
            'findings': findings,
            'screenreader': manual,
            'keyboard': keyboard,
          },
          [
            "Automatic · ${findings?.length ?? 'Open'}",
            ...?findings,
            'Keyboard · $keyboard',
            'Screen readers · $manual',
          ],
          actions: actions,
        ),
      );
    }
    return cards;
  }

  Future<List<RowData>> measurements() async {
    final cards = <RowData>[];
    if (operator)
      cards.add(
        _card(
          'Import of measurement',
          ['At least three values after the warm-up period.'],
          actions: [
            _choice('Comparisons', 'compare', '', {
              'Enter JSON': 'base, current, limits',
            }),
          ],
        ),
      );
    if (op == 'compare') {
      final raw = objectField(),
          base = _measurement(raw['base']),
          current = _measurement(raw['current']);
      final limits = raw['limits'] as RowData;
      _allowed(
        _keys(limits, _metrics.toSet()) &&
            limits.values.every((v) => v is num && v >= 0 && v <= 1000000000),
      );
      await save('metrics', _orderHash(current), {
        'base': base,
        'current': current,
        'limits': limits,
      });
    }
    for (final row in await all('metrics')) {
      final current = row['current'] as RowData;
      final profile = (current['profile'] as Map).entries
          .map((e) => "'${e.key}': '${e.value}'")
          .join(', ');
      cards.add(
        _report(current['head'], row, [
          '{$profile}',
          "Warm-up phase · ${current['warmup']}",
          ..._compareMetrics(row['base'], current, row['limits']),
        ]),
      );
    }
    return cards;
  }
}

(int?, double?, int?) androidSample(String start, String mem, String frames) {
  int? read(String regex, String source) {
    final value = RegExp(regex).firstMatch(source)?[1];
    return value == null ? null : int.parse(value);
  }

  final ram = read(r'TOTAL PSS:\s*(\d+)', mem);
  return (
    read(r'TotalTime:\s*(\d+)', start),
    ram == null ? null : ram / 1024,
    read(r'95th percentile:\s*(\d+)ms', frames),
  );
}

typedef AdbProbe = Future<String> Function(List<String> args);
Future<String> _adbProbe(
  List<String> args, {
  Duration timeout = const Duration(minutes: 1),
}) async {
  final tool = _tool(Platform.isWindows ? 'adb.exe' : 'adb');
  _allowed(tool != null);
  final output = StringBuffer();
  final runner = LocalProcesses(
    (text, {required isError}) {
      if (!isError) output.write(text);
    },
    environment: checkEnvironment(Platform.environment),
    inherit: false,
  );
  final code = await runner.run(
    Command('.', [tool!, ...args]),
    Directory.current,
    timeout,
    Cancellation(),
  );
  _allowed(code == 0);
  return output.toString();
}

Future<RowData> collectAndroid(
  List<String> args, {
  AdbProbe? probe,
  Future<void> Function()? settle,
}) async {
  final options =
      (ArgParser()
            ..addOption('approved-test-device', mandatory: true)
            ..addOption('samples', defaultsTo: '5'))
          .parse(args);
  final [component, commit, mode, alias, scenario] = options.rest;
  final device = options.option('approved-test-device')!,
      samples = int.parse(options.option('samples')!);
  _allowed(
    RegExp(r'^[a-zA-Z][\w.]+/[\w.]+$').hasMatch(component) &&
        samples >= 4 &&
        samples <= 30,
  );
  _allowed(RegExp(r'^[a-zA-Z0-9._:][a-zA-Z0-9._:-]*$').hasMatch(device));
  final package = component.split('/').first;
  Future<String> adb(List<String> command) =>
      (probe ?? _adbProbe)(['-s', device, 'shell', ...command]);
  final emulator = (await adb(['getprop', 'ro.kernel.qemu'])).trim() == '1';
  final result = <String, dynamic>{
    'deviceKind': emulator ? 'emulator' : 'hardware',
    'device': _safeLabel(alias),
    'scenario': _safeLabel(scenario),
    'method': 'Android TotalTime PSS gfxinfo-p95',
    'mode': mode,
    'commit': commit,
    'warmup': 1,
  };
  _measurement(result);
  final times = <int?>[], memory = <double?>[], percentiles = <int?>[];
  for (int i = 0; i < samples; i++) {
    final start = await adb(['am', 'start', '-S', '-W', '-n', component]);
    _allowed(start.contains('Status: ok'));
    if (settle == null) {
      await Future<void>.delayed(const Duration(seconds: 2));
    } else {
      await settle();
    }
    final row = androidSample(
      start,
      await adb(['dumpsys', 'meminfo', package]),
      await adb(['dumpsys', 'gfxinfo', package]),
    );
    times.add(row.$1);
    memory.add(row.$2);
    percentiles.add(row.$3);
  }
  return {
    ...result,
    'coldMs': times.contains(null) ? [] : times,
    'memoryMiB': memory.contains(null) ? [] : memory,
    'frameMs': percentiles.contains(null) ? [] : percentiles,
  };
}
