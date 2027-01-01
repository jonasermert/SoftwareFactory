part of '../../lab.dart';

final _directive = RegExp(r'''^\s*(import|export|part)\s+["']([^"']+)''');
List<_Map> importGraph(_Map packages, _Map files) {
  final edges = <(String, String), List<_Map>>{};
  for (final e in files.entries) {
    for (final (i, raw) in _lines(e.value).indexed) {
      final m = _directive.firstMatch(raw);
      if (m == null || m[2]!.startsWith('dart:')) continue;
      final uri = m[2]!;
      String target;
      if (uri.startsWith('package:')) {
        final parts = uri.substring(8).split('/');
        final name = parts.first;
        target = p.posix.join(
          packages[name] ?? 'external/$name',
          parts.skip(1).join('/'),
        );
      } else {
        target = p.posix.join(p.posix.dirname(e.key), uri);
      }
      (edges[(e.key, p.posix.normalize(target))] ??= []).add({
        'kind': m[1],
        'line': i + 1,
      });
    }
  }
  final keys = edges.keys.sorted(
    (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
  );
  return [
    for (final key in keys)
      {
        'source': key.$1,
        'target': key.$2,
        'references': edges[key],
        'resolved': files.containsKey(key.$2),
      },
  ];
}

List importCycles(List edges) {
  final graph = <dynamic, List<(dynamic, dynamic)>>{};
  for (final e in edges) {
    _check(e.length == 3);
    (graph[e[0]] ??= []).add((e[1], e[2]));
  }
  final found = <String, List>{};
  for (final root in graph.keys) {
    final queue = Queue<dynamic>()..add(root);
    final previous = <dynamic, List?>{root: null};
    while (queue.isNotEmpty) {
      final node = queue.removeFirst();
      for (final (target, line)
          in graph[node] ?? const <(dynamic, dynamic)>[]) {
        if (target == root) {
          final trace = <List>[
            [node, target, line],
          ];
          while (previous[trace.last.first] != null) {
            trace.add(previous[trace.last.first]!);
          }
          final path = trace.reversed.toList();
          found.putIfAbsent(
            jsonEncode(path.map((v) => v[0]).sorted((a, b) => a.compareTo(b))),
            () => path,
          );
        } else if (!previous.containsKey(target)) {
          previous[target] = [node, target, line];
          queue.add(target);
        }
      }
    }
  }
  return found.values.toList();
}

final _quotedOrComment =
    r'''//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*''' + "'";
final _control = RegExp(
  r'\b(\w+)\s*=\s*(StreamController|TextEditingController|AnimationController)\b',
);
final _decl = RegExp(
  r'\b(?:final|var)\s+([A-Za-z_]\w*)\s*=\s*(?:\w*Provider)\b',
);
final _watch = RegExp(r'\bref\s*\.\s*(watch|read|listen)\s*\(\s*(\w+)');
bool _closed(String text, String name, String method) {
  final action = RegExp.escape(name) + r'\s*\.\s*' + method;
  return RegExp(
    r'ref\s*\.\s*onDispose\s*\(\s*(?:' +
        action +
        r'|\(\s*\)\s*=>\s*' +
        action +
        r'\s*\(\s*\))\s*\)',
  ).hasMatch(text);
}

_Map _providers(_Map input) {
  final files = input['files'] as _Map;
  final graph = <_Map>[], leaks = <_Map>[];
  for (final file in files.keys.sorted().where((k) => k.endsWith('.dart'))) {
    final clean = (files[file] as String).replaceAllMapped(
      RegExp(_quotedOrComment, dotAll: true),
      (m) => m[0]!.replaceAll(RegExp('[^\n]'), ' '),
    );
    final declarations = _decl.allMatches(clean).toList();
    for (final (i, m) in declarations.indexed) {
      final end = i + 1 < declarations.length
          ? declarations[i + 1].start
          : clean.length;
      var part = clean.substring(m.start, end);
      var level = 0, started = false;
      for (var j = 0; j < part.length; j++) {
        if (part[j] == '(') {
          started = true;
          level++;
        }
        if (part[j] == ')') level--;
        if (started && level == 0) {
          part = part.substring(0, j + 1);
          break;
        }
      }
      int line(int offset) =>
          '\n'.allMatches(clean.substring(0, m.start + offset)).length + 1;
      graph.add({
        'file': file,
        'provider': m[1],
        'line': line(0),
        'edges': [
          for (final dep in _watch.allMatches(part))
            {'kind': dep[1], 'target': dep[2], 'line': line(dep.start)},
        ],
      });
      for (final c in _control.allMatches(part)) {
        if (!_closed(
          part.substring(c.end),
          c[1]!,
          c[2] == 'StreamController' ? 'close' : 'dispose',
        )) {
          leaks.add({
            'file': file,
            'line': line(c.start),
            'name': c[1],
            'provider': m[1],
          });
        }
      }
    }
  }
  Set<(String, int)> locations(List rows) => {
    for (final row in rows) (row['file'] as String, row['line'] as int),
  };
  List rows(Set<(String, int)> items) => [
    for (final pair in items.sorted(
      (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
    ))
      [pair.$1, pair.$2],
  ];
  final found = locations(leaks), analyzer = locations(input['analyzer'] ?? []);
  return {
    'graph': graph,
    'leaks': leaks,
    'onlySource': rows(found.difference(analyzer)),
    'onlyAnalyzer': rows(analyzer.difference(found)),
    'both': rows(found.intersection(analyzer)),
  };
}

dynamic _architecture(int phase, _Map a) {
  switch (phase) {
    case 221:
      final rules = a['allowed'] as _Map;
      return {
        'rules': rules,
        'forbidden': [
          for (final edge in a['imports'])
            if (rules.containsKey(edge[0]) && !rules[edge[0]].contains(edge[1]))
              edge,
        ],
      };
    case 222:
      return importGraph(a['packages'], a['files']);
    case 223:
      return importCycles(a['edges']);
    case 224:
      return [
        for (final edge in a['edges'])
          if (edge[1].split('/').first != edge[0] && edge[1].contains('/src/'))
            edge[1],
      ];
    case 225:
      final types = RegExp(
        r'\b(BuildContext|Widget|StatefulWidget|StatelessWidget)\b',
      );
      final plugins = ['flutter', ..._strings(a['plugins'])];
      return [
        for (final file in _entries(a['files']))
          for (final (i, line) in _lines(file.value).indexed)
            if (types.hasMatch(line) ||
                plugins.any((p) => line.contains('package:$p/')))
              {'path': file.key, 'line': i + 1},
      ];
    case 226:
      final String feature = a['feature'];
      _check(RegExp(r'^[a-z][a-z0-9_]{0,40}$').hasMatch(feature));
      final name = feature
          .replaceAllMapped(
            RegExp('[a-z]+'),
            (m) => m[0]![0].toUpperCase() + m[0]!.substring(1),
          )
          .replaceAll('_', '');
      return {
        'preview': 'cli generate feature $feature --dry-run',
        'interface':
            'abstract interface class ${name}Repository { Future<List<String>> load(); }',
        'fake':
            'class Fake implements ${name}Repository { @override Future<List<String>> load() async => []; }',
        'adapter':
            'class Adapter implements ${name}Repository { Adapter(this.read); final Future<List<String>> Function() read; @override Future<List<String>> load() => read(); }',
        'contract': 'for (final repo in [Fake(), Adapter(() async => <String>[])]) { test(repo.runtimeType.toString(), () async => expect(await repo.load(), isEmpty)); }',
      };
    case 227:
      dynamic current;
      var state = 'idle';
      final ignored = [];
      for (final e in a['events']) {
        _check(e.length == 2);
        if (e[0] == 'start') {
          current = e[1];
          state = 'loading';
        } else if (!_equal.equals(e[1], current) || state != 'loading') {
          ignored.add(e[1]);
        } else {
          _check(['content', 'empty', 'error'].contains(e[0]));
          state = e[0];
        }
      }
      return {
        'state': state,
        'ignored': ignored,
        'dart': 'enum LoadState { idle, loading, content, empty, error }',
      };
    case 228:
      final src = a['source'];
      if (src is _Map) return _providers(src);
      final String code = src.replaceAll(
        RegExp(r'//[^\n]*|/\*.*?\*/', dotAll: true),
        '',
      );
      return [
        for (final m in _control.allMatches(code))
          if (!_closed(code, m[1]!, r'(?:close|dispose)')) m[1],
      ];
    case 229:
      return {...a}
        ..remove('files')
        ..['stale'] = _diff(a['paths'], a['files']);
    case 230:
      return {
        'new': _diff(a['head'], a['base']),
        'existing': _intersection(a['head'], a['base']),
        'fixed': _diff(a['base'], a['head']),
      };
    default:
      throw const FormatException();
  }
}
