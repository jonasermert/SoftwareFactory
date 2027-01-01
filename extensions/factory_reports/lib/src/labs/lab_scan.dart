part of '../../lab.dart';

_Map _missing(_Map base, _Map translated, _Map fallback) {
  List keys(_Map data) => data.keys.where((k) => !k.startsWith('@')).toList();
  final absent = _diff(keys(base), keys(translated));
  return {
    'missing': _diff(absent, keys(fallback)),
    'inherited': _intersection(absent, keys(fallback)),
    'extra': _diff(keys(translated), keys(base)),
  };
}

List _placeholders(_Map base, _Map target) {
  _Map parameters(_Map data) => {
    for (final e in data.entries)
      if (e.key.startsWith('@') && e.value is Map)
        for (final param in _entries(e.value['placeholders'] ?? {}))
          '${e.key}.${param.key}': param.value['type'],
  };
  final a = parameters(base), b = parameters(target);
  return {...a.keys, ...b.keys}
      .where((k) => !a.containsKey(k) || !b.containsKey(k) || a[k] != b[k])
      .sorted();
}

final _pluralKey = RegExp(r',\s*plural\s*,');
List _missingPlural(_Map arb) => [
  for (final e in arb.entries)
    if (e.value is String &&
        _pluralKey.hasMatch(e.value) &&
        !RegExp(r'\bother\s*\{').hasMatch(e.value))
      e.key,
];
final _visible = RegExp(
  r'''(?:\bText\(\s*|\b(?:labelText|tooltip):\s*)['"]([^'"]+)['"]''',
);
List _literals(String source) => [
  for (final (i, line) in _lines(source).indexed)
    if (_visible.firstMatch(line) case final match?) [i + 1, match[1]],
];

_Map _openApi(_Map spec) {
  final refs = <String>{};
  void walk(dynamic value) {
    if (value is Map) {
      if (value.containsKey(r'$ref')) {
        refs.add(value[r'$ref']);
        _check(refs.length <= 512);
      }
      value.values.forEach(walk);
    } else if (value is List) {
      value.forEach(walk);
    }
  }

  walk(spec);
  dynamic resolve(String current) {
    final seen = <String>{};
    while (current.startsWith('#/')) {
      if (seen.contains(current)) return 'cycle';
      if (seen.length >= 32) return 'depth';
      seen.add(current);
      dynamic node = spec;
      for (final part in current.substring(2).split('/')) {
        final key = part.replaceAll('~1', '/').replaceAll('~0', '~');
        if (node is Map && node.containsKey(key)) {
          node = node[key];
        } else if (node is List &&
            RegExp(r'^\d+$').hasMatch(key) &&
            int.parse(key) < node.length) {
          node = node[int.parse(key)];
        } else {
          return 'missing';
        }
      }
      if (node is Map && node.containsKey(r'$ref')) {
        current = node[r'$ref'];
      } else {
        return node is Map ? node['type'] ?? 'object' : 'value';
      }
    }
    return 'external';
  }

  const verbs = {
    'get',
    'post',
    'put',
    'delete',
    'patch',
    'options',
    'head',
    'trace',
  };
  final local = refs.where((s) => s.startsWith('#/')).sorted();
  return {
    'routes': [
      for (final path in _entries(spec['paths']))
        for (final key in (path.value as Map).keys)
          if (verbs.contains(key)) [path.key, key],
    ],
    'local': local,
    'external': refs.difference(local.toSet()).sorted(),
    'resolution': {for (final ref in local) ref: resolve(ref)},
  };
}

List _affected(List files, _Map imports, dynamic tests) {
  final links = <String, Set>{};
  for (final e in imports.entries) {
    links[e.key] = (e.value as List).toSet();
  }
  if (tests is _Map) {
    for (final e in tests.entries) {
      (links[e.key] ??= {}).addAll(e.value);
    }
  }
  final affected = files.toSet();
  var dirty = true;
  while (dirty) {
    dirty = false;
    for (final e in links.entries) {
      if (e.value.any(affected.contains) && affected.add(e.key)) dirty = true;
    }
  }
  return _ordered(
    affected.where(
      (e) => tests is Map ? tests.containsKey(e) : tests.contains(e),
    ),
  );
}

Set<String> _manifestEntries(String xml) {
  _check(!xml.replaceAll('<!--', '').contains('<!'));
  final root = _manifest(xml);
  const kinds = {
    'uses-permission',
    'activity',
    'service',
    'receiver',
    'provider',
    'activity-alias',
  };
  return {
    for (final element in [root, ...root.descendants.whereType<XmlElement>()])
      if (kinds.contains(element.name.qualified) &&
          element.name.namespaceUri == null)
        "${element.name.local}:${element.getAttribute('name', namespace: _android) ?? ''}",
  };
}

dynamic _manifestChanges(String old, dynamic next) {
  final previous = _manifestEntries(old);
  List changes(String xml) =>
      _manifestEntries(xml).difference(previous).sorted();
  if (next is _Map) return next.map((k, v) => MapEntry(k, changes(v)));
  return changes(next);
}

List _publicDocs(String source) {
  final out = [];
  final prefix = RegExp(
    r'^(?:(?:abstract|base|sealed|final|interface|static|external)\s+)+',
  );
  final decl = RegExp(
    r'^(?:class|enum|mixin|[A-Za-z][\w<>?]*)\s+([A-Za-z]\w*)\s*(?:\(|\{|extends|implements)',
  );
  var documented = false;
  for (final (i, line) in _lines(source).indexed) {
    var text = line.trim();
    if (text.startsWith('///')) {
      documented = true;
      continue;
    }
    if (text.startsWith('@')) continue;
    text = text.replaceFirst(prefix, '');
    if (!documented &&
        !RegExp(r'^(?:return|throw|await|yield)\b').hasMatch(text)) {
      final m = decl.firstMatch(text);
      if (m != null) out.add([i + 1, m[1]]);
    }
    documented = false;
  }
  return out;
}

List _components(_Map dart, _Map native) => [
  for (final e in {'dart': dart, 'native': native}.entries)
    for (final name in e.value.keys.sorted())
      {'name': name, 'version': e.value[name], 'ecosystem': e.key},
];
List _exclude(Iterable<String> files) => files.where((s) {
  final lower = s.toLowerCase();
  return lower.replaceAll('\\', '/').split('/').last.startsWith('.env') ||
      const [
        '.pem',
        '.key',
        '.jks',
        '.p12',
        '.keystore',
        'local.properties',
        'key.properties',
        'google-services.json',
        'googleservice-info.plist',
      ].any(lower.endsWith);
}).toList();

const androidManifest = 'android/app/src/main/AndroidManifest.xml';

/// Pure analysis of the bounded selection from a verified Git tree.
/// Source text, credentials, dependency URLs and UI literals stay out of the report.
_Map flutterScan({
  required String head,
  required String package,
  required _Map spec,
  required _Map lock,
  required Map<String, String> selected,
  required List<String> changed,
  required List<String> skipped,
  required int bytes,
  required Iterable<String> index,
  required String previousAndroid,
}) {
  final name = spec['name'] as String;
  _check(RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name));
  final files = {
    for (final e in selected.entries)
      if (e.key.endsWith('.dart')) e.key: e.value,
  };
  _check(files.isNotEmpty, 'No dart sources found.');
  final edges = importGraph({name: 'lib'}, files);
  _check(edges.length <= 1500);
  final graph = <String, List<String>>{};
  for (final e in edges.where((e) => e['resolved'])) {
    (graph[e['source']] ??= []).add(e['target']);
  }
  final tests = files.keys.where((p) => p.endsWith('_test.dart')).sorted();
  final impacted = _affected(changed, graph, tests);
  final broad =
      skipped.isNotEmpty ||
      impacted.isEmpty ||
      changed.any((p) => !files.containsKey(p));
  final route = RegExp(r'''\bpath:\s*['"](/[^'"]{0,180})['"]''');
  final channel = RegExp(
    r'''\b(Method|Event|BasicMessage)Channel\(\s*['"]([^'"]+)['"]''',
  );
  final paths = <String>[], locations = [], labels = [], channels = [];
  for (final file in files.entries) {
    for (final (i, line) in _lines(file.value).indexed) {
      if (route.firstMatch(line) case final m?) {
        paths.add(m[1]!);
        locations.add([file.key, i + 1, m[1]]);
        _check(paths.length <= 128);
      }
      if (line.contains('IconButton(') &&
          !line.contains('tooltip:') &&
          !line.contains('semanticLabel:'))
        labels.add([file.key, i + 1]);
      if (channel.firstMatch(line) case final m?)
        channels.add([file.key, i + 1, m[1], m[2]]);
    }
  }
  final arb = {
    for (final e in selected.entries)
      if (e.key.endsWith('.arb')) e.key: decodeUniqueJson(e.value) as _Map,
  };
  final translations = <String, dynamic>{};
  for (final e in arb.entries) {
    final base = p.posix.join(p.posix.dirname(e.key), 'app_en.arb');
    if (!arb.containsKey(base)) {
      translations[e.key] = {'missingTemplate': base};
    } else if (e.key != base) {
      translations[e.key] = {
        ..._missing(arb[base]!, e.value, {}),
        'parameters': _placeholders(arb[base]!, e.value),
        'plural': _missingPlural(e.value),
      };
    }
  }
  final version = RegExp(r'^[0-9.^<>= *+-]+$');
  final deps = {
    for (final key in [
      'dependencies',
      'dev_dependencies',
      'dependency_overrides',
    ])
      key: {
        for (final dep in _entries(spec[key] ?? {}))
          dep.key: dep.value is String && version.hasMatch(dep.value)
              ? dep.value
              : 'custom',
      },
  };
  final versions = {
    for (final e in _entries(lock['packages']))
      if (e.value['version'] is String) e.key: e.value['version'],
  };
  final result = <String, dynamic>{
    'locked': _components(versions, {}),
    'commit': head,
    'package': package,
    'name': name,
    'skipped': skipped,
    'files': selected.length,
    'bytes': bytes,
    'changed': changed,
    'imports': edges,
    'unresolved': [
      for (final e in edges)
        if (!e['resolved'] && !e['target'].startsWith('external/')) e['target'],
    ],
    'cycles': importCycles([
      for (final e in edges)
        if (e['resolved'])
          [e['source'], e['target'], e['references'][0]['line']],
    ]),
    'routes': locations,
    'collisions': routeCollisions(paths),
    'channels': channels,
    'colors': hardcodedColors(files, []),
    'checkLabels': labels,
    'literals': [
      for (final e in files.entries)
        for (final row in _literals(e.value)) [e.key, row[0]],
    ],
    'translations': translations,
    'androidAdded': selected.containsKey(androidManifest)
        ? _manifestChanges(previousAndroid, selected[androidManifest])
        : null,
    'dependencies': deps,
    'api': selected.containsKey('openapi.json')
        ? _openApi(decodeUniqueJson(selected['openapi.json']!))
        : null,
    'tests': tests,
    'affected': impacted,
    'suggested': broad ? tests : impacted,
    'publicDocs': {
      for (final e in files.entries)
        if (e.key.startsWith('lib/')) e.key: _publicDocs(e.value),
    },
    'exportWarnings': _exclude(index),
  };
  final encoded = jsonEncode(result);
  _check(
    encoded.length +
            encoded.codeUnits.where((c) => c >= 127).length * 5 +
            _spaces(result) <=
        300000,
    'Too many findings.',
  );
  return result;
}
