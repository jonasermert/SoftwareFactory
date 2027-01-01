part of '../../factory_server.dart';

/// Each adapter receives a different loopback origin, bearer and visit counter.
/// Never include either the authorization header or the secret in diagnostics.
typedef JourneyAdapter<T> = Future<T> Function(Uri origin, String key);

Future<Map<String, T>> exerciseJourneys<T>(
  RowData data,
  String approvedDigest,
  Map<String, JourneyAdapter<T>> adapters,
) async {
  _allowed(adapters.isNotEmpty && adapters.length <= 8);
  _allowed(lab.journeyDigest(data) == approvedDigest, 'fixture drift');
  final routes = {
    for (final e in data.entries)
      e.key: utf8.encode(lab.journeyFixtureJson(e.value)),
  };
  final servers = <HttpServer>[];
  final jobs = <Future<MapEntry<String, T>> Function()>[];
  try {
    for (final e in adapters.entries) {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      servers.add(server);
      final origin = Uri(scheme: 'http', host: '127.0.0.1', port: server.port);
      final key = _random(24)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      final expected = utf8.encode('Bearer $key');
      final visits = <String, int>{};
      shelfIo.serveRequests(server, (Request request) {
        if (request.method != 'GET') return Response(501);
        if (request.headers['host'] != origin.authority ||
            !_equal(
              utf8.encode(request.headers['authorization'] ?? ''),
              expected,
            )) {
          return Response.forbidden('Access denied');
        }
        final path = '/${request.url}';
        final body = routes[path];
        if (body == null) return Response.notFound('Unknown route');
        final count = visits.update(path, (v) => v + 1, ifAbsent: () => 1);
        return Response.ok(
          body,
          headers: {
            'Content-Type': 'application/json',
            'Content-Length': body.length.toString(),
            'X-Visit': '$count',
            'X-Fixture': approvedDigest,
          },
        );
      });
      jobs.add(() async => MapEntry(e.key, await e.value(origin, key)));
    }
    return Map.fromEntries(await Future.wait(jobs.map((start) => start())));
  } finally {
    await Future.wait(servers.map((s) => s.close(force: true)));
  }
}
