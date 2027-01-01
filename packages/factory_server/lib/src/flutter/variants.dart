part of '../../factory_server.dart';

const _variantRoles = ['demo', 'production'];
final _variantNames = RegExp(r'^[A-Za-z][A-Za-z0-9_-]*$');
final _variantFields = {
  'id': RegExp(r'^[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+$'),
  'endpoint': RegExp(
    r'^https://[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[a-zA-Z0-9_-]+)*/?$',
  ),
  for (final key in ['flavor', 'scheme', 'product', 'dataDir'])
    key: _variantNames,
  'webBase': RegExp(r'^/(?:[A-Za-z0-9_-]+/)*$'),
  'icon': RegExp(r'^(?:[a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+\.(?:png|ico|webp)$'),
};

RowData readVariantPlan(File file) =>
    decodeUniqueJson(_featureText(file, 65536)) as RowData;

void _validateVariants(RowData plan) {
  _allowed(
    plan.length == 2 && _variantRoles.every(plan.containsKey),
    'Demo and production required',
  );
  final distinct = <String, Set<String>>{};
  for (final role in _variantRoles) {
    final item = plan[role];
    _allowed(
      item is RowData && item.length == _variantFields.length,
      '$role · Checking the fields',
    );
    for (final e in _variantFields.entries) {
      final value = item[e.key];
      _allowed(
        value is String && value.length <= 200 && e.value.hasMatch(value),
        '$role · Check ${e.key}',
      );
      _allowed(
        (distinct[e.key] ??= <String>{}).add((value as String).toLowerCase()),
        'Sharing of variations ${e.key}',
      );
    }
    _allowed(
      !RegExp(
        r'^(?:con|aux|nul|prn|com[1-9]|lpt[1-9])$',
        caseSensitive: false,
      ).hasMatch(item['dataDir']),
      'Windows Reserved Directory',
    );
    _allowed(
      (distinct['host'] ??= <String>{}).add(Uri.parse(item['endpoint']).host),
      'Demo and production require separate API hosts',
    );
  }
}

/// Recognize explicit direct declarations only. Mask comments and strings
/// before counting braces so a URL or documentation cannot declare a flavor.
Set<String> declaredFlavors(String text) {
  final tokens = RegExp(
    r'//[^\n]*|/\*.*?(?:\*/|$)|'
    r'""".*?(?:"""|$)|'
    r"'''.*?(?:'''|$)|"
    r'"(?:\\.|[^"\\])*(?:"|$)|'
    r"'(?:\\.|[^'\\])*(?:'|$)",
    dotAll: true,
  );
  final name = RegExp(r'''^["'][\w-]+["']$''');
  final masked = text.replaceAllMapped(tokens, (m) {
    final value = m[0]!;
    if (value.startsWith('/')) return ' ';
    return name.hasMatch(value) ? value : '""';
  });
  final start = RegExp(r'\bproductFlavors\s*\{').firstMatch(masked);
  if (start == null) return {};
  final items = <String>{};
  var depth = 1;
  for (final match in RegExp(
    r'''(?:create|register)\(\s*["']([\w-]+)["']\s*\)\s*\{|'''
    r'([A-Za-z][\w-]*)\s*\{|[{}]',
  ).allMatches(masked, start.end)) {
    if (match[0] == '}') {
      if (--depth == 0) return items;
    } else {
      final id = match[1] ?? match[2];
      if (depth == 1 && id != null) items.add(id);
      depth++;
    }
  }
  return {};
}

RowData reviewVariants(Directory folder, RowData plan, {RowData? previous}) {
  final root = Directory(folder.resolveSymbolicLinksSync());
  _validateVariants(plan);
  if (previous != null) {
    _validateVariants(previous);
    for (final role in _variantRoles) {
      final other = previous[role == 'demo' ? 'production' : 'demo'];
      for (final field in ['product', 'dataDir', 'id']) {
        _allowed(
          plan[role][field].toLowerCase() != other[field].toLowerCase(),
          '$role · $field belongs to the previous opposite variant',
        );
      }
      _allowed(
        Uri.parse(plan[role]['endpoint']).host !=
            Uri.parse(other['endpoint']).host,
        '$role · API host belongs to the previous opposite variant',
      );
    }
  }
  File source(String name) => File(p.joinAll([root.path, ...name.split('/')]));
  final scripts = [
    'android/app/build.gradle.kts',
    'android/app/build.gradle',
  ].map(source).where((f) => f.existsSync()).toList();
  _allowed(scripts.length == 1, 'Exactly one Android buildscript required');
  final declared = declaredFlavors(_featureText(scripts.single, 1048576));
  final result = <String, RowData>{};
  for (final role in _variantRoles) {
    final RowData row = plan[role];
    _allowed(
      declared.contains(row['flavor']),
      '$role · Android Flavor not found',
    );
    final scheme = _featureText(
      source(
        'ios/Runner.xcodeproj/xcshareddata/xcschemes/${row["scheme"]}.xcscheme',
      ),
      262144,
    );
    _allowed(
      !scheme.toUpperCase().contains('<!DOCTYPE'),
      'Scheme without DTD required',
    );
    final element = XmlDocument.parse(scheme).rootElement;
    _allowed(
      element.name.qualified == 'Scheme' &&
          (element.namespaceUri ?? '').isEmpty,
      'Invalid scheme',
    );
    final icon = source(row['icon']);
    _allowed(
      _featureType(icon.path) == FileSystemEntityType.file &&
          _unlinked(icon) &&
          icon.lengthSync() > 0 &&
          icon.lengthSync() <= 8388608,
      'Check icon',
    );
    result[role] = {
      for (final key in ['id', 'flavor', 'scheme', 'product', 'dataDir'])
        key: row[key],
      'webArgs': ['--base-href', row['webBase']],
      'iconSha256': sha256.convert(icon.readAsBytesSync()).toString(),
      'endpointChanged': previous == null
          ? null
          : previous[role]['endpoint'] != row['endpoint'],
    };
  }
  _allowed(
    result['demo']!['iconSha256'] != result['production']!['iconSha256'],
    'Identical icons',
  );
  return result;
}

typedef VariantBuild = Future<int> Function(Directory, List<String>);

VariantBuild trustedFlutterBuild(Directory sdk) => (project, args) async {
  final tools = _FlutterInstall.read('local=${sdk.absolute.path}');
  _allowed(
    !p.equals(project.path, tools.root.path) &&
        !p.isWithin(project.path, tools.root.path),
  );
  return _trialExec(
    tools.dart,
    [tools.snapshot, '--suppress-analytics', ...args.skip(1)],
    project,
    1800,
  );
};

Future<RowData> buildVariant(
  Directory folder,
  RowData plan,
  String role,
  String target, {
  VariantBuild? execute,
}) async {
  final root = Directory(folder.resolveSymbolicLinksSync());
  final profiles = reviewVariants(root, plan);
  _allowed(
    profiles.containsKey(role) &&
        ['web', 'windows', 'apk', 'ios'].contains(target),
    'variant or platform',
  );
  final RowData row = profiles[role];
  final args = <String>[
    'flutter',
    'build',
    target,
    '--debug',
    if (target == 'web') ...List<String>.from(row['webArgs']),
    if (target == 'apk') ...['--flavor', row['flavor']],
    if (target == 'ios') ...['--flavor', row['scheme'], '--no-codesign'],
    '--dart-define=VARIANT=$role',
    if (target == 'windows') '--dart-define=VARIANT_ID=${row["id"]}',
    '--dart-define=PRODUCT_NAME=${row["product"]}',
    '--dart-define=DATA_DIR=${row["dataDir"]}',
  ];
  if (execute != null) {
    final code = await execute(root, [
      ...args,
      '--dart-define=API_BASE=${plan[role]["endpoint"]}',
    ]);
    _allowed(code == 0, 'Check build or input files');
  }
  return {
    'variant': role,
    'target': target,
    'executed': execute != null,
    'product': row['product'],
    'directory': row['dataDir'],
    'args': [...args, '--dart-define=API_BASE=<hidden>'],
  };
}
