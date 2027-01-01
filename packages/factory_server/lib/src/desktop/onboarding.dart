part of '../../factory_server.dart';

Future<Map<String, RowData>> _scanPackages(_ReportTree tree) async {
  final profiles = <String, RowData>{};
  for (final path in tree.files.keys.where(
    (v) => v == 'pubspec.yaml' || v.endsWith('/pubspec.yaml'),
  )) {
    final spec = await tree.manifest(path);
    final prefix = path.substring(0, path.length - 'pubspec.yaml'.length);
    final sdk = spec['environment']?['sdk'];
    final deps =
        (spec['dependencies'] as Map? ?? {}).keys.cast<String>().toList()
          ..sort();
    _allowed(
      spec['name'] is String &&
          spec['name'].isNotEmpty &&
          sdk is String &&
          sdk.isNotEmpty,
    );
    final flutter = deps.contains('flutter');
    final app =
        tree.files.containsKey('${prefix}lib/main.dart') ||
        !flutter &&
            spec['publish_to'] == 'none' &&
            tree.files.keys.any(
              (f) => f.startsWith('${prefix}bin/') && f.endsWith('.dart'),
            );
    profiles[path] = {
      'name': spec['name'],
      'sdk': sdk,
      'dependencies': deps,
      'kind': "${flutter ? 'Flutter' : 'Dart'} ${app ? 'app' : 'package'}",
      'tests':
          tree.files.keys
              .where(
                (f) =>
                    (f.startsWith('${prefix}test/') ||
                        f.startsWith('${prefix}integration_test/')) &&
                    f.endsWith('_test.dart'),
              )
              .toList()
            ..sort(),
    };
  }
  return profiles;
}

RowData _registerProject(
  File config,
  String key,
  RowData item,
  String head,
  String? confirm,
) {
  _allowed(config.existsSync() && !FileSystemEntity.isLinkSync(config.path));
  final bytes = config.readAsBytesSync(), mode = config.statSync().mode;
  final source = utf8.decode(bytes);
  final existing = parseProjectRegistry(source);
  _allowed(!existing.containsKey(key), 'Project already registered');
  // Quoted JSON scalars prevent catalog input from introducing YAML syntax.
  final text =
      "${existing.isEmpty ? '' : source}\n${jsonEncode(key)}:\n${item.entries.map((e) => '  ${e.key}: ${jsonEncode(e.value)}').join('\n')}\n";
  final token = _orderHash([
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    item,
    key,
    head,
  ]);
  final dir = config.parent.createTempSync('.register-');
  try {
    final candidate = File(p.join(dir.path, p.basename(config.path)))
      ..writeAsStringSync(text, flush: true);
    _allowed(
      const DeepCollectionEquality().equals(
        parseProjectRegistry(candidate.readAsStringSync()),
        {...existing, key: item},
      ),
    );
    if (confirm != null) {
      _protect(candidate.path, mode & 0x1ff);
      _allowed(
        confirm == token &&
            !FileSystemEntity.isLinkSync(config.path) &&
            const ListEquality<int>().equals(bytes, config.readAsBytesSync()),
        'Preview no longer current',
      );
      candidate.renameSync(config.path);
    }
    return {
      'add': {key: item},
      'head': head,
      'confirmation': token,
      'applied': confirm != null,
    };
  } finally {
    dir.deleteSync(recursive: true);
  }
}

Future<RowData> onboardProject(File catalog, List<String> args) async {
  final options =
      (ArgParser()
            ..addOption('key')
            ..addOption('scope')
            ..addOption('manifest')
            ..addOption('confirm')
            ..addFlag('trusted-test', negatable: false))
          .parse(args);
  final [path, repository] = options.rest;
  final root = Directory(path);
  final key = options.option('key'), scope = options.option('scope') ?? '';
  final confirm = options.option('confirm'),
      trusted = options.flag('trusted-test');
  _allowed(validRepository(repository));
  Future<String> checkedHead() async {
    await verifyGitOrigin(root, repository);
    return _inspectGit(root, ['rev-parse', 'HEAD']);
  }

  final head = await checkedHead();
  final temp = await Directory.systemTemp.createTemp('onboard-');
  try {
    final copy = await _isolatedCopy(root, head, temp, 'source');
    final profiles = await _scanPackages(await _ReportTree.read(copy, head));
    _allowed(
      profiles.isNotEmpty &&
          const DeepCollectionEquality().equals(
            profiles,
            await _scanPackages(await _ReportTree.read(root, head)),
          ),
    );
    if (key == null) {
      _allowed(confirm == null && !trusted);
      return profiles;
    }
    final manifest = options.option('manifest') ?? profiles.keys.singleOrNull;
    final info = profiles[manifest];
    _allowed(
      info != null &&
          scope.trim().isNotEmpty &&
          RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(key),
    );
    final item = <String, dynamic>{
      'repository': repository,
      'name': info!['name'],
      'type': info['kind'].toString().toLowerCase().replaceAll(' ', '-'),
      'scope': scope,
      if (manifest != 'pubspec.yaml') 'directory': p.posix.dirname(manifest!),
    };
    final check = inspectCheckout(copy, item);
    if (trusted) {
      final flutter = item['type'].startsWith('flutter');
      final tool = _tool(
        flutter
            ? (Platform.isWindows ? 'flutter.bat' : 'flutter')
            : (Platform.isWindows ? 'dart.exe' : 'dart'),
      );
      _allowed(tool != null);
      for (final cmd in [
        ['pub', 'get', '--offline'],
        ['test'],
      ]) {
        _allowed(
          await _trialExec(tool!, cmd, packageRoot(copy, item), 900) == 0,
        );
      }
    }
    _allowed(await checkedHead() == head);
    return {
      'plan': _registerProject(catalog, key, item, head, confirm),
      'check': check,
    };
  } finally {
    await temp.delete(recursive: true);
  }
}

extension _Onboarding on _OperationsPage {
  Future<List<RowData>> onboarding() async {
    final tree = await linkedTree();
    if (tree == null) return [_card('Assign Verified Working Copy First', [])];
    if (op.isEmpty)
      return [
        _card(
          'Checking package folders',
          [tree.head],
          actions: [if (admin) _choice('Search for packages', 'scan')],
        ),
      ];
    requireRole(adminOnly: true);
    final profiles = await _scanPackages(tree);
    final people = (await members()).keys.toList()..sort();
    const platforms = ['Windows', 'Linux', 'macOS'];
    final cards = <RowData>[
      if (profiles.isEmpty) _card('No package found', []),
    ];
    for (final e in profiles.entries) {
      final info = e.value;
      cards.add(
        _report(
          e.key,
          info,
          [
            info['kind'],
            info['sdk'],
            _literal(info['dependencies']),
            _literal(info['tests']),
          ],
          actions: [
            _choice(
              'Simulated task',
              'plan',
              '',
              {'Person': people, 'Environment': platforms},
              {'Path': e.key},
            ),
          ],
        ),
      );
    }
    if (['plan', 'confirm'].contains(op)) {
      final path = fields['Path'];
      _allowed(
        profiles.containsKey(path) &&
            people.contains(fields['Person']) &&
            platforms.contains(fields['Environment']),
      );
      final plan = {
        'commit': tree.head,
        'package': profiles[path],
        'settings': fields,
      };
      final before = await get('onboarding', path);
      final token = _orderHash([before, plan]);
      if (op == 'confirm') {
        _allowed(ref == token && await app.checkoutHead(project) == tree.head);
        await save('onboarding', path, plan);
        cards.add(_card('Test profile stored', [path]));
      } else {
        cards.add(
          _report(
            'Preview',
            {'before': before, 'after': plan},
            [
              _literal(before),
              '→ ${_literal(plan)}',
              profiles[path]!['tests'].isEmpty
                  ? 'No test found'
                  : 'Test targets available',
            ],
            actions: [
              _choice(
                'Applying the test profile',
                'confirm',
                token,
                {},
                fields,
              ),
            ],
          ),
        );
      }
    }
    return cards;
  }
}
