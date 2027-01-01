part of '../../factory_server.dart';

abstract interface class ReleaseTransport {
  Future<dynamic> api(String path, {RowData? body, String? method});
  Future<void> upload(String repo, String tag, int id, File file, int size);
}

class GitHubReleaseTransport implements ReleaseTransport {
  final _file = Platform.environment['FACTORY_GITHUB_TOKEN_FILE'] ?? '';
  static const _timeout = Duration(minutes: 3);
  Future<dynamic> _parse(Stream<List<int>> stream) async {
    final bytes = BytesBuilder(copy: false);
    await for (final block in stream) {
      _ensure(bytes.length + block.length <= 2097152, 'network');
      bytes.add(block);
    }
    return bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes.takeBytes()));
  }

  Future<dynamic> _cli(List<String> argv, [RowData? body]) async {
    final child = await Process.start(
      'gh',
      argv,
      environment: {
        'GH_PROMPT_DISABLED': '1',
        'GH_DEBUG': '',
        'GH_HOST': 'github.com',
      },
    );
    try {
      if (body != null) child.stdin.add(utf8.encode(jsonEncode(body)));
      final result = await Future.wait<dynamic>([
        child.exitCode,
        child.stderr.drain<void>(),
        argv.first == 'release'
            ? child.stdout.drain<void>()
            : _parse(child.stdout),
        child.stdin.close(),
      ], eagerError: true).timeout(_timeout);
      _ensure(result.first == 0, 'network');
      return result[2];
    } finally {
      child.kill();
    }
  }

  Future<dynamic> _request(
    Uri uri,
    String method, {
    RowData? body,
    File? upload,
    int? size,
  }) async {
    final tokenFile = File(_file);
    _ensure(tokenFile.lengthSync() <= 8192, 'network');
    final token = tokenFile.readAsStringSync().trim();
    _ensure(RegExp(r'^[!-~]+$').hasMatch(token), 'network');
    final client = HttpClient()..userAgent = 'SoftwareFactory';
    Future<dynamic> send() async {
      final request = await client.openUrl(method, uri);
      request.followRedirects = false;
      request.headers.set('Authorization', 'Bearer $token');
      request.headers.set('Accept', 'application/vnd.github+json');
      if (upload != null) {
        request.headers.contentType = ContentType.binary;
        request.contentLength = size!;
        await request.addStream(upload.openRead());
      } else if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close();
      _ensure(
        response.statusCode >= 200 && response.statusCode < 300,
        'network',
      );
      return _parse(response);
    }

    try {
      return await send().timeout(_timeout);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<dynamic> api(String path, {RowData? body, String? method}) async {
    final verb = method ?? (body == null ? 'GET' : 'POST');
    _ensure(
      ['GET', 'POST', 'PATCH'].contains(verb) &&
          (path == 'user' ||
              RegExp(
                r'^repos/[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[a-zA-Z0-9][a-zA-Z0-9._-]*(?:/(?:commits/[a-f0-9]{40}|git/(?:refs|(?:matching-refs|ref)/tags/v\d+\.\d+\.\d+)|releases(?:/[1-9]\d*)?))?$',
              ).hasMatch(path)),
      'origin',
    );
    if (_file.isEmpty)
      return _cli([
        'api',
        '--hostname',
        'github.com',
        path,
        '--method',
        verb,
        if (body != null) ...['--input', '-'],
      ], body);
    return _request(Uri.https('api.github.com', '/$path'), verb, body: body);
  }

  @override
  Future<void> upload(
    String repo,
    String tag,
    int id,
    File file,
    int size,
  ) async {
    _ensure(
      validRepository(repo) &&
          RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag) &&
          id > 0 &&
          _assetName.hasMatch(p.basename(file.path)) &&
          file.lengthSync() == size,
      'artifact',
    );
    if (_file.isEmpty) {
      await _cli([
        'release',
        'upload',
        tag,
        file.absolute.path,
        '--repo',
        'github.com/$repo',
      ]);
      return;
    }
    await _request(
      Uri.https('uploads.github.com', '/repos/$repo/releases/$id/assets', {
        'name': p.basename(file.path),
      }),
      'POST',
      upload: file,
      size: size,
    );
  }
}

Future<String> publishRelease(
  ReleaseTransport client,
  RowData plan,
  File file,
  String notes,
  void Function(String state, [RowData extra]) progress,
  Future<void> Function() verify,
) async {
  final repo = plan['repository'],
      head = plan['head'],
      tag = plan['tag'],
      name = p.basename(file.path);
  _ensure(
    validRepository(repo) &&
        RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag) &&
        RegExp(r'^[a-f0-9]{40}$').hasMatch(head),
    'origin',
  );
  final prefix = 'repos/$repo';
  _ensure(
    (await client.api('user'))['login']?.toLowerCase() ==
        (repo as String).split('/').first.toLowerCase(),
    'owner',
  );
  final remote = await client.api(prefix);
  _ensure(
    remote['full_name']?.toLowerCase() == repo.toLowerCase() &&
        remote['archived'] == false &&
        remote['fork'] == false &&
        remote['permissions']?['push'] == true &&
        (plan['repositoryId'] == null || plan['repositoryId'] == remote['id']),
    'origin',
  );
  _ensure(
    (await client.api('$prefix/commits/$head'))['sha'] == head,
    'notPushed',
  );
  final ref = 'refs/tags/$tag';
  final matches =
      await client.api('$prefix/git/matching-refs/tags/$tag') as List;
  _ensure(!matches.any((row) => row['ref'] == ref), 'tagExists');
  await verify();
  progress('draft');
  final body =
      '$notes\n\nCommit \x60$head\x60\n\nSHA-256 \x60${plan["sha256"]}\x60 · $name';
  final draft = await client.api(
    '$prefix/releases',
    body: {
      'tag_name': tag,
      'target_commitish': head,
      'name': tag,
      'body': body,
      'draft': true,
      'prerelease': false,
    },
  );
  final id = draft['id'];
  _ensure(_positive(id) && draft['draft'] == true, 'draftMismatch');
  progress('upload', {'draftId': id});
  await verify();
  await client.upload(repo, tag, id, file, plan['size']);
  final path = '$prefix/releases/$id', saved = await client.api(path);
  final assets = saved['assets'];
  _ensure(
    saved['draft'] == true &&
        saved['target_commitish'] == head &&
        saved['tag_name'] == tag &&
        saved['name'] == tag &&
        saved['body']?.replaceAll('\r\n', '\n') == body &&
        saved['prerelease'] == false &&
        assets is List &&
        assets.length == 1 &&
        assets.first['name'] == name &&
        assets.first['size'] == plan['size'] &&
        assets.first['state'] == 'uploaded' &&
        assets.first['digest'] == 'sha256:${plan["sha256"]}',
    'draftMismatch',
  );
  await verify();
  progress('tagging');
  final created = await client.api(
    '$prefix/git/refs',
    body: {'ref': ref, 'sha': head},
  );
  _ensure(
    created['ref'] == ref && created['object']?['sha'] == head,
    'tagMismatch',
  );
  progress('publishing');
  _ensure(
    (await client.api('$prefix/git/ref/tags/$tag'))['object']?['sha'] == head,
    'tagMismatch',
  );
  await verify();
  final result = await client.api(
    path,
    method: 'PATCH',
    body: {'draft': false},
  );
  _ensure(
    result['draft'] == false && result['tag_name'] == tag && result['id'] == id,
    'uncertain',
  );
  return 'https://github.com/$repo/releases/tag/$tag';
}
