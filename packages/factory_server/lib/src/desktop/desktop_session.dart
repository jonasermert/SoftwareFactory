part of '../../factory_server.dart';

/// One local pipe, one session cookie. No listener or client-supplied host.
class DesktopSession {
  DesktopSession(this.app) : handler = app.handler(0) {
    if (!app.desktopMode) throw const Denied();
  }
  final Dashboard app;
  final Handler handler;
  String? cookie;

  Future<RowData> dispatch(String line) async {
    try {
      final request = jsonDecode(line);
      var route = request['path'] as String;
      final body = request['body'] as String;
      if (route != 'catalog' && app.signIn == null) app.catalog.collect();
      if (!RegExp(r'^[a-z]+$').hasMatch(route) ||
          utf8.encode(body).length > 65536)
        throw const FormatException();
      if (route == 'setup' && app.signIn == null) {
        final user = jsonDecode(body);
        if (user['name'] != 'admin' || user['password'] is! String)
          throw const FormatException();
        await app.access.bootstrap('admin', user['password']);
        route = 'login';
      }
      final get = route == 'snapshot' || route == 'status' || route == 'health';
      final response = await handler(
        Request(
          get ? 'GET' : 'POST',
          Uri.parse('http://127.0.0.1:0/api/$route'),
          headers: {
            'host': '127.0.0.1:0',
            'origin': 'http://127.0.0.1:0',
            if (cookie case final token?) 'cookie': token,
            if (!get) ...{
              'content-type': 'application/json',
              'content-length': utf8.encode(body).length.toString(),
            },
          },
          body: get ? null : utf8.encode(body),
        ),
      );
      cookie = response.headers['set-cookie']?.split(';').first ?? cookie;
      return {
        'status': response.statusCode,
        'body': jsonDecode(await response.readAsString()),
      };
    } on FormatException {
      return {
        'status': 400,
        'body': {'error': 'invalid'},
      };
    } catch (_) {
      return {
        'status': 500,
        'body': {'error': 'unavailable'},
      };
    }
  }
}
