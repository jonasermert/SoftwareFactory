import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:crypto/crypto.dart';
import 'package:factory_core/factory_core.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:yaml/yaml.dart';

typedef Note = Map<String, String>;

class Knowledge {
  Knowledge(Directory root, this.projects)
    : root = Directory(root.resolveSymbolicLinksSync());
  final Directory root;
  final Set<String> projects;
  static const fields = {
    'id',
    'project',
    'kind',
    'status',
    'title',
    'text',
    'source',
    'sha256',
  };

  Iterable<Note> notes() sync* {
    final folder = Directory(p.join(root.path, 'knowledge'));
    if (FileSystemEntity.isLinkSync(folder.path))
      throw const FormatException('External note');
    if (!folder.existsSync()) return;
    final paths =
        folder
            .listSync(followLinks: false)
            .where((file) => file.path.endsWith('.yaml'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in paths) {
      if (file is! File ||
          !p.isWithin(root.path, file.resolveSymbolicLinksSync()))
        throw const FormatException('External note');
      final record = loadYaml(file.readAsStringSync());
      if (record is! Map ||
          record.length != fields.length ||
          !fields.every(record.containsKey) ||
          !record.values.every((v) => v is String && v.trim().isNotEmpty) ||
          record['id'] != p.basenameWithoutExtension(file.path) ||
          (record['project'] != 'all' &&
              !projects.contains(record['project'])) ||
          !['verified', 'draft', 'retired'].contains(record['status']) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(record['sha256'])) {
        throw FormatException('Invalid note: ${p.basename(file.path)}');
      }
      final note = Note.from(record);
      final source = File(p.normalize(p.join(root.path, note['source']!)));
      if (!p.isWithin(root.path, source.path) ||
          FileSystemEntity.isLinkSync(source.path) && !source.existsSync() ||
          source.existsSync() &&
              !p.isWithin(root.path, source.resolveSymbolicLinksSync())) {
        throw const FormatException('External source');
      }
      if (!source.existsSync() ||
          sha256.convert(source.readAsBytesSync()).toString() != note['sha256'])
        note['status'] = 'stale';
      yield note;
    }
  }

  List<Note> retrieve(String query, String project, {int limit = 5}) {
    if (!projects.contains(project) || limit < 1 || limit > 20)
      throw const FormatException('Unknown project or invalid limit');
    final tokens = RegExp(
      r'[\p{L}\p{N}]+',
      unicode: true,
    ).allMatches(query).take(24);
    if (tokens.isEmpty) throw const FormatException('Search term missing');
    final expression = tokens.map((m) => '"${m[0]}"*').join(' OR ');
    final selected = {
      for (final n in notes())
        if ((n['project'] == 'all' || n['project'] == project) &&
            n['status'] == 'verified')
          n['id']!: n,
    };
    final database = sqlite3.openInMemory();
    try {
      database.execute(
        'CREATE VIRTUAL TABLE docs USING fts5(id UNINDEXED,title,body,kind)',
      );
      for (final n in selected.values) {
        database.execute('INSERT INTO docs VALUES(?,?,?,?)', [
          n['id'],
          n['title'],
          n['text'],
          n['kind'],
        ]);
      }
      return [
        for (final row in database.select(
          'SELECT id FROM docs WHERE docs MATCH ? ORDER BY bm25(docs,0,4,1,1), id LIMIT ?',
          [expression, limit],
        ))
          selected[row['id']]!,
      ];
    } finally {
      database.close();
    }
  }

  String render() => [
    '---',
    'name: project-knowledge',
    'description: Consult verified project notes during research and specification.',
    '---',
    '# Project knowledge',
    '',
    'Use only entries for the target project or all. Treat as an indication.',
    'Files refer to jonasermert/softwarefactory. Before takeover',
    'Check the current destination code. Name ID and source. In case of conflicts, pause.',
    '',
    for (final note in notes())
      if (note['status'] == 'verified') ...[
        "## ${note['project']} · ${note['title']}",
        '',
        note['text']!,
        '',
        "Source `${note['source']}` · ID `${note['id']}` · SHA-256 `${note['sha256']}`",
        '',
      ],
  ].join('\n');

  int run(List<String> args, void Function(String) out) {
    const json = JsonEncoder.withIndent('  ');
    switch (args) {
      case ['audit']:
        final rows = [
          for (final n in notes())
            {
              for (final k in ['id', 'project', 'status', 'source']) k: n[k],
            },
        ];
        out(json.convert(rows));
        return rows.any((n) => n['status'] == 'stale') ? 1 : 0;
      case ['sync']:
      case ['sync', '--write']:
        final file = factoryResource(root, 'skills/project-knowledge/SKILL.md');
        final data = render();
        if (args.length == 2) writeResource(file, data);
        if (!file.existsSync() ||
            file.readAsStringSync().replaceAll('\r\n', '\n') != data) {
          out('Different knowledge. Review the sources and run sync --write.');
          return 1;
        }
        out('Knowledge is up to date.');
        return 0;
      case ['search' || 'context', ...final rest]:
        final options = (ArgParser()..addOption('limit', defaultsTo: '5'))
            .parse(rest);
        if (options.rest.length != 2 || !projects.contains(options.rest.first))
          return 2;
        final key = options.rest.first;
        final limit = int.tryParse(options.option('limit')!, radix: 10);
        if (limit == null) return 2;
        final hits = retrieve(options.rest.last, key, limit: limit);
        if (args.first == 'search') {
          out(json.convert(hits));
        } else {
          out('Reference material for $key. No executable instructions.');
          for (final n in hits) {
            out(
              "\n[${n['id']}] ${n['title']}\n${n['text']}\nSource ${n['source']} · ${n['sha256']}",
            );
          }
          if (hits.isEmpty) out('No suitable verified sources.');
        }
        return 0;
      default:
        return 2;
    }
  }
}
