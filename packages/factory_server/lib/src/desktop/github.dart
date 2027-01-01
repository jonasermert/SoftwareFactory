part of '../../factory_server.dart';

typedef _Source = ({int id, int number, String repo, String fetched});

extension GitHubIssues on Dashboard {
  Future<RowData> githubRequest(
    RowData data,
    Future<RowData> Function() identity,
  ) async {
    final key = data['project'];
    if (key is! String) throw const FormatException();
    final importing = !_keys(data, {'project'});
    Future<RowData> authorize() async {
      final user = await identity();
      if (user['role'] != 'admin' &&
              (!board.projects.containsKey(key) ||
                  !user['projects'].contains(key)) ||
          importing && user['role'] == 'viewer')
        throw const Denied();
      return user;
    }

    final actor = await authorize();
    if (importing) {
      _require(
        _keys(data, {
              'project',
              'action',
              'confirm',
              'repositoryId',
              'number',
              'title',
            }) &&
            data['action'] == 'importIssue' &&
            data['confirm'] == true &&
            validGitHubId(data['repositoryId']) &&
            validGitHubId(data['number']),
      );
    }
    // Never hold the write lock across a remote call.
    final provider = githubFor(actor);
    final view = await provider.get(key);
    return db.write(() async {
      final current = await authorize();
      if (current['sid'] != actor['sid'] || provider != githubFor(current))
        throw const Denied();
      final project = board.projects[key];
      final id = view['repositoryId'];
      if (view['status'] != 'ok' || !validGitHubId(id)) {
        if (project != null) board.unavailable.add(key);
        return importing
            ? {'error': 'Issue not available. Refresh GitHub.'}
            : view;
      }
      final repo = view['canonical'] as String;
      final fetched = view['fetchedAt'] as String;
      if (project == null ||
          project['repository'] != view['repository'] ||
          (project['id'] ?? id) != id)
        throw const Denied();
      _require(validRepository(repo) && DateTime.parse(fetched).isUtc);
      board.unavailable.remove(key);
      final issues = (view['issues'] as List).cast<RowData>();
      for (final item in issues) {
        final number = item['number'] as int;
        if (importing &&
            (data['repositoryId'] != id ||
                data['number'] != number ||
                data['title'] != item['title']))
          continue;
        final row = (await db.rows(
          'SELECT t.id,t.project FROM issue_links l JOIN tasks t ON t.id=l.task WHERE l.repository_id=? AND l.number=?',
          [id, number],
        )).firstOrNull;
        if (row != null) {
          if (row['project'] != key) throw const Denied();
          await db.customStatement(
            'UPDATE issue_links SET repository=?, fetched=? WHERE task=?',
            [repo, fetched, row['id']],
          );
          if (importing) return {'taskId': row['id']};
          item['taskId'] = row['id'];
        } else if (importing) {
          final title = String.fromCharCodes(
            (item['title'] as String).trim().runes.take(140),
          );
          final task = await board.change(
            {'project': key, 'title': title},
            current,
            source: (
              id: id as int,
              number: number,
              repo: repo,
              fetched: fetched,
            ),
          );
          return {'taskId': task};
        }
      }
      return importing ? {'error': 'Changed preview. Refresh GitHub.'} : view;
    });
  }
}
