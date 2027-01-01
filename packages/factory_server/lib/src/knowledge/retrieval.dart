part of '../../factory_server.dart';

const _vocabulary = '''
login anmelden anmeldung sign authentication authentifizierung
password passwort passwörter kennwort
session sessions sitzung sitzungen
zugriff berechtigung berechtigungen rechte permissions permission access
coverage linecoverage testabdeckung codeabdeckung lcov
fehler fehlschlag error failure failed
reparatur reparaturen korrektur repair fix
kosten kostenübersicht cost costs preis
aufgabe aufgaben task tasks karte karten
benutzer benutzerkonto account accounts user users nutzer
suche suchen search retrieval finden
speicher speichern persistenz storage datenbank database sqlite
prüfung prüfungstest test tests prüfen testen
auslastung utilization
laufzeit duration dauer
freigabe freigeben zulassung approval approved
''';
final _aliases = {
  for (final line in _vocabulary.trim().split('\n'))
    for (final word in line.split(' ')) word: line.split(' ').first,
};
final _stopWords =
    ('der die das den dem des ein eine einer und oder zu mit im in von für wie ist ich kann '
            'the a an for to on of with as is and or if else return self this final const def void')
        .split(' ')
        .toSet();
final _wordPattern = RegExp(r'[\p{L}\p{N}]{2,64}', unicode: true);
List<String> _tokens(String text) {
  final split = text
      .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .toLowerCase()
      .replaceAll('ß', 'ss')
      .replaceAll('ς', 'σ');
  return _wordPattern
      .allMatches(split)
      .map((m) => m[0]!)
      .whereNot(_stopWords.contains)
      .toList();
}

Map<String, double> _unit(Map<String, num> vector) {
  final norm = sqrt(vector.values.map((v) => v * v).sum);
  return {
    for (final e in vector.entries) e.key: e.value / (norm == 0 ? 1 : norm),
  };
}

Map<String, double> _vector(
  List<String> words,
  RowData idf,
  RowData contexts,
  bool semantic,
) {
  final vector = <String, num>{};
  final counts = <String, int>{};
  for (final word in words) {
    counts[word] = (counts[word] ?? 0) + 1;
  }
  void add(String key, num value) {
    vector[key] = (vector[key] ?? 0) + value;
  }

  for (final entry in counts.entries) {
    final term = _aliases[entry.key] ?? entry.key;
    final weight = (1 + log(entry.value)) * (idf[term] ?? 1);
    add('w:${entry.key}', weight);
    if (semantic) {
      add('t:$term', weight);
      for (final e in (contexts[term] as Map? ?? {}).entries) {
        add('c:${e.key}', .65 * weight * e.value);
      }
    }
  }
  return _unit(vector);
}

RowData _train(List<RowData> chunks) {
  final freq = <String, int>{}, pairs = <String, Map<String, int>>{};
  final documents = <List<String>>[];
  for (final chunk in chunks) {
    final path = _tokens(chunk['path']);
    final words = [..._tokens(chunk['text']), ...path, ...path];
    documents.add(words);
    final terms = words.map((w) => _aliases[w] ?? w).toList();
    for (final term in terms.toSet()) {
      freq[term] = (freq[term] ?? 0) + 1;
    }
    for (final (i, word) in terms.indexed) {
      final neighbors = pairs[word] ??= {};
      for (var j = max(0, i - 3); j < min(terms.length, i + 4); j++) {
        final neighbor = terms[j];
        if (neighbor != word)
          neighbors[neighbor] = (neighbors[neighbor] ?? 0) + 1;
      }
    }
  }
  final idf = {
    for (final e in freq.entries)
      e.key: 1 + log((1 + chunks.length) / (1 + e.value)),
  };
  final contexts = <String, Map<String, double>>{};
  for (final e in pairs.entries) {
    final neighbors = e.value.entries.toList();
    mergeSort(neighbors, compare: (a, b) => b.value.compareTo(a.value));
    contexts[e.key] = _unit(Map.fromEntries(neighbors.take(10)));
  }
  for (final (i, chunk) in chunks.indexed) {
    for (final mode in ['hybrid', 'literal']) {
      chunk[mode] = _vector(documents[i], idf, contexts, mode == 'hybrid');
    }
  }
  return {'chunks': chunks, 'idf': idf, 'contexts': contexts};
}

bool _selectedSource(String path) {
  if (!RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9._/-]*$').hasMatch(path)) return false;
  final parts = path.split('/');
  if (parts.any(
    (part) =>
        part.startsWith('.') ||
        ['vendor', 'build', 'node_modules'].contains(part),
  ))
    return false;
  if (RegExp(
    r'secret|credential|firebase_options|\.g\.dart$|\.freezed\.dart$',
    caseSensitive: false,
  ).hasMatch(path))
    return false;
  return ['README.md', 'ROADMAP.md', 'CHANGELOG.md'].contains(path) ||
      parts.first == 'docs' && path.endsWith('.md') ||
      [
            'lib',
            'bin',
            'scripts',
            'packages',
            'apps',
            'src',
          ].contains(parts.first) &&
          ['.dart', '.py', '.md'].any(path.endsWith) &&
          !parts.any(['test', 'tests'].contains);
}

Iterable<RowData> _sections(
  String path,
  String content, {
  bool compact = false,
}) sync* {
  final lines = content.split(
    RegExp(r'\r\n|[\n\r\v\f\x1c-\x1e\x85\u2028\u2029]'),
  );
  if (lines.last.isEmpty) lines.removeLast();
  int start = 0;
  RowData section(String text, int end) => {
    'path': path,
    'start': start + 1,
    'end': end,
    'text': text,
  };
  while (start < lines.length) {
    if (lines[start].runes.length > 1300) {
      final chars = lines[start].runes.toList();
      for (var i = 0; i < chars.length; i += 1300) {
        final fragment = String.fromCharCodes(
          chars,
          i,
          min(i + 1300, chars.length),
        );
        if (_tokens(fragment).isNotEmpty) yield section(fragment, start + 1);
      }
      start++;
      continue;
    }
    var end = start, size = 0;
    while (end < min(start + 24, lines.length)) {
      size += lines[end].runes.length + (end == start ? 0 : 1);
      if (end > start &&
          ((!compact && lines[end].startsWith('#')) || size > 1300))
        break;
      end++;
    }
    final body = lines.sublist(start, end).join('\n');
    if (_tokens(body).isNotEmpty) yield section(body, end);
    start = end;
  }
}

/// The project does not fit into one local index.
class IndexLimit extends FormatException {
  const IndexLimit(super.message);
}

/// Independent corpora for explicitly requested cross-language searches.
/// Do not silently drop sources when a corpus reaches its budget.
class _Corpus {
  int bytes = 0, files = 0;
  final chunks = <RowData>[];
  void reserve(int length) {
    bytes += length;
    if (bytes > 4000000 || files >= 1000)
      throw const IndexLimit('Too much source data for the local index');
  }

  void add(Iterable<RowData> parts) {
    files++;
    for (final section in parts) {
      if (chunks.length >= 5000) throw const IndexLimit('Too many sections');
      chunks.add(section);
    }
  }
}

class CheckoutIndex {
  CheckoutIndex(this.root, this.state, this.projects, {this.links});
  final Directory root, state;

  /// Folders connected in the dashboard. They come before the folders that an
  /// operator registered on the command line.
  final Map<String, String> Function()? links;
  final Map<String, Map<String, dynamic>> projects;

  File _file(String key) {
    if (!projects.containsKey(key) || p.basename(key) != key)
      throw const FormatException('Unknown project');
    return File(p.join(state.path, 'knowledge', '$key.json'));
  }

  /// Removes the copy of the sources that an index contains.
  void discard(String key) {
    final file = _file(key);
    if (FileSystemEntity.isLinkSync(file.parent.path))
      throw const FormatException('Linked index');
    if (file.existsSync()) file.deleteSync();
  }

  Directory _checkout(String key) {
    if (links?.call()[key] case final path?)
      return Directory(Directory(path).resolveSymbolicLinksSync());
    final file = File(p.join(state.path, 'projects.json'));
    if (FileSystemEntity.isLinkSync(file.path))
      throw const FormatException('Linked registration');
    if (file.existsSync()) {
      final links = jsonDecode(file.readAsStringSync()) as RowData;
      final path = links[key];
      if (path != null) {
        if (path is! String || !p.isAbsolute(path))
          throw const FormatException('Invalid registration');
        return Directory(Directory(path).resolveSymbolicLinksSync());
      }
    }
    if (key == 'softwarefactory') return root;
    throw const FormatException('Linking Project First to Projects Add');
  }

  Future<RowData> build(
    String key, {
    bool compact = false,
    bool partitioned = false,
  }) async {
    final dest = _file(key), dir = _checkout(key);
    final info = await identifyDartCheckout(dir, projects[key]!);
    final head = info['head'] as String;
    if (!RegExp(r'^[0-9a-f]{40,64}$').hasMatch(head))
      throw const FormatException('Invalid HEAD');
    final names = await Process.run('git', [
      '-C',
      dir.path,
      '--no-replace-objects',
      'ls-tree',
      '-rlz',
      head,
    ], stdoutEncoding: null);
    if (names.exitCode != 0)
      throw const FormatException('Git checkout inspection failed');
    var skipped = 0;
    final corpora = [_Corpus(), if (partitioned) _Corpus()];
    for (final entry
        in utf8.decode(names.stdout, allowMalformed: true).split('\x00')) {
      if (entry.isEmpty) continue;
      final tab = entry.indexOf('\t');
      final meta = entry.substring(0, tab).split(RegExp(r'\s+'));
      final path = entry.substring(tab + 1);
      if (!_selectedSource(path) ||
          meta[1] != 'blob' ||
          !['100644', '100755'].contains(meta[0]))
        continue;
      final length = int.parse(meta.last);
      if (length > 256000) {
        skipped++;
        continue;
      }
      final corpus = corpora[partitioned && path.endsWith('.md') ? 1 : 0];
      corpus.reserve(length);
      final blob = await Process.run('git', [
        '-C',
        dir.path,
        '--no-replace-objects',
        'cat-file',
        'blob',
        meta[2],
      ], stdoutEncoding: null);
      if (blob.exitCode != 0 || blob.stdout.length != length)
        throw const FormatException('Invalid git object');
      String text;
      try {
        text = utf8.decode(blob.stdout);
      } on FormatException {
        skipped++;
        continue;
      }
      if (text.contains('\x00') ||
          RegExp(
            r'^-----BEGIN .*PRIVATE KEY-----',
            multiLine: true,
          ).hasMatch(text)) {
        skipped++;
        continue;
      }
      corpus.add(_sections(path, text, compact: compact));
    }
    final metadata = {
      'project': key,
      'repository': info['repository'],
      'head': head,
      'files': corpora.map((v) => v.files).sum,
      'chunks': corpora.map((v) => v.chunks.length).sum,
      'skipped': skipped,
      'version': partitioned ? 2 : 1,
      'created':
          '${DateTime.now().toUtc().toIso8601String().substring(0, 19)}+00:00',
    };
    await _privateDirectory(dest.parent);
    if (FileSystemEntity.isLinkSync(dest.path))
      throw const FormatException('Linked index');
    final tmp = File('${dest.path}.${_identifier()}')
      ..createSync(exclusive: true);
    try {
      _protect(tmp.path, 0x180);
      if (!partitioned) {
        tmp.writeAsStringSync(
          jsonEncode({'meta': metadata, ..._train(corpora.single.chunks)}),
          flush: true,
        );
      } else {
        // One atomic publication, one trained corpus in memory at a time.
        final out = tmp.openSync(mode: FileMode.write);
        try {
          out.writeStringSync('{"meta":${jsonEncode(metadata)},"partitions":[');
          for (final (i, corpus) in corpora.indexed) {
            if (i != 0) out.writeStringSync(',');
            out.writeStringSync(jsonEncode(_train(corpus.chunks)));
            corpus.chunks.clear();
          }
          out.writeStringSync(']}');
          out.flushSync();
        } finally {
          out.closeSync();
        }
      }
      await verifyGitOrigin(dir, info['repository'] as String);
      if (_checkout(key).resolveSymbolicLinksSync() !=
              dir.resolveSymbolicLinksSync() ||
          await checkoutGit(dir, ['rev-parse', 'HEAD']) != head) {
        throw const FormatException('HEAD has changed during construction');
      }
      tmp.renameSync(dest.path);
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
    return metadata;
  }

  Future<RowData> search(
    String key, {
    Object? query = '',
    Object? mode = 'hybrid',
    int limit = 5,
  }) async {
    final path = _file(key);
    if (!['hybrid', 'literal'].contains(mode) ||
        query is! String ||
        query.runes.length > 240 ||
        limit < 1 ||
        limit > 10)
      throw const FormatException('Invalid search parameters');
    try {
      if (FileSystemEntity.isLinkSync(path.parent.path) ||
          FileSystemEntity.isLinkSync(path.path))
        throw const FormatException();
      if (!path.existsSync()) return {'status': 'missing', 'hits': []};
      final dir = _checkout(key), repo = projects[key]!['repository'] as String;
      await verifyGitOrigin(dir, repo);
      final current = await checkoutGit(dir, ['rev-parse', 'HEAD']);
      final result = await Isolate.run(
        () =>
            _rank(path.path, repo, key, current, query, mode as String, limit),
      );
      if (result['status'] == 'ready') {
        await verifyGitOrigin(dir, repo);
        if (await checkoutGit(dir, ['rev-parse', 'HEAD']) != current)
          throw const FormatException();
      }
      return result;
    } catch (_) {
      return {'status': 'unavailable', 'hits': []};
    }
  }

  static RowData _rank(
    String path,
    String repo,
    String key,
    String current,
    String query,
    String mode,
    int limit,
  ) {
    final data = jsonDecode(File(path).readAsStringSync()) as RowData;
    final meta = data['meta'] as RowData;
    if (meta['project'] != key ||
        meta['repository'] != repo ||
        ![1, 2].contains(meta['version']))
      throw const FormatException();
    if (meta['head'] != current)
      return {'status': 'stale', 'meta': meta, 'current': current, 'hits': []};
    final split = meta['version'] == 2;
    final corpora = split
        ? (data['partitions'] as List).cast<RowData>()
        : [data];
    if (split &&
        (corpora.length != 2 ||
            corpora.map((c) => (c['chunks'] as List).length).sum !=
                meta['chunks']))
      throw const FormatException();
    final ranked = <(num, RowData)>[];
    for (final (i, corpus) in corpora.indexed) {
      if ((corpus['chunks'] as List).length > 5000)
        throw const FormatException();
      if (split &&
          (corpus['chunks'] as List).any(
            (c) => c['path'].endsWith('.md') != (i == 1),
          ))
        throw const FormatException();
      final q = _vector(
        _tokens(query),
        corpus['idf'],
        corpus['contexts'],
        mode == 'hybrid',
      );
      if (q.isNotEmpty) {
        for (final chunk in corpus['chunks'] as List) {
          final weights = chunk[mode] as Map;
          final score = q.entries
              .map((e) => ((weights[e.key] ?? 0) as num) * e.value)
              .sum;
          if (score >= 0.01) ranked.add((score, chunk as RowData));
        }
      }
    }
    mergeSort(ranked, compare: (a, b) => b.$1.compareTo(a.$1));
    final hits = <RowData>[];
    for (final (score, chunk) in ranked.take(limit)) {
      final file = chunk['path'] as String;
      if (!_selectedSource(file) ||
          chunk['start'] is! int ||
          chunk['end'] is! int ||
          chunk['text'] is! String ||
          chunk['text'].runes.length > 1300)
        throw const FormatException();
      hits.add({
        ..._projectFields(chunk, ['path', 'start', 'end', 'text']),
        'score': double.parse(score.toStringAsFixed(4)),
        'url':
            'https://github.com/$repo/blob/$current/$file#L${chunk["start"]}-L${chunk["end"]}',
      });
    }
    return {'status': 'ready', 'meta': meta, 'hits': hits};
  }

  Future<int> run(List<String> args) async {
    final parser = ArgParser()
      ..addOption('mode', defaultsTo: 'hybrid', allowed: ['literal', 'hybrid'])
      ..addFlag('compact', negatable: false)
      ..addFlag('partitioned', negatable: false)
      ..addOption('limit', defaultsTo: '5');
    final options = parser.parse(args);
    final rest = options.rest;
    if (rest.length < 2 ||
        ((options['compact'] || options['partitioned']) &&
            rest.first != 'index') ||
        rest.length > 3 ||
        !['status', 'find', 'index', 'bundle'].contains(rest.first))
      throw const FormatException('Invalid arguments');
    if (['find', 'bundle'].contains(rest.first) &&
        (rest.length != 3 || rest.last.isEmpty))
      throw const FormatException('Search term missing');
    final limit = int.parse(options['limit']);
    var result = rest.first == 'index'
        ? await build(
            rest[1],
            compact: options['compact'],
            partitioned: options['partitioned'],
          )
        : await search(
            rest[1],
            query: rest.elementAtOrNull(2) ?? '',
            mode: options['mode'],
            limit: limit,
          );
    if (rest.first == 'bundle') result = sourceBundle(result);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
    return (result['status'] ?? 'ready') == 'ready' ? 0 : 2;
  }
}
