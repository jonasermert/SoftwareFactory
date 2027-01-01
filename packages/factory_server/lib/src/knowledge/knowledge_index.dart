part of '../../factory_server.dart';

/// Lets administrators switch source search on for connected projects and keeps
/// their indexes up to date. Projects named in `FACTORY_KNOWLEDGE` stay under
/// the control of the operator, who builds their index on the command line.
class ProjectKnowledge {
  ProjectKnowledge(this.app);
  final Dashboard app;
  final _waiting = <String>{};
  final _issues = <String, ({String code, String? head})>{};
  String? _active;
  Future<void>? running;
  bool _closed = false;

  File get _file =>
      File(p.join(app.db.file.parent.path, 'knowledge-projects.json'));

  /// Project keys with the repository they were switched on for. Another
  /// repository under the same key has to be switched on again.
  Map<String, String> _stored() {
    if (!_file.existsSync()) return {};
    _ensure(!FileSystemEntity.isLinkSync(_file.path), 'storage');
    final data = jsonDecode(_file.readAsStringSync());
    _ensure(
      data is RowData && data.values.every((v) => v is String),
      'storage',
    );
    return Map<String, String>.from(data);
  }

  void _save(Map<String, String> projects) {
    _ensure(!FileSystemEntity.isLinkSync(_file.path), 'storage');
    final tmp = File('${_file.path}.${_identifier()}')
      ..createSync(exclusive: true);
    try {
      _protect(tmp.path, 0x180);
      tmp.writeAsStringSync(jsonEncode(projects), flush: true);
      tmp.renameSync(_file.path);
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }

  bool _chosen(String key) {
    final repository = app.board.projects[key]?['repository'];
    try {
      return repository != null && _stored()[key] == repository;
    } catch (_) {
      // A damaged list must not open the sources of any project.
      return false;
    }
  }

  /// The connected folder. Software Factory itself can be read from the
  /// checkout it was started from, which an installed package does not have.
  String? _folder(String key) {
    if (app.links()[key] case final path?) return path;
    final root = app.index.root.path;
    return key == 'softwarefactory' &&
            FileSystemEntity.typeSync(p.join(root, '.git')) !=
                FileSystemEntityType.notFound
        ? root
        : null;
  }

  /// Why the search cannot be switched on yet.
  String? _obstacle(String key) => _folder(key) != null
      ? null
      : key == 'softwarefactory'
      ? 'installed'
      : 'checkout';

  bool building(String key) => _active == key || _waiting.contains(key);

  Future<void> close() async {
    _closed = true;
    _waiting.clear();
    await running;
  }

  Future<RowData> search(
    String key,
    Object? query,
    Object? mode, {
    required bool admin,
  }) async {
    final managed = app.shared.contains(key);
    if (!managed && !_chosen(key))
      return {
        'status': 'disabled',
        'hits': [],
        if (admin) 'issue': ?_obstacle(key),
      };
    final result = await app.index.search(key, query: query, mode: mode);
    if (managed) return {...result, 'managed': true};
    final status = result['status'];
    if (status == 'missing') {
      if (!_issues.containsKey(key)) _queue(key);
    } else if (status == 'stale') {
      // Retry a failed build only when there is something new to read.
      if (_issues[key]?.head != result['current']) _queue(key);
    }
    final issue = _issues[key]?.code;
    return {
      ...result,
      if (building(key))
        'building': true
      else if (issue != null)
        'issue': issue,
    };
  }

  /// Switches the search on or off, or builds the index again.
  Future<RowData> change(
    RowData data,
    Future<RowData> Function() authorize,
  ) async {
    final actor = await authorize();
    if (actor['role'] != 'admin') throw const Denied();
    final key = data['project'] as String, action = data['action'];
    if (!['enable', 'disable', 'build'].contains(action))
      throw const FormatException();
    if (app.shared.contains(key)) throw const FormatException();
    final repository = app.board.projects[key]!['repository'] as String;
    if (action == 'disable') {
      _save(_stored()..remove(key));
      _waiting.remove(key);
      _issues.remove(key);
      // A build that is still running removes its own result.
      if (_active != key) app.index.discard(key);
      return {'status': 'disabled', 'hits': []};
    }
    if (action == 'build' && !_chosen(key)) throw const FormatException();
    if (_obstacle(key) case final issue?)
      return {
        'status': _chosen(key) ? 'missing' : 'disabled',
        'hits': [],
        'issue': issue,
      };
    if (action == 'enable') _save({..._stored(), key: repository});
    _issues.remove(key);
    _queue(key);
    return search(key, '', 'hybrid', admin: true);
  }

  void _queue(String key) {
    if (_closed || building(key)) return;
    _waiting.add(key);
    _start();
  }

  void _start() {
    running ??= _work().whenComplete(() {
      running = null;
      // A project can arrive between the last build and this point.
      if (_waiting.isNotEmpty && !_closed) _start();
    });
  }

  Future<void> _work() async {
    while (_waiting.isNotEmpty && !_closed) {
      final key = _active = _waiting.first;
      _waiting.remove(key);
      try {
        await _build(key);
      } finally {
        _active = null;
      }
    }
  }

  Future<void> _build(String key) async {
    final profile = app.board.projects[key];
    String? folder, head;
    try {
      folder = _folder(key);
      if (folder == null || profile == null)
        throw const CheckFailure('checkout');
      head = await checkoutGit(Directory(folder), ['rev-parse', 'HEAD']);
      await _train(
        app.index.root.path,
        app.index.state.path,
        key,
        jsonEncode(
          _projectFields(profile, [
            'repository',
            'type',
            'name',
            'directory',
            'required',
          ]),
        ),
        folder,
      );
      _issues.remove(key);
    } catch (error) {
      _issues[key] = (
        code: switch (error) {
          CheckFailure(:final code) => code,
          IndexLimit() => 'limit',
          _ => 'failed',
        },
        head: head,
      );
    }
    // Someone may have switched the search off in the meantime.
    if (!_chosen(key)) {
      _issues.remove(key);
      app.index.discard(key);
    }
  }

  /// Reading and weighing the sources takes seconds and would block every
  /// request. The isolate gets plain values only.
  static Future<void> _train(
    String root,
    String state,
    String key,
    String profile,
    String folder,
  ) => Isolate.run(() async {
    final index = CheckoutIndex(Directory(root), Directory(state), {
      key: jsonDecode(profile) as RowData,
    }, links: () => {key: folder});
    try {
      await index.build(key);
    } on IndexLimit {
      // Longer sections, with documents and code apart, leave more room.
      await index.build(key, compact: true, partitioned: true);
    }
  });
}
