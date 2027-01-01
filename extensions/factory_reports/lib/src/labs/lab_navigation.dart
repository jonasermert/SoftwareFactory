part of '../../lab.dart';

// Read only literal routes. Never evaluate expressions in the supplied Dart.
List<_Map> _routeSource(String source) {
  final tokens = RegExp(_quotedOrComment + r'|[a-zA-Z_]\w*|\S', dotAll: true)
      .allMatches(source)
      .map((m) => m[0]!)
      .where((t) => !t.startsWith('//') && !t.startsWith('/*'))
      .toList();
  final pairs = <int, int>{}, stack = <int>[];
  const closers = {')': '(', ']': '[', '}': '{'};
  for (final (i, t) in tokens.indexed) {
    if (closers.containsValue(t)) {
      stack.add(i);
      _check(stack.length <= 80);
    }
    if (closers.containsKey(t)) {
      final pos = stack.removeLast();
      _check(closers[t] == tokens[pos]);
      pairs[pos] = i;
    }
  }
  _check(stack.isEmpty);
  List<_Map> walk(int start, int end) {
    final results = <_Map>[];
    var i = start;
    while (i < end) {
      final kind = tokens[i++];
      if (!const {
        'GoRoute',
        'ShellRoute',
        'StatefulShellRoute',
        'StatefulShellBranch',
        'GoRouter',
      }.contains(kind))
        continue;
      if (i + 1 < end && tokens[i] == '.' && tokens[i + 1] == 'indexedStack')
        i += 2;
      if (i >= end || tokens[i] != '(') continue;
      final stop = pairs[i++]!;
      final row = <String, dynamic>{};
      while (i < stop) {
        final key = tokens[i];
        if (const {
              'path',
              'name',
              'navigatorKey',
              'parentNavigatorKey',
              'routes',
              'branches',
            }.contains(key) &&
            tokens[i + 1] == ':') {
          i += 2;
          if (key == 'routes' || key == 'branches') {
            if (tokens[i] == 'const') i++;
            if (tokens[i] == '<') {
              final gt = tokens.indexOf('>', i);
              _check(gt >= 0 && gt < stop);
              i = gt + 1;
            }
            _check(tokens[i] == '[');
            final children = walk(i + 1, pairs[i]!);
            _check(children.isNotEmpty || pairs[i] == i + 1);
            row[key == 'routes' ? 'children' : key] = children;
          } else {
            final value = tokens[i];
            _check(tokens[i + 1] == ',' || tokens[i + 1] == ')');
            if (key == 'path' || key == 'name') {
              _check(
                ["'", '"'].contains(value[0]) &&
                    !value.contains(r'$') &&
                    !value.contains('\\') &&
                    value.length >= 2,
              );
              row[key] = value.substring(1, value.length - 1);
            } else {
              _check(RegExp(r'^[a-zA-Z_]\w*$').hasMatch(value));
              row['navigator'] = value;
            }
          }
        }
        i = (pairs[i] ?? i) + 1;
      }
      _check(kind != 'GoRoute' || row.containsKey('path'));
      if (kind == 'GoRouter' && !row.containsKey('navigator')) {
        results.addAll(row['children'] ?? <_Map>[]);
      } else {
        results.add(row);
      }
      i = stop + 1;
    }
    return results;
  }

  final rows = walk(0, tokens.length);
  _check(rows.isNotEmpty);
  return rows;
}

String _stripPath(String s) => s.replaceAll(RegExp(r'^/+|/+$'), '');
List routeCollisions(List<String> paths) {
  final parts = paths.map((s) => _stripPath(s).split('/')).toList();
  bool compatible(List<String> a, List<String> b) =>
      a.length == b.length &&
      a.indexed.every(
        (e) =>
            e.$2 == b[e.$1] || e.$2.startsWith(':') || b[e.$1].startsWith(':'),
      );
  return [
    for (final (i, a) in parts.indexed)
      for (var j = 0; j < i; j++)
        if (compatible(a, parts[j])) [paths[i], paths[j]],
  ];
}

const _android = 'http://schemas.android.com/apk/res/android';
XmlElement _manifest(String text) {
  _check(!text.toUpperCase().contains('<!DOCTYPE'));
  return XmlDocument.parse(text).rootElement;
}

List _androidLinks(String package, List fingerprints, _Map data) {
  _check(package.isNotEmpty && fingerprints.isNotEmpty);
  final hosts = <String>{};
  for (final intent in _manifest(
    data['manifest'],
  ).findAllElements('intent-filter')) {
    Set<String?> names(String key) => {
      for (final tag in intent.findElements(key))
        tag.getAttribute('name', namespace: _android),
    };
    if (!names('action').contains('android.intent.action.VIEW') ||
        !names('category').containsAll([
          'android.intent.category.BROWSABLE',
          'android.intent.category.DEFAULT',
        ]))
      continue;
    final tags = intent.findElements('data');
    if (tags.any(
      (e) => [
        'http',
        'https',
      ].contains(e.getAttribute('scheme', namespace: _android)),
    )) {
      hosts.addAll(
        tags
            .map((t) => t.getAttribute('host', namespace: _android))
            .nonNulls
            .where((s) => s.isNotEmpty),
      );
    }
  }
  _check(hosts.isNotEmpty);
  return hosts.sorted().map((h) {
    final targets = [
      for (final row in data['domains'][h] ?? [])
        if (_handles(row) && row['target']['namespace'] == 'android_app')
          row['target'],
    ];
    final matches = targets.where((t) => t['package_name'] == package);
    final found = matches.any((t) => _matchesFingerprint(t, fingerprints));
    return {
      'host': h,
      'status': found
          ? 'matched'
          : matches.isNotEmpty
          ? 'fingerprint'
          : targets.isNotEmpty
          ? 'package'
          : 'document',
      'packages': _ordered(targets.map((t) => t['package_name'])),
    };
  }).toList();
}

bool _handles(_Map row) => (row['relation'] ?? []).contains(
  'delegate_permission/common.handle_all_urls',
);
bool _matchesFingerprint(_Map row, List list) =>
    list.any((v) => (row['sha256_cert_fingerprints'] ?? []).contains(v));

// fnmatchcase treats '/' like any other character. A previous wildcard
// can consume another character when a later literal fails.
bool _wildcard(String path, String pattern) {
  final units = path.runes.toList(), rules = pattern.runes.toList();
  var i = 0, j = 0, star = -1, retry = 0;
  while (i < units.length) {
    if (j < rules.length && rules[j] == 42) {
      star = j++;
      retry = i;
      continue;
    }
    if (j < rules.length) {
      var end = j;
      var ok = rules[j] == 63 || rules[j] == units[i];
      if (rules[j] == 91) {
        var k = j + 1;
        final neg = k < rules.length && rules[k] == 33;
        if (neg) k++;
        final close = rules.indexOf(93, k + 1);
        if (close > k) {
          end = close;
          ok = false;
          while (k < close) {
            if (k + 2 < close && rules[k + 1] == 45) {
              ok = ok || units[i] >= rules[k] && units[i] <= rules[k + 2];
              k += 3;
            } else {
              if (units[i] == rules[k]) ok = true;
              k++;
            }
          }
          if (neg) ok = !ok;
        }
      }
      if (ok) {
        i++;
        j = end + 1;
        continue;
      }
    }
    if (star < 0) return false;
    j = star + 1;
    i = ++retry;
  }
  return rules.skip(j).every((v) => v == 42);
}

dynamic _navigation(int phase, _Map a) {
  switch (phase) {
    case 231:
      final rows = <_Map>[];
      void visit(List items, String parent, String scope) {
        for (final node in items) {
          final path =
              parent.replaceAll(RegExp(r'/+$'), '') +
              '/' +
              _stripPath(node['path'] ?? '');
          final nav = node['navigator'] ?? scope;
          rows.add({
            'path': path,
            'navigator': nav,
            'parameters': [
              for (final part in path.split('/'))
                if (part.startsWith(':')) part.substring(1),
            ],
            if (node.containsKey('name')) 'name': node['name'],
          });
          visit(node['children'] ?? [], path, nav);
          for (final branch in node['branches'] ?? []) {
            visit(branch['children'], path, branch['navigator'] ?? nav);
          }
        }
      }
      visit(
        a['nodes'] is String ? _routeSource(a['nodes']) : a['nodes'],
        '',
        'root',
      );
      return rows;
    case 232:
      return routeCollisions(_strings(a['paths']));
    case 233:
      final keys = _stripPath(a['pattern']).split('/'),
          values = _stripPath(Uri.parse(a['url']).path).split('/');
      if (keys.length != values.length) return null;
      final result = <String, dynamic>{};
      for (final (i, k) in keys.indexed) {
        if (k.startsWith(':') && values[i].isNotEmpty) {
          final value = Uri.decodeComponent(values[i]), key = k.substring(1);
          if (a['integers'].contains(key)) {
            if (!RegExp(r'^-?[0-9]+$').hasMatch(value)) return null;
            result[key] = int.parse(value, radix: 10);
          } else {
            result[key] = value;
          }
        } else if (values[i] != k)
          return null;
      }
      return result;
    case 234:
      var start = a['start'];
      final seen = [];
      while (a['links'].containsKey(start) && !seen.contains(start)) {
        seen.add(start);
        start = a['links'][start];
      }
      return {
        'path': [...seen, start],
        'loop': seen.contains(start),
      };
    case 235:
      final expected = (a['stack'] as List).reversed.skip(1).toList();
      return {
        'expected': expected,
        'match': _equal.equals(expected, a['actual']),
      };
    case 236:
      final statements = a['statements'];
      if (statements is _Map)
        return _androidLinks(a['package'], a['fingerprints'], statements);
      return [
        for (final row in statements)
          if (row['target']['package_name'] == a['package'] &&
              _matchesFingerprint(row['target'], a['fingerprints']) &&
              _handles(row))
            a['package'],
      ];
    case 237:
      for (final item in a['details']) {
        if (item['appID'] != a['app']) continue;
        for (final pattern in _strings(item['paths'])) {
          final not = pattern.startsWith('NOT ');
          if (_wildcard(a['path'], not ? pattern.substring(4) : pattern))
            return not ? 'excluded' : 'allowed';
        }
      }
      return 'missing';
    case 238:
      return [
        for (final r in a['requests'])
          if (Uri.parse(r['path']).path.split('/').last.contains('.')
              ? r['html'] || r['status'] != 404
              : !r['html'] || r['status'] != 200)
            r['path'],
      ];
    case 239:
      return (a['stack'] as List).reversed.firstWhere(
        (r) =>
            a['available'].contains(r) &&
            (a['signedIn'] || !a['requiresLogin'].contains(r)),
        orElse: () => 'login',
      );
    case 240:
      final covered = (a['runs'] as List).map(orderJson).toSet();
      return [
        for (final r in a['routes'])
          for (final t in a['targets'])
            if (!covered.contains(orderJson([a['commit'], r, t]))) [r, t],
      ];
    default:
      throw const FormatException();
  }
}

bool matchesOwnerRule(String path, String pattern) =>
    _wildcard(path, pattern.endsWith('/') ? '$pattern*' : pattern);
