import 'dart:convert';
import 'dart:io';

import 'factory_server.dart' show Access;

/// Linux reports some character devices (including Docker's /dev/null)
/// as terminals even though they cannot disable password echo.
bool supportsSecretInput(Stdin input) {
  try {
    if (!input.hasTerminal) return false;
    input.echoMode;
    return true;
  } on StdinException {
    return false;
  }
}

/// Invoke before starting the listener, without opening any other profile.
/// A detached run never reads a password from the environment, pipe or image.
Future<void> containerAccount(
  Access access, {
  required bool interactive,
  required String Function(String) prompt,
  required void Function(String) show,
}) async {
  if (!await access.empty) return;
  if (!interactive) {
    show(
      'Set up the first account with docker compose -f compose/compose.dart.yaml exec dashboard /app/bin/factory_server access init-admin admin',
    );
    return;
  }
  final password = prompt('Password (15–256 characters): ');
  if (password != prompt('Retry: '))
    throw const FormatException('Passwords do not match');
  await access.bootstrap('admin', password);
  show('Administrator created.');
}

/// A probe must work with a read-only filesystem and no configured profile.
/// A fixed loopback address prevents a proxy or redirect from certifying it.
Future<bool> containerHealthy({
  int port = 8765,
  Duration limit = const Duration(seconds: 3),
}) async {
  final client = HttpClient()
    ..connectionTimeout = limit
    ..findProxy = (_) => 'DIRECT';
  Future<bool> probe() async {
    final req = await client.getUrl(Uri.http('127.0.0.1:$port', '/api/health'));
    req.followRedirects = false;
    final response = await req.close();
    if (response.statusCode != 200) return false;
    final body = <int>[];
    await for (final bytes in response) {
      if (body.length + bytes.length > 4096) return false;
      body.addAll(bytes);
    }
    final data = jsonDecode(utf8.decode(body));
    return data is Map && data['status'] == 'ok';
  }

  try {
    return await probe().timeout(limit, onTimeout: () => false);
  } on IOException {
    return false;
  } on FormatException {
    return false;
  } finally {
    client.close(force: true);
  }
}
