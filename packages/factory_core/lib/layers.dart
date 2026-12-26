import 'dart:collection';
import 'dart:convert';

typedef LayerData = Map<String, dynamic>;

void _require(bool condition, String message) {
  if (!condition) throw FormatException(message);
}

DateTime _date(String text) {
  final parsed = DateTime.parse(text);
  _require(
    parsed.year > 0 &&
        parsed.toIso8601String().substring(0, 10).replaceAll('-', '') ==
            text.replaceAll('-', ''),
    'invalid date',
  );
  return parsed;
}

Map<String, List<String>> _paths(
  Map<String, Set<String>> graph,
  String source,
) {
  final result = {
        source: [source],
      },
      queue = Queue<String>()..add(source);
  while (queue.isNotEmpty) {
    final node = queue.removeFirst();
    for (final next in graph[node]!.toList()..sort()) {
      if (result.containsKey(next)) continue;
      result[next] = [...result[node]!, next];
      queue.add(next);
    }
  }
  return result;
}

LayerData reviewLayers(LayerData data) {
  final modules = data['layers'] as LayerData;
  _require(
    modules.isNotEmpty && modules.length <= 300,
    'expected 1–300 modules',
  );
  final graph = {for (final module in modules.keys) module: <String>{}};
  for (final entry in (data['dependencies'] as LayerData).entries) {
    final targets = (entry.value as List).cast<String>();
    _require(
      graph.containsKey(entry.key) && targets.every(graph.containsKey),
      'unknown module',
    );
    graph[entry.key]!.addAll(targets);
  }
  final today = _date(data['date']);
  final accepted = <(String, String)>{}, expired = <List<String>>[];
  for (final row in data['exceptions'] ?? []) {
    _require(
      row['owner'].trim().isNotEmpty && row['reason'].trim().isNotEmpty,
      'owner and reason required',
    );
    if (row['platform'] != data['platform']) continue;
    if (today.isAfter(_date(row['until']))) {
      expired.add([row['from'], row['to']]);
    } else {
      accepted.add((row['from'], row['to']));
    }
  }
  final paths = {for (final name in graph.keys) name: _paths(graph, name)};
  final blocked = <String, List<String>>{},
      cycles = <List<String>>[],
      exempt = <List<String>>[],
      visited = <String>{};
  for (final node in graph.keys.toList()..sort()) {
    if (!visited.contains(node)) {
      final group =
          paths[node]!.keys
              .where((target) => paths[target]!.containsKey(node))
              .toList()
            ..sort();
      if (group.length > 1 || graph[node]!.contains(node)) cycles.add(group);
      visited.addAll(group);
    }
    final allowed = data['allowed'][modules[node]] as List;
    for (final entry in paths[node]!.entries) {
      final target = entry.key;
      if (node == target || allowed.contains(modules[target])) continue;
      if (accepted.contains((node, target))) {
        exempt.add(entry.value);
      } else {
        blocked['$node -> $target'] = entry.value;
      }
    }
  }
  final previous = ((data['baseline'] ?? []) as List).cast<String>().toSet();
  final old = <(String, String)>{
    for (final edge in data['previousEdges'] ?? []) (edge[0], edge[1]),
  };
  final edges = {
    for (final entry in graph.entries)
      for (final target in entry.value) (entry.key, target),
  };
  List<List<String>> ordered(Set<(String, String)> pairs) => [
    for (final (a, b) in pairs) [a, b],
  ]..sort(
    (a, b) =>
        a.first == b.first
            ? a.last.compareTo(b.last)
            : a.first.compareTo(b.first),
  );
  final current = blocked.keys.toSet();
  return {
    'blocked': blocked,
    'baseline': current.toList()..sort(),
    'new': current.difference(previous).toList()..sort(),
    'fixed': previous.difference(current).toList()..sort(),
    'cycles': cycles,
    'exempt': exempt,
    'expired': expired,
    'edges': ordered(edges),
    'addedEdges': ordered(edges.difference(old)),
    'removedEdges': ordered(old.difference(edges)),
  };
}

class LayerEditor {
  LayerEditor(DateTime today) {
    load(
      jsonEncode({
        'date': today.toUtc().toIso8601String().substring(0, 10),
        'platform': 'web',
        'layers': {'app': 'UI', 'api': 'Domain', 'db': 'Daten'},
        'dependencies': {
          'app': ['api'],
          'api': ['db'],
        },
        'allowed': {
          'UI': ['Domain'],
          'Domain': ['Daten'],
          'Daten': [],
        },
      }),
    );
  }
  late String _original;
  late LayerData _data;
  LayerData get _allowed => _data['allowed'];
  List<String> get names => _allowed.keys.toList();
  int get count =>
      _allowed.values.fold(0, (n, list) => n + (list as List).length);
  bool permits(String from, String to) => _allowed[from].contains(to);
  void change(String from, String to, bool checked) {
    _require(
      _allowed.containsKey(from) && _allowed.containsKey(to),
      'unknown layer',
    );
    _allowed[from] = [
      for (final name in names)
        if (name == to ? checked : permits(from, name)) name,
    ];
  }

  void reset() {
    _data = jsonDecode(_original);
  }

  String save() => const JsonEncoder.withIndent('  ').convert(_data);
  void load(String input) {
    _require(utf8.encode(input).length <= 1000000, 'file too large');
    final next = jsonDecode(input) as LayerData;
    final rules = next['allowed'] as LayerData;
    _require(
      rules.isNotEmpty &&
          rules.length <= 60 &&
          next['platform'] is String &&
          next['platform'].isNotEmpty &&
          next['date'] is String &&
          next['date'].isNotEmpty &&
          next['dependencies'] is LayerData &&
          (next['layers'] as LayerData).values.every(rules.containsKey) &&
          rules.values.every((v) => v is List && v.every(rules.containsKey)),
      'invalid rules',
    );
    _original = input;
    _data = next;
  }
}
