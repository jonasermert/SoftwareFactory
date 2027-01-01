part of '../../factory_server.dart';

extension _FlutterScan on _OperationsPage {
  Future<List<RowData>> scanFlutter() async {
    final cards = [
      _card(
        'Testing the Flutter project',
        [
          'Read the last commit of the linked checkout.',
          'Static notes on imports, tests, platforms, text and dependencies.',
          'Routes and semantics are line-based clues. ARB comparison with app_en.arb.',
        ],
        actions: [
          if (operator) ...[
            _choice('Checking the roots of the project', 'scan', '', {}, {
              'Package': 'pubspec.yaml',
            }),
            _choice('Checking the subpacket', 'scan', '', {
              'Package': 'apps/demo/pubspec.yaml',
            }),
          ],
        ],
      ),
    ];
    if (op == '') return cards;
    requireRole();
    _allowed(op == 'scan');
    final tree = await reportTree();
    final String package = fields['Package'];
    _allowed(
      tree.files.containsKey(package) &&
          p.posix.basename(package) == 'pubspec.yaml',
      'Path of the pubspec.yaml Specify in the commit.',
    );
    final prefix = package.substring(0, package.length - 'pubspec.yaml'.length);
    final spec = await tree.manifest(package);
    final selected = <String, String>{}, skipped = <String>[];
    var bytes = 0;
    for (final path in tree.files.keys.sorted()) {
      if (!path.startsWith(prefix)) continue;
      final relative = path.substring(prefix.length);
      final source =
          ['lib/', 'test/', 'integration_test/'].any(relative.startsWith) &&
          (relative.endsWith('.dart') || relative.endsWith('.arb'));
      if (!source &&
          !const [
            lab.androidManifest,
            'openapi.json',
            'pubspec.lock',
          ].contains(relative))
        continue;
      final info = tree.files[path]!;
      if (!const ['100644', '100755'].contains(info['mode']) ||
          info['size'] > 262144) {
        skipped.add(relative);
        continue;
      }
      bytes += info['size'] as int;
      _allowed(
        selected.length < 200 && bytes <= 4000000,
        'Package too big. Selecting a smaller part package.',
      );
      selected[relative] = await tree.blob(path);
    }
    final parents = (await _inspectGit(tree.root, [
      '--no-replace-objects',
      'rev-list',
      '--parents',
      '-n',
      '1',
      tree.head,
    ])).split(' ').skip(1);
    var changed = selected.keys.sorted();
    var previousAndroid = '<manifest/>';
    if (parents.isNotEmpty) {
      _sha(parents.first);
      final delta = await _inspectGit(tree.root, [
        '--no-replace-objects',
        'diff',
        '--no-ext-diff',
        '--no-textconv',
        '--no-renames',
        '--name-only',
        '-z',
        parents.first,
        tree.head,
      ]);
      changed = delta
          .split('\x00')
          .where((s) => s.isNotEmpty && s.startsWith(prefix))
          .map((s) => s.substring(prefix.length))
          .sorted();
      if (selected.containsKey(lab.androidManifest)) {
        final old = await _ReportTree.read(tree.root, parents.first);
        final path = prefix + lab.androidManifest;
        if (old.files.containsKey(path)) previousAndroid = await old.blob(path);
      }
    }
    final lock = selected.containsKey('pubspec.lock')
        ? await tree.manifest('${prefix}pubspec.lock')
        : <String, dynamic>{'packages': {}};
    final result = lab.flutterScan(
      head: tree.head,
      package: package,
      spec: spec,
      lock: lock,
      selected: selected,
      changed: changed,
      skipped: skipped,
      bytes: bytes,
      index: tree.files.keys.where((s) => s.startsWith(prefix)),
      previousAndroid: previousAndroid,
    );
    _allowed(
      app.links()[project] == tree.root.path &&
          await app.checkoutHead(project) == tree.head,
    );
    cards.add(
      _report("${result['name']} · ${tree.head.substring(0, 10)}", result, [
        "${selected.length} Files · ${skipped.length} Skipped",
        "${result['cycles'].length} Cycles · ${result['unresolved'].length} Unresolved internal references",
        "${result['suggested'].length} Test recommendations · ${result['checkLabels'].length} Check labels",
        'SHA-256 · ${_orderHash(result)}',
      ]),
    );
    return cards;
  }
}
