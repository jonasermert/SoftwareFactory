import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart' as win;

/// Public client ID of the GitHub App that every installation signs in with.
/// It is not a secret. FACTORY_GITHUB_CLIENT_ID overrides it.
const publicGithubClient = 'Iv23liMpf94ltLDbjXM3';
final githubLogin = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}$');
const deviceUrl = 'https://github.com/login/device';

/// Only these short codes may cross the desktop bridge.
class ProviderProblem implements Exception {
  const ProviderProblem(this.code);
  final String code;
  @override
  String toString() => code;
}

abstract interface class TokenStore {
  String? read();
  void save(String value);
  void delete();
}

class DesktopVault implements TokenStore {
  DesktopVault(Directory profile)
    : target =
          'SoftwareFactory/GitHub/${sha256.convert(utf8.encode(p.windows.normalize(profile.resolveSymbolicLinksSync()).toLowerCase()))}';
  final String target;
  T _access<T>(T Function(Arena, Pointer<Utf16>) operation) {
    if (!Platform.isWindows) throw const ProviderProblem('vault');
    try {
      return using(
        (arena) => operation(arena, target.toNativeUtf16(allocator: arena)),
      );
    } catch (_) {
      throw const ProviderProblem('vault');
    }
  }

  @override
  String? read() => _access((arena, name) {
    final ptr = arena<Pointer<win.CREDENTIAL>>();
    final result = win.CredRead(win.PCWSTR(name), win.CRED_TYPE_GENERIC, ptr);
    if (!result.value) {
      if (result.error == win.ERROR_NOT_FOUND) return null;
      throw const ProviderProblem('vault');
    }
    final record = ptr.value;
    try {
      final length = record.ref.CredentialBlobSize;
      if (length == 0 || length.isOdd || length > 2560)
        throw const ProviderProblem('vault');
      return record.ref.CredentialBlob.cast<Utf16>().toDartString(
        length: length ~/ 2,
      );
    } finally {
      win.CredFree(record);
    }
  });

  @override
  void delete() => _access((arena, name) {
    final result = win.CredDelete(win.PCWSTR(name), win.CRED_TYPE_GENERIC);
    if (!result.value && result.error != win.ERROR_NOT_FOUND)
      throw const ProviderProblem('vault');
  });

  @override
  void save(String value) => _access((arena, name) {
    if (!_validToken(value)) throw const ProviderProblem('vault');
    final bytes = value.toNativeUtf16(allocator: arena).cast<Uint8>();
    try {
      final record = arena<win.CREDENTIAL>();
      record.ref
        ..Type = win.CRED_TYPE_GENERIC
        ..TargetName = win.PWSTR(name)
        ..UserName = win.PWSTR(
          'SoftwareFactory'.toNativeUtf16(allocator: arena),
        )
        ..CredentialBlob = bytes
        ..CredentialBlobSize = value.length * 2
        ..Persist = win.CRED_PERSIST_LOCAL_MACHINE;
      if (!win.CredWrite(record, 0).value) throw const ProviderProblem('vault');
    } finally {
      bytes.asTypedList(value.length * 2).fillRange(0, value.length * 2, 0);
    }
  });
}

bool _validToken(Object? token) =>
    token is String && RegExp(r'^[!-~]{1,1280}$').hasMatch(token);

Future<List<int>> _bounded(Stream<List<int>> stream, int limit) async {
  final bytes = BytesBuilder(copy: false);
  await for (final block in stream) {
    if (block.length + bytes.length > limit)
      throw const ProviderProblem('incomplete');
    bytes.add(block);
  }
  return bytes.takeBytes();
}

Future<Object?> _fetch(
  Uri uri, {
  String? token,
  Map<String, String>? form,
  Map? graph,
}) async {
  if (uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.port != 443 ||
      (form == null
          ? uri.host != 'api.github.com'
          : (token != null ||
                uri.host != 'github.com' ||
                ![
                  '/login/device/code',
                  '/login/oauth/access_token',
                ].contains(uri.path))))
    throw const ProviderProblem('network');
  final client = HttpClient()..userAgent = 'SoftwareFactory-Desktop';
  Future<Object?> request() async {
    final req = await client.openUrl(
      form == null && graph == null ? 'GET' : 'POST',
      uri,
    );
    req.followRedirects = false;
    req.headers.set('Accept', 'application/json');
    if (token != null) {
      if (!_validToken(token)) throw const ProviderProblem('login');
      req.headers.set('Authorization', 'Bearer $token');
    }
    if (form != null) {
      req.headers.set('Content-Type', 'application/x-www-form-urlencoded');
      req.write(Uri(queryParameters: form).query);
    } else if (graph != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(graph)));
    }
    final res = await req.close();
    if (res.statusCode == 403 &&
        res.headers.value('x-ratelimit-remaining') != '0' &&
        res.headers.value('retry-after') == null) {
      final bytes = await _bounded(res, 32768);
      if (!utf8
          .decode(bytes, allowMalformed: true)
          .toLowerCase()
          .contains('rate limit'))
        throw const ProviderProblem('missing');
    }
    if (res.statusCode != 200)
      throw ProviderProblem(switch (res.statusCode) {
        401 => 'login',
        403 || 429 => 'limited',
        404 => 'missing',
        409 => 'empty',
        _ => 'network',
      });
    return jsonDecode(utf8.decode(await _bounded(res, 32 * 1024 * 1024)));
  }

  try {
    return await request().timeout(const Duration(seconds: 12));
  } on ProviderProblem {
    rethrow;
  } catch (_) {
    throw const ProviderProblem('network');
  } finally {
    client.close(force: true);
  }
}

typedef DeviceRequest = Future<Map> Function(Uri, Map<String, String>);
Future<Map> _form(Uri uri, Map<String, String> values) async =>
    (await _fetch(uri, form: values)) as Map;

class DeviceLogin {
  DeviceLogin._(
    this.client,
    this.code,
    this._secret,
    this.interval,
    this._now,
    this._send,
    int expiry,
  ) : _expires = _now() + expiry,
      _due = _now() + interval;
  final String client, code, _secret;
  final int Function() _now;
  final DeviceRequest _send;
  final int _expires;
  int interval, _due;
  static Future<DeviceLogin> begin(
    String client, {
    DeviceRequest send = _form,
    int Function()? now,
  }) async {
    if (!RegExp(r'^[a-zA-Z0-9._-]{8,80}$').hasMatch(client))
      throw const ProviderProblem('client');
    final response = await send(Uri.parse('$deviceUrl/code'), {
      'client_id': client,
    });
    final id = response['device_code'],
        code = response['user_code'],
        seconds = response['interval'],
        expires = response['expires_in'];
    if (response['verification_uri'] != deviceUrl ||
        code is! String ||
        !RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}$').hasMatch(code) ||
        id is! String ||
        id.isEmpty ||
        seconds is! int ||
        expires is! int ||
        expires <= 0)
      throw const ProviderProblem('client');
    final watch = Stopwatch()..start();
    return DeviceLogin._(
      client,
      code,
      id,
      seconds < 5 ? 5 : seconds,
      now ?? () => watch.elapsed.inSeconds,
      send,
      expires,
    );
  }

  Future<String?> poll() async {
    if (_now() >= _expires) throw const ProviderProblem('expired');
    if (_now() < _due) return null;
    _due = _now() + interval;
    final result = await _send(
      Uri.https('github.com', '/login/oauth/access_token'),
      {
        'client_id': client,
        'device_code': _secret,
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
      },
    );
    if (_now() >= _expires) throw const ProviderProblem('expired');
    final error = result['error'];
    if (error == 'slow_down') {
      interval += 5;
      final delay = result['interval'];
      if (delay is int && delay > interval) interval = delay;
    }
    _due = _now() + interval;
    if (error == 'authorization_pending' || error == 'slow_down') return null;
    if (error != null || !_validToken(result['access_token']))
      throw ProviderProblem(error == 'expired_token' ? 'expired' : 'denied');
    return result['access_token'];
  }
}

class DesktopClient {
  DesktopClient([this._token]);
  final String? _token;

  /// Header value for Git over HTTPS. Null when the GitHub CLI signs in.
  String? get gitAuthorization => _token == null
      ? null
      : 'Basic ${base64Encode(utf8.encode('x-access-token:$_token'))}';

  /// Returns the login that owns this connection.
  Future<String> verify() async {
    final result = await api('user');
    if (result is! Map ||
        result['login'] is! String ||
        !githubLogin.hasMatch(result['login']))
      throw const ProviderProblem('owner');
    return result['login'];
  }

  Future<dynamic> api(String path, [Map? graph]) async {
    if (!['user', 'graphql'].contains(path) &&
        !path.startsWith('user/repos?') &&
        !RegExp(r'^repos/[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/').hasMatch(path))
      throw const ProviderProblem('owner');
    final uri = Uri.parse('https://api.github.com/$path');
    if (uri.pathSegments.any((v) => v == '.' || v == '..') ||
        uri.hasFragment ||
        uri.toString() != 'https://api.github.com/$path' ||
        (graph != null) != (path == 'graphql'))
      throw const ProviderProblem('incomplete');
    if (_token != null) return _fetch(uri, token: _token, graph: graph);
    Process? proc;
    try {
      final child = proc = await Process.start(
        Platform.isWindows ? 'gh.exe' : 'gh',
        [
          'api',
          '--hostname',
          'github.com',
          path,
          if (graph != null) ...['--input', '-'],
        ],
        environment: {'GH_PROMPT_DISABLED': '1', 'GH_DEBUG': ''},
      );
      if (graph != null) child.stdin.add(utf8.encode(jsonEncode(graph)));
      final result = await Future.wait<dynamic>([
        child.exitCode,
        _bounded(child.stdout, 32 * 1024 * 1024),
        _bounded(child.stderr, 65536),
        child.stdin.close(),
      ], eagerError: true).timeout(const Duration(seconds: 12));
      if (result.first != 0) {
        final msg = utf8.decode(result[2], allowMalformed: true).toLowerCase();
        if (msg.contains('rate limit') || msg.contains('http 429'))
          throw const ProviderProblem('limited');
        if (msg.contains('http 403') || msg.contains('http 404'))
          throw const ProviderProblem('missing');
        if (msg.contains('http 409')) throw const ProviderProblem('empty');
        throw ProviderProblem(path == 'user' ? 'cli' : 'network');
      }
      return jsonDecode(utf8.decode(result[1]));
    } on ProviderProblem {
      rethrow;
    } catch (_) {
      throw const ProviderProblem('cli');
    } finally {
      proc?.kill();
    }
  }
}
