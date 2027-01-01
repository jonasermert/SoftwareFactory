part of '../../lab.dart';

_Map themeTokens(_Map data) {
  final brand = _resolveTokens(data['brand']);
  final _Map spacing = data['spacing'],
      radii = data['radii'],
      fonts = data['fonts'];
  final names = [...spacing.keys, ...radii.keys, ...fonts.keys];
  final identifier = RegExp(r'^[a-z][a-z0-9_]*$');
  _check(
    names.toSet().length == names.length && names.every(identifier.hasMatch),
  );
  _check(_valid([...spacing.values, ...radii.values]));
  final common = [
    for (final e in spacing.entries) '  --spacing-${e.key}: ${e.value}px;',
    for (final e in radii.entries) '  --radius-${e.key}: ${e.value}px;',
  ];
  for (final entry in fonts.entries) {
    final [size, weight] = entry.value as List;
    _check(
      size is num &&
          size.isFinite &&
          size > 0 &&
          weight is int &&
          weight >= 100 &&
          weight <= 900 &&
          weight % 100 == 0,
    );
    common.addAll([
      '  --text-${entry.key}: ${size}px;',
      '  --font-weight-${entry.key}: $weight;',
    ]);
  }
  final output = StringBuffer(_appTokens);
  final css = <String, String>{},
      contrast = <String, _Map>{},
      issues = <String>[];
  for (final mode in ['light', 'dark']) {
    final colors = {
      for (final e in _entries(data['modes'][mode])) e.key: brand[e.value]!,
    };
    _check(colors.keys.every(identifier.hasMatch));
    List<int> rgb(String name) => [
      for (final start in [1, 3, 5])
        int.parse(colors[name]!.substring(start, start + 2), radix: 16),
    ];
    final ratios = contrast[mode] = <String, dynamic>{};
    for (final (role, threshold) in [('text', 4.5), ('focus', 3)]) {
      final ratio = _contrast(rgb(role), rgb('background'), 1);
      ratios[role] = ratio;
      if (ratio < threshold) issues.add('$mode.$role');
    }
    final rules = [
      ...common,
      for (final e in colors.entries) '  --color-${e.key}: ${e.value};',
    ];
    css[mode] = '@theme {\n${rules.join('\n')}\n}';
    String color(String name) => 'Color(0xff${colors[name]!.substring(1)})';
    final [size, weight] = fonts['body'] as List;
    output.writeln();
    output.write("""
ThemeData ${mode}Theme() => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    brightness: Brightness.$mode, seedColor: ${color("accent")},
    primary: ${color("accent")}, surface: ${color("background")}, onSurface: ${color("text")},
  ),
  textTheme: const TextTheme(bodyMedium: TextStyle(fontSize: $size, fontWeight: FontWeight.w$weight)),
  extensions: const [AppTokens(${color("focus")}, ${_jsonText(spacing, sorted: false)}, ${_jsonText(radii, sorted: false)})],
);
""");
  }
  return {
    'revision': _digestJson({
      for (final key in ['brand', 'spacing', 'radii', 'fonts', 'modes'])
        key: data[key],
    }),
    'dart': output.toString(),
    'css': css,
    'contrast': contrast,
    'blocked': issues,
    'states': data['states'] ?? <String, dynamic>{},
    'impacted': _impact(
      data['changed'] ?? [],
      data['uses'] ?? <String, dynamic>{},
    ),
  };
}

_Map reviewSemantics(_Map data) {
  final pages = <_Map>[], issues = <String, Set<String>>{};
  for (final page in data['pages']) {
    final String route = page['route'];
    final List nodes = page['nodes'];
    final aliases = {for (final (i, node) in nodes.indexed) node['id']: i};
    _check(route.isNotEmpty && aliases.length == nodes.length);
    final labels = <(Object?, String), List<int>>{}, public = <_Map>[];
    void mark(String issue) => (issues[issue] ??= <String>{}).add(route);
    for (final (i, node) in nodes.indexed) {
      final role = node['role'];
      _check(
        [
          'button',
          'link',
          'field',
          'password',
          'heading',
          'dialog',
          'text',
          'checkbox',
        ].contains(role),
      );
      final actions = [
        'edit',
        'focus',
        'scroll',
        'tap',
        'toggle',
      ].where((a) => (node['actions'] as List? ?? []).contains(a)).toList();
      public.add({
        'id': i,
        'role': role,
        'actions': actions,
        'enabled': node['enabled'] == true,
      });
      if (actions.contains('tap')) {
        final name = _fold(node['label'] ?? '');
        if (name.isEmpty) {
          mark('missingLabel');
        } else {
          (labels[(node['group'], name)] ??= []).add(i);
        }
      }
    }
    final duplicates = labels.values.where((v) => v.length > 1).toList();
    if (duplicates.isNotEmpty) mark('ambiguousAction');
    List<int> order(String name) => [
      for (final key in page[name]) aliases[key]!,
    ];
    final actual = order('actual'), expected = order('expected');
    if (actual.isEmpty || !_equal.equals(actual, expected)) mark('tabOrder');
    for (final dialog in page['dialogs'] ?? []) {
      final List during = dialog['during'];
      if (during.isEmpty ||
          !(dialog['inside'] as List).toSet().containsAll(during) ||
          dialog['after'] != dialog['opener'] ||
          !aliases.containsKey(dialog['opener']))
        mark('dialogFocus');
    }
    final motion = page['motion'];
    if (_present(motion) &&
        (!_equal.equals(motion['reduced'], motion['normal']) ||
            motion['animated'] != false))
      mark('reducedMotion');
    pages.add({
      'route': route,
      'nodes': public,
      'actual': actual,
      'expected': expected,
      'duplicates': duplicates,
    });
  }
  return {
    'pages': pages,
    'tasks': [
      for (final k in issues.keys.sorted())
        {'cause': k, 'routes': issues[k]!.sorted()},
    ],
  };
}

typedef _FrameScope = (String, String, String, num);

List<_Map> frameBudgets(_Map data) {
  List<num> readings(List raw) {
    _check(raw.isNotEmpty && _valid(raw), 'invalid or missing measurement');
    return raw.cast<num>();
  }

  final groups = <(_FrameScope, String), List<Map<String, num>>>{};
  for (final row in data['runs']) {
    final String device = row['device'],
        scenario = row['scenario'],
        mode = row['mode'],
        commit = row['commit'];
    _check(
      ['cold', 'warm'].contains(mode) && device.isNotEmpty && commit.isNotEmpty,
    );
    final [first, ready, hz] = readings([
      row['firstMs'],
      row['interactiveMs'],
      row['hz'],
    ]);
    final List frames = row['frames'];
    _check(
      first <= ready &&
          hz > 0 &&
          frames.isNotEmpty &&
          frames.every((f) => f is List && f.length == 2),
    );
    final ui = readings([for (final frame in frames) frame[0]]);
    final raster = readings([for (final frame in frames) frame[1]]);
    final memory = readings(row['memory']);
    _check(memory.length >= 11, 'baseline and ten returns required');
    final scope = (device, scenario, mode, hz);
    (groups[(scope, commit)] ??= []).add({
      'first': first,
      'interactive': ready,
      'wait': ready - first,
      'ui': ui.reduce(max),
      'raster': raster.reduce(max),
      'slow': frames.where((f) => max<num>(f[0], f[1]) > 1000 / hz).length,
      'growth': memory[10] - memory[0],
      'cache': readings(row['cache']).reduce(max),
    });
  }
  final previous = <_FrameScope, _Map>{}, result = <_Map>[];
  for (final entry in groups.entries) {
    final (scope, commit) = entry.key;
    final (device, scenario, mode, hz) = scope;
    final samples = entry.value;
    final metrics = <String, _Map>{};
    for (final k in samples.first.keys) {
      final values = [for (final v in samples) v[k]!];
      final mean = values.fold<double>(0, (sum, v) => sum + v / values.length);
      final variance = values.fold<double>(
        0,
        (sum, v) => sum + (v - mean) * (v - mean) / values.length,
      );
      metrics[k] = {'median': _middle(values), 'deviation': sqrt(variance)};
    }
    final _Map limits = data['limits'];
    _check(
      limits.isNotEmpty && limits.keys.every(metrics.containsKey),
      'missing or unknown budget',
    );
    final over = limits.keys
        .where((k) => metrics[k]!['median'] > limits[k])
        .sorted();
    final prior = previous[scope];
    final row = <String, dynamic>{
      'device': device,
      'scenario': scenario,
      'mode': mode,
      'hz': hz,
      'commit': commit,
      'count': samples.length,
      'metrics': metrics,
      'over': over,
      'previous': prior?['commit'],
      'recovered': prior == null ? [] : _diff(prior['over'], over),
    };
    result.add(row);
    previous[scope] = row;
  }
  return result;
}

const _appTokens = r"""import 'package:flutter/material.dart';

@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens(this.focus, this.spacing, this.radii);
  final Color focus;
  final Map<String,double> spacing;
  final Map<String,double> radii;

  @override
  AppTokens copyWith({Color? focus, Map<String,double>? spacing, Map<String,double>? radii}) =>
      AppTokens(focus ?? this.focus, spacing ?? this.spacing, radii ?? this.radii);

  @override
  AppTokens lerp(covariant AppTokens? other, double t) {
    if (other == null) return this;
    final target = t < 0.5 ? this : other;
    return AppTokens(Color.lerp(focus, other.focus, t)!, target.spacing, target.radii);
  }
}
""";
