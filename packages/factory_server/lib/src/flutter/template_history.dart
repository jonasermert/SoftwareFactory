part of '../../factory_server.dart';

const _originFile = '.factory-template.json';
const _ignoredFolders = {
  '.git',
  '.dart_tool',
  'build',
  '.gradle',
  '.idea',
  '.pub-cache',
};
const _sameTemplate = DeepCollectionEquality();
typedef TemplateFiles = Map<String, List<int>>;
typedef TemplateDecision = String Function(String path);

bool _ignoredPart(String name) =>
    _ignoredFolders.contains(name) || name.startsWith('.env');

Directory _templateRoot(Directory dir) {
  _allowed(
    !FileSystemEntity.isLinkSync(dir.path) && dir.existsSync(),
    'Check linked files first',
  );
  return Directory(dir.resolveSymbolicLinksSync());
}

RowData _origin(Directory root) {
  final data = _toolJson(File(p.join(root.path, _originFile)));
  for (final key in ['source', 'version']) {
    _allowed(
      data[key] is String && (data[key] as String).trim().isNotEmpty,
      'Source and version required',
    );
  }
  final names = data['generated'];
  _allowed(names is List, 'File list required');
  final unique = <String>{};
  for (final name in names) {
    _allowed(
      name is String &&
          RegExp(r'^[a-zA-Z0-9._/-]+$').hasMatch(name) &&
          name != _originFile &&
          name
              .split('/')
              .every(
                (part) =>
                    !_ignoredPart(part) &&
                    part != '' &&
                    part != '.' &&
                    part != '..',
              ),
      'Inadmissible template path',
    );
    _allowed(unique.add(name), 'Duplicate file');
  }
  return data;
}

TemplateFiles _templateFiles(Directory dir) {
  final files = <String, List<int>>{};
  void visit(Directory folder, String prefix) {
    for (final entry in folder.listSync(followLinks: false)) {
      final name = p.basename(entry.path);
      if (_ignoredPart(name)) continue;
      _allowed(_unlinked(entry), 'Check linked files first');
      final key = '$prefix$name';
      if (entry is Directory) {
        visit(entry, '$key/');
      } else if (key != _originFile) {
        _allowed(
          entry is File &&
              _featureType(entry.path) == FileSystemEntityType.file,
        );
        files[key] = (entry as File).readAsBytesSync();
      }
    }
  }

  visit(dir, '');
  return files;
}

class _TemplateRevision {
  _TemplateRevision(this.meta, TemplateFiles files) {
    for (final name in meta['generated']) {
      _allowed(files.containsKey(name), 'Incomplete template inventory');
      generated[name] = files[name]!;
    }
  }
  final RowData meta;
  final TemplateFiles generated = {};
  String get version => meta['version'];
  Map<String, String> get renames =>
      Map<String, String>.from(meta['renames'] ?? {});
}

List<_TemplateRevision> _templateChain(List<Directory> roots) {
  _allowed(roots.length >= 2, 'At least two templates required');
  final chain = <_TemplateRevision>[];
  final versions = <String>{};
  for (final root in roots) {
    final meta = _origin(root);
    _allowed(
      versions.add(meta['version']) &&
          (chain.isEmpty ||
              meta['source'] == chain.first.meta['source'] &&
                  meta['previous'] == chain.last.version),
      'Version chain interrupted',
    );
    chain.add(_TemplateRevision(meta, _templateFiles(root)));
  }
  return chain;
}

class _TemplatePlan {
  _TemplatePlan(
    TemplateFiles old,
    TemplateFiles local,
    TemplateFiles incoming,
    Map<String, String> renames,
    TemplateDecision? choose,
  ) {
    _allowed(
      renames.keys.every(old.containsKey) &&
          renames.values.toSet().length == renames.length,
      'Ambiguous renaming',
    );
    for (final item in renames.entries) {
      _allowed(
        incoming.containsKey(item.value) &&
            !incoming.containsKey(item.key) &&
            !old.containsKey(item.value) &&
            !local.containsKey(item.value),
        'Renaming collides',
      );
    }
    TemplateFiles remap(TemplateFiles source) => {
      for (final item in source.entries)
        renames[item.key] ?? item.key: item.value,
    };
    final base = remap(old);
    files = remap(local);
    for (final name in ({...base.keys, ...incoming.keys}.toList()..sort())) {
      final before = base[name], mine = files[name], next = incoming[name];
      final unchanged = _sameTemplate.equals(mine, before);
      final agreed = _sameTemplate.equals(mine, next);
      if (agreed || _sameTemplate.equals(next, before)) {
        changes[name] = !unchanged && !agreed ? 'local' : 'same';
        continue;
      }
      final choice = unchanged ? 'new' : choose?.call(name) ?? 'conflict';
      _allowed(
        ['local', 'new', 'conflict'].contains(choice),
        'Decision missing',
      );
      changes[name] = choice;
      if (choice == 'new') {
        if (next == null) {
          files.remove(name);
        } else {
          files[name] = next;
        }
      }
    }
  }
  late final TemplateFiles files;
  final changes = <String, String>{};
  List<String> get conflicts => [
    for (final pair in changes.entries)
      if (pair.value == 'conflict') pair.key,
  ];
}

void _writeOrigin(File path, RowData meta) {
  path.createSync(exclusive: true);
  path.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(meta),
    flush: true,
  );
}

void _verifyTemplateCopy(Directory dir, TemplateFiles files, RowData meta) {
  _allowed(
    _sameTemplate.equals(_templateFiles(dir), files) &&
        _sameTemplate.equals(_origin(dir), meta),
    'Copy not reproducible',
  );
}

Directory _templateCopy(
  Directory temp,
  String name,
  TemplateFiles files,
  RowData meta,
) {
  final dir = Directory(p.join(temp.path, name));
  _allowed(_featureType(dir.path) == FileSystemEntityType.notFound);
  dir.createSync();
  for (final item in files.entries) {
    final path = p.joinAll([dir.path, ...item.key.split('/')]);
    _allowed(p.isWithin(dir.path, path));
    final dest = File(path);
    dest.parent.createSync(recursive: true);
    _allowed(_unlinked(dest.parent));
    dest.createSync(exclusive: true);
    dest.writeAsBytesSync(item.value);
  }
  _writeOrigin(File(p.join(dir.path, _originFile)), meta);
  _verifyTemplateCopy(dir, files, meta);
  return dir;
}

RowData recordTemplate(Directory project, Directory template) {
  final base = _templateRoot(template), root = _templateRoot(project);
  final meta = _origin(base);
  final revision = _TemplateRevision(meta, _templateFiles(base));
  final local = _templateFiles(root);
  _allowed(
    revision.generated.isNotEmpty &&
        revision.generated.entries.every(
          (e) => _sameTemplate.equals(local[e.key], e.value),
        ),
    'Origin not proven',
  );
  final stage = root.createTempSync('.template-');
  try {
    final candidate = File(p.join(stage.path, _originFile));
    _writeOrigin(candidate, meta);
    _moveNew(candidate, File(p.join(root.path, _originFile)));
  } finally {
    stage.deleteSync(recursive: true);
  }
  return {
    'source': meta['source'],
    'version': meta['version'],
    'files': revision.generated.length,
  };
}

RowData exportTemplates(
  Directory project,
  List<Directory> templates,
  Directory output, {
  TemplateDecision? choose,
}) {
  final root = _templateRoot(project);
  final sources = templates.map(_templateRoot).toList();
  final target = Directory(
    p.join(
      output.absolute.parent.resolveSymbolicLinksSync(),
      p.basename(output.path),
    ),
  );
  _allowed(
    _featureType(target.path) == FileSystemEntityType.notFound &&
        [
          root,
          ...sources,
        ].every((source) => !p.isWithin(source.path, target.path)),
    'Choose a new destination outside the sources',
  );
  final versions = _templateChain(sources);
  final first = versions.first.meta;
  _allowed(_sameTemplate.equals(_origin(root), first), 'Other project base');
  final initial = _templateFiles(root);
  var current = initial;
  final steps = <RowData>[];
  for (var i = 1; i < versions.length; i++) {
    final next = versions[i];
    final plan = _TemplatePlan(
      versions[i - 1].generated,
      current,
      next.generated,
      next.renames,
      choose,
    );
    steps.add({'version': next.version, 'changes': plan.changes});
    if (plan.conflicts.isNotEmpty)
      return {'steps': steps, 'conflicts': plan.conflicts, 'exported': false};
    current = plan.files;
  }
  _verifyTemplateCopy(root, initial, first);
  final temp = target.parent.createTempSync('.template-');
  try {
    final stage = Directory(p.join(temp.path, 'result'))..createSync();
    _protect(stage.path, 0x1c0);
    _templateCopy(stage, 'updated', current, versions.last.meta);
    _templateCopy(stage, 'rollback', initial, first);
    _verifyTemplateCopy(root, initial, first);
    _moveNew(stage, target);
  } finally {
    temp.deleteSync(recursive: true);
  }
  return {'steps': steps, 'conflicts': [], 'exported': true};
}

Future<RowData> trialTemplate(
  Directory base,
  Directory project,
  Directory incoming, {
  TemplateDecision? choose,
  CandidateTest? test,
}) async {
  final root = _templateRoot(project);
  final [before, after] = _templateChain([
    _templateRoot(base),
    _templateRoot(incoming),
  ]);
  _allowed(
    _sameTemplate.equals(before.meta, _origin(root)),
    'Version chain interrupted',
  );
  final local = _templateFiles(root);
  final plan = _TemplatePlan(
    before.generated,
    local,
    after.generated,
    after.renames,
    choose,
  );
  // Report changes under their original names, even after resolving a rename.
  final generated = before.generated.keys.toList()..sort();
  final tests = <String, int>{};
  final report = <String, dynamic>{
    'localChanges': {
      for (final name in generated)
        if (!_sameTemplate.equals(local[name], before.generated[name]))
          name: local.containsKey(name) ? 'modified' : 'deleted',
    },
    'generated': generated,
    'source': before.meta['source'],
    'versions': [before.version, after.version],
    'changes': plan.changes,
    'renames': after.renames,
    'handwritten':
        local.keys.where((name) => !before.generated.containsKey(name)).toList()
          ..sort(),
    'conflicts': plan.conflicts,
    'tests': tests,
    'restored': false,
  };
  if (plan.conflicts.isNotEmpty) return report;
  final temp = _templateRoot(Directory.systemTemp.createTempSync('template-'));
  try {
    for (final (label, files, meta) in [
      ('before', local, before.meta),
      ('after', plan.files, after.meta),
      ('rollback', local, before.meta),
    ]) {
      final copy = _templateCopy(temp, label, files, meta);
      if (test != null && label != 'rollback') tests[label] = await test(copy);
    }
    report['restored'] = true;
  } finally {
    temp.deleteSync(recursive: true);
  }
  return report;
}
