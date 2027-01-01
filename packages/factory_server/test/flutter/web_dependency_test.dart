import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:shelf/shelf_io.dart' as shelf;
import 'package:test/test.dart';

import '../tooling/dependencies_test.dart' show prepareOfflineProject;
import '../desktop/security_test.dart' show Fixture, key;

void main() {
  test(
    'web dependency preview and cancellation leave the checkout untouched',
    () async {
      final f = Fixture();
      await f.init(web: true);
      await prepareOfflineProject(f);
      final original = f.lockfile.readAsBytesSync();
      const login = {'name': 'tester', 'password': 'local test password'};
      await f.app.access.bootstrap(login['name']!, login['password']!);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      shelf.serveRequests(server, f.app.handler(server.port));
      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() async {
        client.close(force: true);
        await server.close(force: true);
      });

      final origin = 'http://127.0.0.1:${server.port}';
      String? cookie;
      Future<RowData> post(RowData body, {String route = 'overview'}) async {
        final req = await client.postUrl(Uri.parse('$origin/api/$route'));
        req.headers.set('Origin', origin);
        req.headers.contentType = ContentType.json;
        if (cookie != null) req.headers.set('Cookie', cookie!);
        final bytes = utf8.encode(jsonEncode(body));
        req.contentLength = bytes.length;
        req.add(bytes);
        final response = await req.close();
        final text = await utf8.decoder.bind(response).join();
        expect(response.statusCode, 200, reason: text);
        if (route == 'login')
          cookie = response.headers.value('Set-Cookie')!.split(';').first;
        return jsonDecode(text) as RowData;
      }

      await post(login, route: 'login');
      final project = (await post({'action': 'packages'}))['projects'].single;
      expect(project['key'], key);
      expect(project['packages'].first['name'], 'vm_service');
      final job = await post({
        'action': 'preparePackage',
        'key': key,
        'directory': f.dir.path,
        'package': 'vm_service',
        'offline': true,
      });
      expect(job['state'], 'copy');
      await f.app.dependencies.running;
      final result = await post({'action': 'packageStatus', 'id': job['id']});
      expect(result['state'], 'ready', reason: jsonEncode(result));
      await post({'action': 'cancelPackage', 'id': job['id']});
      expect(f.lockfile.readAsBytesSync(), original);
      await f.git(['diff', '--exit-code', 'HEAD']);
    },
    skip:
        Platform.environment['FACTORY_PUB_FIXTURE'] != '1' ||
        Platform.environment['FACTORY_WEB_TOOLS'] != '1',
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
