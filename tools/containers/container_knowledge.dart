import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Searches the sources of a connected project in a real container.
///
///     dart run tools/containers/container_knowledge.dart factory-migration:amd64
///
/// Everything lives in one disposable container without a volume. The project
/// is created inside it with the Git of the image, because cloning would need
/// a GitHub account.
Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('container_knowledge.dart IMAGE');
    exitCode = 2;
    return;
  }
  final random = Random.secure();
  final password = List.generate(
    24,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  final id = await _docker([
    'run', '--detach', '--read-only', '--cap-drop', 'ALL', //
    '--security-opt', 'no-new-privileges:true',
    '--tmpfs', '/data:rw,uid=10001,gid=10001,mode=0700',
    '--tmpfs', '/projects:rw,uid=10001,gid=10001,mode=0700',
    '--publish', '127.0.0.1::8765',
    '--env', 'FACTORY_LOCAL_SIGN_IN=1',
    '--entrypoint', '/bin/sh',
    args.single, '-c', 'sleep 600',
  ]);
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  try {
    // The account is created over a private pipe before anything listens.
    final setup = await _docker(
      ['exec', '-i', id, '/app/bin/factory_server', 'desktop'],
      input: jsonEncode({
        'path': 'setup',
        'body': jsonEncode({'name': 'admin', 'password': password}),
      }),
    );
    _check(jsonDecode(setup)['status'] == 200, 'account');
    await _docker([
      'exec', '--detach', id, //
      '/app/bin/factory_server', 'serve', '--container',
    ]);
    final address = await _docker(['port', id, '8765/tcp']);
    final port = int.parse(address.split('\n').first.split(':').last);

    String? cookie;
    Future<Map<String, dynamic>> call(
      String route,
      Object body, {
      int status = 200,
    }) async {
      final url = Uri.http('127.0.0.1:$port', '/api/$route');
      final request = await client.postUrl(url);
      final bytes = utf8.encode(jsonEncode(body));
      request.headers
        // The server knows itself by the port inside the container.
        ..set('Host', '127.0.0.1:8765')
        ..set('Origin', 'http://127.0.0.1:8765')
        ..contentType = ContentType.json;
      if (cookie != null) request.headers.set('Cookie', cookie!);
      request
        ..contentLength = bytes.length
        ..add(bytes);
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      _check(response.statusCode == status, '$route ${response.statusCode}');
      if (route == 'login')
        cookie = response.headers.value('set-cookie')!.split(';').first;
      return jsonDecode(text) as Map<String, dynamic>;
    }

    await _until('start', () async {
      try {
        await call('login', {'name': 'admin', 'password': password});
        return true;
      } on Exception {
        return false;
      }
    });
    final admin = cookie;

    Future<void> shell(String script) =>
        _docker(['exec', id, 'sh', '-c', script]);
    const project = 'demobutton', folder = '/projects/demobutton';
    const commit =
        'git add . && git -c user.name=Test -c user.email=test@example.invalid commit -qm change';
    await shell('''
set -e
mkdir -p $folder/lib $folder/example/lib && cd $folder
git init -q
git remote add origin https://github.com/sample_apps/demobutton.git
printf 'name: demo_button\\ndependencies:\\n  flutter:\\n    sdk: flutter\\n' > pubspec.yaml
echo 'class DemoButton {}' > lib/demo_button.dart
echo 'name: example' > example/pubspec.yaml
echo 'void main() {}' > example/lib/main.dart
echo 'The lighthouse blinks twice.' > README.md
$commit''');

    const query = {'project': project, 'query': 'lighthouse', 'mode': 'hybrid'};
    Future<Map<String, dynamic>> ready() async {
      late Map<String, dynamic> result;
      await _until('index', () async {
        result = await call('knowledge', query);
        _check(result['issue'] == null, 'index ${result['issue']}');
        return result['status'] == 'ready';
      });
      return result;
    }

    // The image does not contain the sources of Software Factory.
    final own = await call('knowledge', {
      ...query,
      'project': 'softwarefactory',
    });
    _check(own['issue'] == 'installed', 'own sources');
    _check(
      (await call('knowledge', query))['issue'] == 'checkout',
      'no folder',
    );
    stdout.writeln('knowledge disabled passed');

    final linked = await call('checkouts', {
      'action': 'link',
      'key': project,
      'path': folder,
    });
    _check(linked['links']?[project] == folder, 'link ${linked['error']}');
    await call('knowledge', {'project': project, 'action': 'enable'});
    var hits = (await ready())['hits'] as List;
    _check(hits.single['text'].contains('twice'), 'first hit');
    stdout.writeln('knowledge search passed');

    await shell(
      "cd $folder && echo 'The lighthouse blinks four times.' > README.md && $commit",
    );
    final stale = await call('knowledge', query);
    _check((stale['hits'] as List).isEmpty, 'outdated hits');
    hits = (await ready())['hits'] as List;
    _check(hits.single['text'].contains('four times'), 'hit after commit');
    stdout.writeln('knowledge commit passed');

    await call('account', {
      'action': 'create',
      'name': 'viewer',
      'role': 'viewer',
      'projects': ['softwarefactory'],
      'enabled': true,
      'password': password,
    });
    await call('login', {'name': 'viewer', 'password': password});
    await call('knowledge', query, status: 403);
    await call('knowledge', {
      'project': project,
      'action': 'disable',
    }, status: 403);
    stdout.writeln('knowledge access passed');

    cookie = admin;
    await call('knowledge', {'project': project, 'action': 'disable'});
    await shell('test ! -e /data/knowledge/$project.json');
    stdout.writeln('knowledge removal passed');
  } finally {
    client.close(force: true);
    await _docker(['rm', '--force', id]);
  }
}

void _check(bool condition, String step) {
  if (!condition) throw StateError('Container search failed: $step');
}

Future<void> _until(String step, Future<bool> Function() done) async {
  final watch = Stopwatch()..start();
  while (!await done()) {
    _check(watch.elapsed < const Duration(minutes: 2), step);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}

Future<String> _docker(List<String> args, {String? input}) async {
  final process = await Process.start('docker', args);
  if (input != null) process.stdin.write(input);
  await process.stdin.close();
  final output = process.stdout.transform(utf8.decoder).join();
  final errors = process.stderr.transform(utf8.decoder).join();
  if (await process.exitCode != 0)
    throw StateError('docker ${args.first} failed: ${await errors}');
  return (await output).trim();
}
