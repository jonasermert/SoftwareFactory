part of '../../factory_server.dart';

Future<List<int>> _downloadPubFeed() async {
  final client = HttpClient();
  Future<List<int>> fetch() async {
    final req = await client.getUrl(
      Uri.https('osv-vulnerabilities.storage.googleapis.com', '/Pub/all.zip'),
    );
    req.followRedirects = false;
    final response = await req.close();
    _ensure(
      response.statusCode == 200 && response.contentLength <= _feedLimit,
      'feed',
    );
    final bytes = BytesBuilder(copy: false);
    await for (final block in response) {
      _ensure(bytes.length + block.length <= _feedLimit, 'feed');
      bytes.add(block);
    }
    return bytes.takeBytes();
  }

  try {
    return await fetch().timeout(const Duration(seconds: 8));
  } finally {
    client.close(force: true);
  }
}

String _reportTime(int epoch) => DateTime.fromMillisecondsSinceEpoch(
  epoch * 1000,
  isUtc: true,
).toIso8601String().replaceFirst('.000Z', '+00:00');

Future<Directory> _verifiedPackage(
  Dashboard app,
  String key,
  String path,
) async {
  final profile = app.board.projects[key];
  _ensure(
    profile != null &&
        profile['type'].startsWith('flutter-') &&
        await app.checkoutHead(key) != null &&
        app.links()[key] == path,
    'changed',
  );
  return packageRoot(Directory(path), profile!);
}

class SecurityCenter {
  SecurityCenter(this.app, {this.download = _downloadPubFeed});
  final Dashboard app;
  final Future<List<int>> Function() download;
  final _watch = Stopwatch()..start();
  File get cache => File(p.join(app.index.state.path, 'osv-pub.zip'));
  Timer? _timer;
  Future<void>? running;
  int? _last;
  int _fetched = 0;
  bool _closed = false;
  AdvisoryIndex _index = {};
  RowData result = {'rows': [], 'status': 'idle'};
  List<RowData> warnings = [];
  bool get stale {
    final age = app.access.now() - _fetched;
    return _index.isEmpty || age < 0 || age >= 86400;
  }

  AdvisoryIndex get freshIndex {
    _ensure(!stale, 'securityStale');
    return _index;
  }

  void start() {
    if (_closed || _timer != null) return;
    request();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => request());
  }

  void request({bool force = false, bool rescan = false}) {
    if (_closed || running != null) return;
    if (!force &&
        !rescan &&
        _last != null &&
        _watch.elapsed.inSeconds - _last! < 600)
      return;
    running = scan(force: force).whenComplete(() {
      running = null;
    });
  }

  Future<void> close() async {
    _closed = true;
    _timer?.cancel();
    await running;
  }

  RowData handle(RowData data, RowData user) {
    if (user['role'] != 'admin') throw const Denied();
    final action = data['action'];
    _ensure(['security', 'securityRefresh', 'securityStatus'].contains(action));
    if (action != 'securityStatus')
      request(force: action == 'securityRefresh', rescan: true);
    return {...result, 'running': running != null, 'tools': app.checks.enabled};
  }

  Future<String> _feed(bool force) async {
    final path = cache;
    if (_index.isEmpty &&
        path.existsSync() &&
        !FileSystemEntity.isLinkSync(path.path)) {
      try {
        final stat = path.statSync();
        if (stat.size <= _feedLimit) {
          final bytes = path.readAsBytesSync();
          _index = await Isolate.run(() => decodePubFeed(bytes));
          _fetched = stat.modified.millisecondsSinceEpoch ~/ 1000;
        }
      } catch (_) {
        // A corrupt local cache cannot certify an update.
      }
    }
    if (!force && !stale) return 'current';
    try {
      final bytes = await download();
      final parsed = await Isolate.run(() => decodePubFeed(bytes));
      final tmp = File('${path.path}.${_identifier()}')
        ..createSync(exclusive: true);
      try {
        _protect(tmp.path, 0x180);
        tmp.writeAsBytesSync(bytes, flush: true);
        _ensure(!FileSystemEntity.isLinkSync(path.path), 'storage');
        tmp.renameSync(path.path);
      } finally {
        if (tmp.existsSync()) tmp.deleteSync();
      }
      _index = parsed;
      _fetched = app.access.now();
      return 'current';
    } catch (_) {
      return _index.isEmpty ? 'unavailable' : 'cached';
    }
  }

  Future<void> scan({bool force = false}) async {
    final rows = <RowData>[], alerts = <RowData>[];
    var status = 'unavailable';
    try {
      final links = app.links();
      status = links.isEmpty ? 'empty' : await _feed(force);
      for (final key in links.keys.sorted()) {
        if (!app.board.projects.containsKey(key)) continue;
        final row = <String, dynamic>{
          'key': key,
          'repository': app.board.projects[key]!['repository'],
          'findings': [],
        };
        rows.add(row);
        try {
          final dir = await _verifiedPackage(app, key, links[key]!);
          final packages = _pubFile(dir, 'pubspec.lock')['packages'];
          if (_index.isEmpty) {
            row['error'] = 'feed';
            continue;
          }
          final direct = _directDependencies(dir);
          row.addAll({
            ...inspectPackages(packages, _index),
            'directory': dir.path,
          });
          for (final f in row['findings']) {
            f['upgradable'] = f['direct'] && direct.containsKey(f['name']);
            alerts.add({
              'id': '$key/${f["name"]}/${f["version"]}/${f["id"]}',
              'key': key,
              'package': f['name'],
              'advisory': f['id'],
              'severity': f['severity'],
            });
          }
        } catch (_) {
          row['error'] = 'lock';
        }
      }
    } catch (_) {
      status = 'unavailable';
    }
    _last = _watch.elapsed.inSeconds;
    warnings = [
      for (final severity in _feedLevels)
        ...alerts.where((v) => v['severity'] == severity),
    ].take(50).toList();
    result = {
      'rows': rows,
      'status': status,
      'scanned': _reportTime(app.access.now()),
      'fetched': _fetched == 0 ? null : _reportTime(_fetched),
      'stale': stale,
    };
  }
}
