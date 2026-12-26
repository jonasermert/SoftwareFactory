import 'dart:convert';
import 'dart:io';
import 'package:factory_core/factory_core.dart';

/// No real credential or network access. Only the expected GraphQL URL may
/// be requested and bytes are delivered to a private, local listener.
class _LocalOnly implements HttpClient {
  _LocalOnly(this.port, this.client);

  final int port;
  final HttpClient client;
  @override
  set userAgent(String? value) => client.userAgent = value;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    if (method != 'POST' || url != Uri.https('api.github.com', '/graphql')) {
      throw StateError('Unexpected destination');
    }
    return client.openUrl(method, Uri.http('127.0.0.1:$port', '/graphql'));
  }

  @override
  void close({bool force = false}) => client.close(force: force);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  var calls = 0;
  try {
    server.listen((request) async {
      calls++;
      final payload = jsonDecode(await utf8.decoder.bind(request).join());
      if (request.uri.path != '/graphql' ||
          request.headers.value(HttpHeaders.authorizationHeader) !=
              'Bearer synthetic-provider-token' ||
          !payload['query'].contains('ProjectOverview')) {
        request.response.statusCode = 403;
      } else {
        request.response.write(
          jsonEncode({
            'data': {
              'p0': {
                'nameWithOwner': 'sample_apps/demobooks',
                'isFork': false,
                'pullRequests': {'totalCount': 5},
                'issues': {'totalCount': 17},
              },
            },
          }),
        );
      }
      await request.response.close();
    });
    final view = GitHubView(
      {
        'demobooks': {'repository': 'sample_apps/demobooks'},
      },
      ['demobooks'],
      {},
    );
    final data = await HttpOverrides.runZoned(
      () => view.counts(['demobooks']),
      createHttpClient: (_) => _LocalOnly(server.port, client),
    );
    if (calls != 1 || data['demobooks']?['issues'] != 17)
      throw StateError('Token-file request failed');
    stdout.writeln(jsonEncode(data));
  } finally {
    await server.close(force: true);
    client.close(force: true);
  }
}
