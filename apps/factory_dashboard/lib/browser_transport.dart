import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'release_links.dart';

String? _sid, _tag;
int _sessionGeneration = 0;

void _switchSession(String? sid) {
  _sessionGeneration++;
  _sid = sid;
  _tag = null;
}

void clearPrivateLocation() {
  if (web.window.location.pathname.startsWith('/tasks/')) {
    web.window.history.replaceState(null, '', '/');
  }
}

Future<String> request(String path, String body) async {
  if (!RegExp(r'^[a-z]+$').hasMatch(path)) {
    throw const FormatException('Unknown endpoint');
  }
  final generation = _sessionGeneration;
  final get = path == 'snapshot' || path == 'status';
  final xhr = web.XMLHttpRequest()..open(get ? 'GET' : 'POST', '/api/$path');
  xhr.timeout = 12000;
  if (!get) xhr.setRequestHeader('Content-Type', 'application/json');
  if (_sid != null && path != 'login' && path != 'status') {
    xhr.setRequestHeader('X-Factory-Session', _sid!);
  }
  if (_tag != null && path == 'snapshot')
    xhr.setRequestHeader('If-None-Match', _tag!);
  final finished = Completer<void>();
  xhr.onloadend = ((web.Event _) {
    finished.complete();
  }).toJS;
  xhr.send(get ? null : body.toJS);
  await finished.future;
  // A response can arrive after logout and a second login. Check before
  // handling even a 401 or 304, or it could reset the new session or cache.
  if (path != 'status' && generation != _sessionGeneration) {
    throw StateError('Dashboard session changed');
  }
  if (xhr.status == 304 && path == 'snapshot') return '';
  if (xhr.status == 409) return 'conflict';
  if (xhr.status == 0) throw StateError('Dashboard unavailable');
  if (xhr.status == 401 && path != 'login') {
    final closed = _sid != null;
    if (closed) {
      _switchSession(null);
      clearPrivateLocation();
      web.window.location.reload();
    }
  }
  final text = xhr.responseText;
  final data = jsonDecode(text);
  if (data is! Map) throw const FormatException('Invalid dashboard response');
  if (data['signedOut'] == true) {
    _switchSession(null);
  }
  if (xhr.status >= 400 &&
      xhr.status != 401 &&
      path != 'account' &&
      path != 'login' &&
      !(xhr.status == 400 &&
          path == 'overview' &&
          jsonDecode(body)['action'] == 'cli')) {
    throw StateError('Factory request failed (${xhr.status})');
  }
  if (path == 'login' && data['sid'] is int) {
    _switchSession(data['sid'].toString());
  }
  if (xhr.status == 200 && (path == 'snapshot' || path == 'tasks')) {
    if (data['user']?['sid'] is! int ||
        ![
          'tasks',
          'projects',
          'agents',
          'runs',
        ].every((key) => data[key] is List)) {
      throw const FormatException('Invalid snapshot');
    }
    _sid = data['user']['sid'].toString();
    _tag = xhr.getResponseHeader('ETag');
  }
  return text;
}

void openGithub(String url) {
  if (allowedGithubLink(url)) {
    web.window.open(url, '_blank', 'noopener,noreferrer');
  }
}
