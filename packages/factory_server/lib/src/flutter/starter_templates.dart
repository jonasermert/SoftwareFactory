part of '../../factory_server.dart';

final _reservedPackages =
    '''abstract as assert async augment await base break case catch class const continue
covariant default deferred do dynamic else enum export extends extension external factory false
final finally for get hide if implements import in interface is late library mixin native new null
of on operator part required rethrow return sealed set show static super switch sync this throw
true try type typedef var void when while with yield dart flutter test pub'''
        .split(RegExp(r'\s+'))
        .toSet();

bool _templateComponent(dynamic value) =>
    value is String &&
    RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,80}$').hasMatch(value) &&
    !value.endsWith('.') &&
    !RegExp(
      r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$',
      caseSensitive: false,
    ).hasMatch(value);

RowData starterTemplate(String text) {
  final item = decodeUniqueJson(text) as RowData;
  _allowed(
    _keys(item, {
      'name',
      'version',
      'source',
      'license',
      'platforms',
      'features',
      'files',
    }),
  );
  for (final key in ['name', 'version', 'source', 'license']) {
    _allowed(_candidateLabel(item[key]) && item[key].runes.length <= 200);
  }
  _allowed(
    RegExp(r'^\d+\.\d+\.\d+(?:-[a-zA-Z0-9.-]+)?$').hasMatch(item['version']),
  );
  for (final key in ['features', 'platforms']) {
    final values = item[key] as List;
    _allowed(
      values.length <= 32 &&
          values.every(_templateComponent) &&
          values.toSet().length == values.length,
    );
  }
  const platforms = {'android', 'ios', 'web', 'macos', 'windows', 'linux'};
  _allowed(
    item['platforms'].isNotEmpty && platforms.containsAll(item['platforms']),
  );
  final files = item['files'] as RowData;
  final names = files.keys.map((v) => v.toLowerCase()).toSet();
  _allowed(
    names.length == files.length && files.isNotEmpty && files.length <= 128,
  );
  for (final e in files.entries) {
    final parts = e.key.split('/');
    _allowed(
      e.value is String &&
          parts.length <= 12 &&
          parts.every(_templateComponent) &&
          !names.any((parent) => e.key.toLowerCase().startsWith('$parent/')),
    );
  }
  return item;
}

bool _unlinked(FileSystemEntity entity) =>
    !FileSystemEntity.isLinkSync(entity.path) &&
    p.equals(entity.absolute.path, entity.resolveSymbolicLinksSync());

Future<(Map<String, RowData>, int)> _templates(
  Directory state,
  String project,
) async {
  _allowed(_templateComponent(project));
  final parent = Directory(
        p.join(state.resolveSymbolicLinksSync(), 'templates'),
      ),
      root = Directory(p.join(parent.path, project));
  final found = <String, RowData>{};
  if (!parent.existsSync() ||
      !_unlinked(parent) ||
      !root.existsSync() ||
      !_unlinked(root))
    return (found, 0);
  final entries = await root.list(followLinks: false).take(65).toList();
  _allowed(entries.length <= 64, 'Maximal 64 Templates per project.');
  var skipped = 0;
  for (final folder in entries.sortedBy((e) => e.path)) {
    try {
      final file = File(p.join(folder.path, 'template.json'));
      _allowed(
        folder is Directory &&
            _unlinked(folder) &&
            file.existsSync() &&
            _unlinked(file) &&
            file.lengthSync() <= 131072,
      );
      final identity = await _storageIdentity(file);
      _allowed(identity != null);
      final bytes = await file.openRead(0, 131073).expand((v) => v).toList();
      _allowed(
        bytes.length <= 131072 &&
            _unlinked(file) &&
            identity == await _storageIdentity(file),
      );
      final item = starterTemplate(utf8.decode(bytes));
      found[_orderHash(item)] = item;
    } catch (_) {
      skipped++;
    }
  }
  return (found, skipped);
}

RowData starterPlan(RowData fields, RowData item) {
  _allowed(
    _keys(fields, {'Package', 'Organization', 'Platforms', 'Features'}),
    'Check input fields.',
  );
  final name = (fields['Package'] as String).trim(),
      org = (fields['Organization'] as String).trim();
  _allowed(
    name.length <= 60 &&
        RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$').hasMatch(name) &&
        !_reservedPackages.contains(name),
    'Package · Use lower case, numeric and underscore. Avoiding Reserved Names.',
  );
  _allowed(
    org.length <= 120 &&
        RegExp(r'^[a-z][a-z0-9]*(?:\.[a-z][a-z0-9]*)+$').hasMatch(org),
    'Organization · For example, the example.',
  );
  List<String> select(String k) {
    final raw = (fields[k] as String).trim();
    if (k == 'Features' && raw == '-') return [];
    final choices = raw.split(',').map((v) => v.trim()).toList();
    _allowed(
      choices.every((v) => item[k.toLowerCase()].contains(v)) &&
          choices.toSet().length == choices.length,
      '$k · Select only offered values once.',
    );
    return choices..sort();
  }

  return {
    'package': name,
    'organization': org,
    'platforms': select('Platforms'),
    'features': select('Features'),
  };
}

Map<String, String> starterIds(RowData plan) {
  final name = plan['package'] as String,
      parts = name.split('_'),
      prefix = plan['organization'];
  return {
    'dart': name,
    if (plan['platforms'].contains('android')) 'android': '$prefix.$name',
    if (plan['platforms'].contains('ios'))
      'ios':
          '$prefix.${parts.first}${parts.skip(1).map((v) => v[0].toUpperCase() + v.substring(1)).join()}',
  };
}

Set<String> _nativeIds(Directory root, String kind) {
  final android = kind == 'android';
  final paths = android
      ? ['android/app/build.gradle', 'android/app/build.gradle.kts']
      : ['ios/Runner.xcodeproj/project.pbxproj'];
  final pattern = RegExp(
    android
        ? r'''^\s*applicationId\s*(?:=\s*)?["']([a-zA-Z0-9_.]+)["']'''
        : r'^\s*PRODUCT_BUNDLE_IDENTIFIER\s*=\s*"?([a-zA-Z0-9.-]+)"?\s*;',
    multiLine: true,
  );
  return {
    for (final path in paths)
      for (final file in [File(p.join(root.path, path))])
        if (file.existsSync() &&
            _unlinked(file) &&
            file.lengthSync() <= 1048576)
          for (final m in pattern.allMatches(file.readAsStringSync())) m[1]!,
  };
}

List<int> _renderTemplate(String text, RowData plan) {
  for (final key in ['package', 'organization', 'platforms', 'features']) {
    final v = plan[key];
    text = text.replaceAll('{{$key}}', v is List ? v.join(', ') : v);
  }
  _allowed(!text.contains('{{'), 'Unknown master placeholder.');
  return utf8.encode(text);
}

Future<String> _fileChange(Directory root, String name, List<int> bytes) async {
  try {
    var path = root.path;
    for (final part in name.split('/')) {
      final folder = Directory(path);
      if (!folder.existsSync() || !_unlinked(folder)) return 'locked';
      var found = false;
      await for (final entry in folder.list(followLinks: false)) {
        final actual = p.basename(entry.path);
        if (actual.toLowerCase() != part.toLowerCase()) continue;
        if (actual != part) return 'Conflict';
        found = true;
      }
      if (!found) return 'new';
      path = p.join(path, part);
      if (!_unlinked(File(path))) return 'locked';
    }
    final file = File(path);
    if (!file.existsSync() || await _storageIdentity(file) == null)
      return 'locked';
    if (file.lengthSync() != bytes.length) return 'Conflict';
    final data = await file
        .openRead(0, bytes.length + 1)
        .expand((v) => v)
        .toList();
    return const ListEquality().equals(data, bytes) ? 'identical' : 'Conflict';
  } catch (_) {
    return 'locked';
  }
}

extension _StarterTemplates on _OperationsPage {
  Future<RowData> _idComparison(Map<String, String> wanted) async {
    final collisions = <String>[], unknown = <String>[];
    final links = app.links();
    for (final e in app.board.projects.entries) {
      final profile = e.value, key = e.key;
      final type = profile['type'] as String;
      if (profile['available'] == false ||
          !_visible(key) ||
          !(type.startsWith('dart-') || type.startsWith('flutter-')))
        continue;
      final values = <String, Set<String>>{
        'dart': {profile['name']},
      };
      if (type == 'flutter-app') {
        final kinds = wanted.keys.where((v) => v != 'dart');
        for (final kind in kinds) {
          values[kind] = {};
        }
        try {
          if (links[key] != null &&
              await app.checkoutHead(key) != null &&
              app.links()[key] == links[key]) {
            final dir = packageRoot(Directory(links[key]!), profile);
            for (final kind in kinds) {
              values[kind] = _nativeIds(dir, kind);
            }
          }
        } catch (_) {
          /* Preserve an explicit unknown when a file cannot be inspected. */
        }
      }
      for (final entry in wanted.entries) {
        final ids = values[entry.key];
        if (ids == null) continue;
        if (ids.isEmpty) {
          unknown.add('$key · ${entry.key}');
        } else if (ids.any(
          (v) => v.toLowerCase() == entry.value.toLowerCase(),
        )) {
          collisions.add('$key · ${entry.key} · ${entry.value}');
        }
      }
    }
    return {'ids': wanted, 'collisions': collisions, 'unknown': unknown};
  }

  Future<List<RowData>> starters() async {
    if (op.isNotEmpty)
      requireRole(
        adminOnly: [
          'install',
          'recordBuild',
          'generate',
          'discard',
        ].contains(op),
      );
    final (items, skipped) = await _templates(db.file.parent, project);
    if (op.isNotEmpty)
      _allowed(items.containsKey(ref), 'Submission modified. Please reload.');
    final cards = [
      _card('Local project templates', [
        '${items.length} Templates · $skipped invalid or linked',
        'Profile folders · templates/$project/<version>/template.json',
      ]),
    ];
    for (final e in items.entries) {
      final id = e.key, item = e.value, files = e.value['files'] as RowData;
      final active = ref == id;
      final meta = {...item}..remove('files');
      cards.add(
        _report(
          "${item['name']} · ${item['version']}",
          {...meta, 'sha256': id},
          [
            item['source'],
            item['license'],
            item['platforms'].join(', '),
            '${files.length} Files · ${id.substring(0, 12)}',
          ],
        ),
      );
      if (!operator) continue;
      final key = _orderHash([actor['name'], id]);
      if (active && op == 'options')
        await save('starterDraft', key, starterPlan(fields, item));
      final plan = await get('starterDraft', key);
      String choices(List values) =>
          values.isEmpty ? 'None' : values.join(', ');
      cards.add(
        _card(
          "Project design · ${item['name']} ${item['version']}",
          [
            "Platforms · ${choices(item['platforms'])}",
            "Features · ${choices(item['features'])} · Minus sign for no selection",
          ],
          actions: [
            _choice('Testing and storing design', 'options', id, {
              'Package': 'my_app',
              'Organization': 'de.beispiel',
              'Platforms': choices(item['platforms']),
              'Features': '-',
            }),
          ],
        ),
      );
      if (plan == null) {
        _allowed(
          !active ||
              !['generate', 'discard', 'install', 'recordBuild'].contains(op),
        );
        continue;
      }
      cards.add(
        _report(
          plan['package'],
          {...plan, 'template': id},
          [
            plan['organization'],
            choices(plan['platforms']),
            "Features · ${choices(plan['features'])}",
          ],
        ),
      );
      final wanted = starterIds(plan), token = _orderHash(plan);
      cards.add(
        _card(
          'Proposed identifiers',
          [for (final e in wanted.entries) '${e.key} · ${e.value}'],
          actions: [
            _choice('Checking visible projects', 'ids', id, {}, {
              'plan': token,
            }),
          ],
        ),
      );
      if (op == 'ids' && active) {
        _allowed(fields['plan'] == token, 'Draft modified.');
        final result = await _idComparison(wanted);
        cards.add(
          _report('Registry identifiers', result, [
            'Only visible projects and statically readable identifiers',
            for (final v in result['collisions']) 'Conflict · $v',
            for (final v in result['unknown']) 'Open · $v',
            if (result['collisions'].isEmpty) 'No known collision',
          ]),
        );
      }
      cards.addAll(await _starterActions(id, item, plan));
      cards.add(
        _card(
          "File Preview · ${item['name']}",
          ['Comparison with the current checkout. No changes.'],
          actions: [
            _choice('Compare files', 'diff', id, {}, {'plan': token}),
          ],
        ),
      );
      if (op == 'diff' && active) {
        _allowed(fields['plan'] == token, 'Draft modified.');
        final path = app.links()[project],
            head = await app.checkoutHead(project);
        _allowed(
          path != null && head != null && app.links()[project] == path,
          'Link a checkout first for file comparison.',
        );
        final root = packageRoot(
          Directory(path!),
          app.board.projects[project]!,
        );
        final rows = <RowData>[];
        for (final name in files.keys.sorted()) {
          final content = _renderTemplate(files[name], plan);
          rows.add({
            'path': name,
            'state': await _fileChange(root, name, content),
            'size': content.length,
            'sha256': sha256.convert(content).toString(),
          });
        }
        _allowed(
          app.links()[project] == path &&
              await app.checkoutHead(project) == head,
        );
        cards.add(
          _report(
            'Scheduled files',
            {
              'template': id,
              'project': project,
              'head': head,
              'plan': plan,
              'files': rows,
            },
            [
              head,
              for (final row in rows)
                "${row['state']} · ${row['path']} · ${row['size']} Byte",
            ],
          ),
        );
      }
    }
    return cards;
  }
}
