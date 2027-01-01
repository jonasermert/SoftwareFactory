part of '../../factory_server.dart';

/// Facts for the setup guide on the start page. The steps are derived from
/// what really exists, so an interrupted setup continues where it stopped.
extension SetupGuide on Dashboard {
  File get _guideMarker =>
      File(p.join(db.file.parent.path, 'setup-guide-hidden'));
  bool get guideHidden =>
      FileSystemEntity.typeSync(_guideMarker.path, followLinks: false) !=
      FileSystemEntityType.notFound;

  RowData setupGuide() {
    final folders = <String, String>{};
    try {
      folders.addAll(links());
    } catch (_) {
      // The Checkouts tab explains a damaged list.
    }
    folders.removeWhere(
      (key, _) => !'${board.projects[key]?['type']}'.startsWith('flutter-'),
    );
    RowData? check;
    try {
      check = checks
          .summaries(folders.keys.toSet())
          .firstWhereOrNull(
            (row) => ['analyze', 'test', 'coverage'].contains(row['mode']),
          );
    } catch (_) {
      // Unreadable history counts as no result. The check itself reports it.
    }
    final active = checks.activeKey;
    final key = folders.containsKey(active)
        ? active
        : check?['key'] ?? (folders.keys.toList()..sort()).firstOrNull;
    String? directory;
    try {
      if (key != null)
        directory = packageRoot(
          Directory(folders[key]!),
          board.projects[key]!,
        ).path;
    } catch (_) {
      // The dialog cannot start a check without a readable folder.
    }
    final packages = directory == null
        ? null
        : _packageConfig(directory, folders[key]!);
    // A failure from before the packages were installed says nothing about
    // the code.
    if (packages != null &&
        check?['status'] == 'failed' &&
        packages.lastModifiedSync().isAfter(DateTime.parse(check!['started'])))
      check = null;
    final findings = check?['findings'];
    return {
      'project': key,
      'directory': directory,
      'tools': checks.enabled,
      if (container) 'container': true,
      if (flutterMissing) 'flutter': false,
      'packages': packages != null,
      if (packages == null && directory != null)
        if (_flutterContainer case final name?)
          'install':
              'docker exec -w ${_shellWord(directory)} $name flutter pub get',
      if (!checks.enabled && !container)
        'command': Platform.isWindows
            ? r"$env:FACTORY_WEB_TOOLS = '1'; dart run tools/start.dart"
            : 'FACTORY_WEB_TOOLS=1 sh start.sh',
      'running': active != null && active == key,
      if (check != null)
        'check': {
          'mode': check['mode'],
          'status': check['status'],
          // Analysis that fails without a finding never reached the code.
          'complete':
              check['status'] == 'passed' ||
              check['status'] == 'failed' &&
                  packages != null &&
                  (findings is! Map || findings.values.any((n) => n != 0)),
        },
    };
  }

  RowData changeGuide(RowData data, RowData actor) {
    if (actor['role'] != 'admin') throw const Denied();
    final hidden = data['hidden'];
    _require(_keys(data, {'action', 'hidden'}) && hidden is bool);
    try {
      if (hidden as bool && !guideHidden)
        _guideMarker.createSync(exclusive: true);
      if (!hidden && guideHidden) _guideMarker.deleteSync();
    } on FileSystemException {
      throw const CheckFailure('storage');
    }
    return {'hidden': hidden};
  }
}

/// Result of `flutter pub get`. In a pub workspace it is in a parent folder.
File? _packageConfig(String directory, String root) {
  final top = Directory(root).resolveSymbolicLinksSync();
  for (var dir = directory; ; dir = p.dirname(dir)) {
    final file = File(p.join(dir, '.dart_tool', 'package_config.json'));
    if (file.existsSync()) return file;
    if (p.equals(dir, top) || !p.isWithin(top, dir)) return null;
  }
}

/// Set by compose/compose.flutter.yaml, where Flutter runs in its own container.
String? get _flutterContainer {
  final name = Platform.environment['FACTORY_FLUTTER_CONTAINER'] ?? '';
  return RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]*$').hasMatch(name) ? name : null;
}

String _shellWord(String value) => RegExp(r'^[a-zA-Z0-9_./-]+$').hasMatch(value)
    ? value
    : "'${value.replaceAll("'", r"'\''")}'";
