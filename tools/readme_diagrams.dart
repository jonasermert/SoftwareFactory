// Static GitHub-safe SVGs for the Mermaid subset in docs/diagrams/sources.md.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

typedef Drawing = (num, num, String);
const line = '#dedee2',
    bg = '#ffffff',
    text = '#101011',
    ink = '#f5f5f6',
    muted = '#515158';
final root = File.fromUri(Platform.script).parent.parent;
final dir = Directory('${root.path}/docs/diagrams');
final css = File('${root.path}/apps/web/src/style.css').readAsStringSync();
String theme(String key) =>
    RegExp('--color-$key:' + r'\s*(#[a-f0-9]+)').firstMatch(css)![1]!;
final brand = theme('brand'), panel = theme('panel');
String escape(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
String n(num v) => v == v.truncate() ? v.truncate().toString() : v.toString();
String rect(
  num x,
  num y,
  num w,
  num h,
  String fill, [
  int r = 8,
  String stroke = 'none',
]) =>
    '<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" rx="$r" fill="$fill" stroke="$stroke"/>';
String txt(
  num x,
  num y,
  String s, [
  int size = 15,
  String color = ink,
  int weight = 400,
  String anchor = 'start',
]) =>
    '<text x="${n(x)}" y="${n(y)}" font-size="$size" fill="$color" font-weight="$weight" text-anchor="$anchor">${escape(s)}</text>';
String path(String d, [String color = line, String extra = '']) =>
    '<path d="$d" stroke="$color" fill="none" stroke-width="1.5" $extra/>';

Future<Drawing> flow(List<String> rows) async {
  final nodes = <String, (String, String)>{},
      edges = <(String, String, String?, bool)>[];
  String node(String value) {
    final parsed = RegExp(r'^(\w+)(?:([\[{(]+)"([^"]+)"[\]})]+)?$')
        .firstMatch(value);
    if (parsed == null) throw FormatException('Unknown node', value);
    final id = parsed[1]!;
    if (parsed[3] != null) nodes[id] = (parsed[2]!, parsed[3]!);
    return id;
  }

  for (final row in rows) {
    final match = RegExp(r'^(.+?) (-->|-\.->)(?:\|([^|]+)\|)? (.+)$')
        .firstMatch(row);
    if (match == null) throw FormatException('Unknown connection', row);
    edges.add((node(match[1]!), node(match[4]!), match[3], match[2] == '-.->'));
  }
  final dot = [
    'digraph {',
    'graph [bgcolor="transparent",pad=0.1,ranksep=0.42,nodesep=0.34,outputorder=edgesfirst]',
    'node [shape=box,style="filled,rounded",color="#505055",fontname="Liberation Sans",fontsize=15,penwidth=1.35,margin="0.22,0.14",fillcolor="$panel",fontcolor="$ink"]',
    'edge [fontname="Liberation Sans",fontsize=13,color="$brand",fontcolor="#873700",arrowsize=0.78,penwidth=1.9]',
  ];
  for (final entry in nodes.entries) {
    final key = entry.key;
    final (shape, label) = entry.value;
    final style = switch (shape) {
      '{' => 'shape=hexagon style=filled color="$brand" fillcolor="#362217"',
      '[(' => 'shape=cylinder style=filled color="$brand"',
      _ when !edges.any((e) => e.$2 == key) =>
        'fillcolor="$brand" fontcolor="$text" color="$brand"',
      _ when !edges.any((e) => e.$1 == key) => 'color="$brand"',
      _ => '',
    };
    dot.add('$key [label=${jsonEncode(label)} $style]');
  }
  for (final (a, b, label, dash) in edges) {
    if (!nodes.containsKey(a) || !nodes.containsKey(b))
      throw const FormatException('Missing node');
    dot.add(
      '$a -> $b [label=${jsonEncode(label == null ? "" : " $label ")}${dash ? " style=dashed" : ""}]',
    );
  }
  final child = await Process.start('dot', ['-Tsvg']);
  final output = child.stdout.transform(utf8.decoder).join(),
      errors = child.stderr.transform(utf8.decoder).join();
  child.stdin.add(utf8.encode([...dot, '}'].join('\n')));
  await child.stdin.close();
  if (await child.exitCode != 0) throw FormatException(await errors);
  final svg = await output;
  final view = RegExp(r'viewBox="0.00 0.00 ([\d.]+) ([\d.]+)"')
      .firstMatch(svg)!;
  final art = svg
      .substring(svg.indexOf('<g id='), svg.lastIndexOf('</svg>'))
      .replaceAll(RegExp('<!--.*?-->'), '')
      .replaceAll(
        'Liberation Sans',
        'Geist, Arial, Liberation Sans, sans-serif',
      );
  return (double.parse(view[1]!), double.parse(view[2]!), art);
}

Drawing sequence(List<String> rows) {
  final people = <String, String>{}, events = <String>[];
  for (final row in rows) {
    if (RegExp('^(actor|participant) ').hasMatch(row)) {
      final values = row.substring(row.indexOf(' ') + 1).split(' as ');
      people[values.first] = values.last;
    } else {
      events.add(row);
    }
  }
  final width = people.length * 202;
  int point(String key) {
    if (!people.containsKey(key))
      throw FormatException('Missing participant', key);
    return 101 + people.keys.toList().indexOf(key) * 202;
  }

  var y = 66, depth = 0;
  final art = StringBuffer(
    '<defs><marker id="arrow" markerWidth="7" markerHeight="7" refX="6" refY="3" orient="auto"><path d="M0 0 L6 3 L0 6Z" fill="$brand"/></marker></defs>',
  );
  for (final row in events) {
    if (row == 'end') {
      depth--;
      y += 12;
      continue;
    }
    final type = row.split(' ').first;
    final title = const {
      'alt': 'FALL',
      'loop': 'SCHLEIFE',
      'else': 'SONST',
    }[type];
    if (title != null) {
      if (type != 'else') depth++;
      final x = 12 * depth;
      art.write(rect(x, y, width - 2 * x, 31, '#362217', 5));
      art.write(
        txt(
          x + 10,
          y + 21,
          '$title  ·  ${row.substring(type.length + 1)}',
          14,
          '#ffb37d',
          600,
        ),
      );
      y += 44;
      continue;
    }
    final m = RegExp(r'^(\w+)(--?>>)(\w+): (.+)$').firstMatch(row)!;
    final from = point(m[1]!), to = point(m[3]!), label = m[4]!;
    final cx = max(
      label.length * 4.25 + 8,
      min(width - label.length * 4.25 - 8, (from + to) / 2),
    );
    art.write(txt(cx, y + 15, label, 15, text, 400, 'middle'));
    final d = 'M$from ${y + 25}${from == to ? " h44 v17 h-44" : " H$to"}';
    art.write(
      path(
        d,
        brand,
        'marker-end="url(#arrow)"' +
            (m[2] == '-->>' ? ' stroke-dasharray="6 4"' : ''),
      ),
    );
    y += from == to ? 62 : 49;
  }
  final lanes = people.entries.map((entry) {
    final x = point(entry.key);
    return path('M$x 44 V$y', '#b8b8bf', 'stroke-dasharray="4 5"') +
        rect(x - 88, 4, 176, 40, panel, 9, brand) +
        txt(x, 30, entry.value, 16, ink, 600, 'middle');
  }).join();
  return (width, y + 5, '$lanes$art');
}

Drawing gantt(List<String> rows) {
  final items = <(String, int, int)>[];
  late DateTime start;
  var day = 0, last = '';
  for (final row in rows) {
    if (row.startsWith('section ')) {
      items.add((row.substring(8), 0, 0));
      continue;
    }
    if (!row.contains(':')) continue;
    final match = RegExp(r'^(.*?)\s*:(\w+), (.+), (\d+)d$').firstMatch(row)!;
    if (day == 0) {
      start = DateTime.parse('${match[3]}T00:00:00Z');
    } else if (match[3] != 'after $last') {
      throw const FormatException('Nonlinear schedule');
    }
    final length = int.parse(match[4]!);
    items.add((match[1]!, day, length));
    last = match[2]!;
    day += length;
  }
  const width = 1100;
  final height = items.length * 32 + 55;
  double x(int d) => 390 + d * (width - 401) / day;
  final art = StringBuffer(
    txt(12, 21, 'Work package', 15, muted, 600) +
        txt(315, 21, 'Start', 15, muted, 600, 'end') +
        txt(374, 21, 'Duration', 15, muted, 600, 'end'),
  );
  for (final (m, month)
      in 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ').indexed) {
    final days = DateTime.utc(start.year, m + 1).difference(start).inDays;
    if (days > day) break;
    final left = x(max(0, days));
    art.write(
      path('M${n(left)} 32 V$height') +
          txt(left + 6, 21, month, 15, muted, 600),
    );
  }
  for (final (i, (name, offset, length)) in items.indexed) {
    final y = 40 + i * 32;
    if (length == 0) {
      art.write(
        rect(0, y, width, 30, panel, 5) + txt(12, y + 21, name, 16, brand, 600),
      );
    } else {
      final date = start
          .add(Duration(days: offset))
          .toIso8601String()
          .substring(5, 10)
          .split('-')
          .reversed
          .join('.');
      art.write(
        txt(12, y + 21, name, 15, text) +
            txt(315, y + 21, '$date.', 14, muted, 400, 'end') +
            txt(374, y + 21, '$length T.', 13, muted, 400, 'end') +
            rect(
              x(offset),
              y + 9,
              x(offset + length) - x(offset),
              15,
              brand,
              4,
            ),
      );
    }
  }
  return (width, height, art.toString());
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty && !(args.length == 1 && args.first == '--check'))
    throw const FormatException('Use --check or no arguments');
  final source = File('${dir.path}/sources.md')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');
  final diagrams = RegExp(
    r'## (\d+) · (.+)\n\n\x60{3}mermaid\n([\s\S]*?)\n\x60{3}',
  ).allMatches(source);
  if (diagrams.isEmpty) throw const FormatException('Missing diagram sources');
  for (final match in diagrams) {
    final id = match[1]!, title = match[2]!;
    final rows = match[3]!.split('\n').map((s) => s.trim()).toList();
    final (width, height, art) = switch (rows.removeAt(0)) {
      'flowchart TD' => await flow(rows),
      'sequenceDiagram' => sequence(rows),
      'gantt' => gantt(rows),
      _ => throw const FormatException('Unsupported diagram'),
    };
    final w = max(490, width + 50).ceil(), h = (height + 110).ceil();
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" width="$w" height="$h" viewBox="0 0 $w $h" role="img" aria-labelledby="title" font-family="Geist, Arial, Liberation Sans, sans-serif"><title id="title">${escape(title)}</title>' +
        rect(0, 0, w, h, bg, 0) +
        rect(18, 16, 42, 32, brand) +
        txt(39, 38, id, 16, text, 700, 'middle') +
        txt(76, 38, title, 19, text, 600) +
        path('M20 64 H${w - 20}') +
        '<g transform="translate(${n((w - width) / 2)} 84)">$art</g></svg>\n';
    final file = File('${dir.path}/$id.svg');
    if (args.isEmpty) {
      file.writeAsStringSync(svg);
    } else if (!file.existsSync() ||
        file.readAsStringSync().replaceAll('\r\n', '\n') != svg) {
      stderr.writeln('Stale diagram $id');
      exitCode = 1;
    }
  }
}
