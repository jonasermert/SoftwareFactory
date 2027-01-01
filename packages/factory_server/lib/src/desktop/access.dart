part of '../../factory_server.dart';

class Denied implements Exception {
  const Denied([this.status = 403, this.reason = 'forbidden']);
  final int status;
  final String reason;
}

const sessionLifetime = 8 * 3600;
final _username = RegExp(r'^[a-z][a-z0-9._-]{2,39}$');

String _digest(String token) => sha256.convert(utf8.encode(token)).toString();

Future<Uint8List> _derive(String password, Uint8List salt) => Isolate.run(() {
  final kdf = Scrypt()..init(ScryptParameters(32768, 8, 3, 64, salt));
  return kdf.process(Uint8List.fromList(utf8.encode(password)));
});

bool _equal(Uint8List left, Uint8List right) {
  if (left.length != right.length) return false;
  var diff = 0;
  for (var i = 0; i < left.length; i++) {
    diff |= left[i] ^ right[i];
  }
  return diff == 0;
}

Future<List<Uint8List>> _credentials(Object? password) async {
  if (password is! String ||
      password.runes.length < 15 ||
      password.runes.length > 256) {
    throw const FormatException('Enter a password with 15 to 256 characters');
  }
  final salt = _random(16);
  return [salt, await _derive(password, salt)];
}

// A linked account keeps the version-one columns, so existing backups and the
// restore checks stay valid. The marker replaces the salt, the link replaces
// the scrypt verifier. No password can derive to the readable link.
final _githubMarker = Uint8List.fromList(utf8.encode('github-sign-in-1'));

typedef GithubLink = ({int? id, String login});

Uint8List _encodeLink(String login, [int? id]) =>
    Uint8List(64)..setAll(0, utf8.encode('${id ?? ''}:${login.toLowerCase()}'));

GithubLink? _githubLink(RowData? row) {
  if (row == null || !_equal(row['salt'], _githubMarker)) return null;
  final raw = (row['verifier'] as Uint8List).takeWhile((b) => b != 0).toList();
  final [id, login] = utf8.decode(raw).split(':');
  return (id: int.tryParse(id), login: login);
}

RowData _public(RowData row) => {
  'name': row['name'],
  'display': row['display'],
  'role': row['role'],
  'enabled': row['enabled'] == 1,
  'projects': jsonDecode(row['projects']),
  if (_githubLink(row) case final link?) 'github': link.login,
};

class Access {
  Access(this.db, this.projects, {int Function()? clock})
    : now = clock ?? _seconds;
  final BoardStore db;
  final Set<String> projects;
  final int Function() now;
  static int _seconds() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
  Future<bool> get empty async =>
      (await db.rows('SELECT 1 FROM accounts LIMIT 1')).isEmpty;
  Future<RowData?> _user(String name) async => (await db.rows(
    'SELECT * FROM accounts WHERE name=?',
    [name],
  )).firstOrNull;

  Future<void> bootstrap(String name, String password) => db.write(() async {
    if (!await empty) throw const FormatException('There are already accounts');
    await _save({
      'name': name,
      'password': password,
      'role': 'admin',
      'projects': [],
      'enabled': true,
    }, true);
    await db.audit(name, 'bootstrap', name);
  });

  Future<void> renameAdmin(String old, String name) => db.write(() async {
    if (!_username.hasMatch(name))
      throw const FormatException('Invalid user name');
    if ((await _user(old))?['role'] != 'admin')
      throw const FormatException('Administrator account not found');
    if (await _user(name) != null)
      throw const FormatException('Username already assigned');
    await db.customStatement('DELETE FROM sessions WHERE name IN (?,?)', [
      old,
      name,
    ]);
    await db.customStatement('PRAGMA defer_foreign_keys=ON');
    await db.customStatement(
      'UPDATE accounts SET name=?,display=CASE WHEN display=? THEN ? ELSE display END WHERE name=?',
      [name, old, name, old],
    );
    await db.customStatement('UPDATE board_views SET owner=? WHERE owner=?', [
      name,
      old,
    ]);
    await db.audit(old, 'rename-admin', name);
  });

  /// Names a GitHub login once. The first sign-in replaces it with the ID, so
  /// a later owner of the same login cannot take over the account.
  Future<List<Uint8List>> _githubCredentials(String name, Object? login) async {
    if (login is! String || !githubLogin.hasMatch(login))
      throw const FormatException('Invalid GitHub username');
    final target = login.toLowerCase();
    for (final row in await db.rows('SELECT * FROM accounts')) {
      final link = _githubLink(row);
      if (link == null || link.login != target) continue;
      if (row['name'] != name)
        throw const FormatException('GitHub user already linked');
      return [_githubMarker, _encodeLink(target, link.id)];
    }
    return [_githubMarker, _encodeLink(target)];
  }

  Future<void> _setGithub(String name, Object? login) async =>
      db.customStatement('UPDATE accounts SET salt=?,verifier=? WHERE name=?', [
        ...await _githubCredentials(name, login),
        name,
      ]);

  /// Terminal access to the profile is the authority for linking an account.
  /// Returns whether the first administrator was created.
  Future<bool> linkGithub(String name, String login) => db.write(() async {
    final first = await empty;
    if (first) {
      await _save({
        'name': name,
        'github': login,
        'role': 'admin',
        'projects': [],
        'enabled': true,
      }, true);
    } else {
      if (await _user(name) == null)
        throw const FormatException('Account not found');
      await _setGithub(name, login);
      await db.customStatement('DELETE FROM sessions WHERE name=?', [name]);
    }
    await db.audit(name, 'link-github', login.toLowerCase());
    return first;
  });

  /// The immutable ID wins over a pending link that only names the login.
  Future<RowData?> _githubUser(int id, String login) async {
    RowData? pending;
    for (final row in await db.rows('SELECT * FROM accounts')) {
      final link = _githubLink(row);
      if (link == null) continue;
      if (link.id == id) return row;
      if (link.id == null && link.login == login.toLowerCase()) pending = row;
    }
    return pending;
  }

  /// The account that belongs to this immutable GitHub ID.
  Future<String?> githubAccount(int id) async {
    for (final row in await db.rows('SELECT * FROM accounts')) {
      if (_githubLink(row)?.id == id) return row['name'] as String;
    }
    return null;
  }

  /// Everyone may sign in. A profile that so far only has password accounts
  /// must be linked in the terminal first, or a visitor could take it over.
  Future<String?> githubRefusal(int id, String login) async {
    final row = await _githubUser(id, login);
    if (row != null) return row['enabled'] == 1 ? null : 'github-disabled';
    final rows = await db.rows('SELECT * FROM accounts');
    return rows.isEmpty || rows.any((r) => _githubLink(r) != null)
        ? null
        : 'github-legacy';
  }

  /// Creates an account on the first visit. The first person on an empty
  /// profile administers this installation.
  Future<({String token, int sid, String name})> githubSession(
    int id,
    String login,
  ) => db.write(() async {
    final refusal = await githubRefusal(id, login);
    if (refusal != null) throw Denied(401, refusal);
    final row = await _githubUser(id, login);
    var name = row?['name'] as String?;
    if (name == null) {
      final first = await empty;
      name = login.toLowerCase();
      // An existing local name never identifies a GitHub user.
      if (!_username.hasMatch(name) || await _user(name) != null)
        name = 'gh-$id';
      await _save(
        {
          'name': name,
          'role': first ? 'admin' : 'developer',
          'projects': [],
          'enabled': true,
        },
        true,
        credentials: [_githubMarker, _encodeLink(login, id)],
      );
      await db.customStatement('UPDATE accounts SET display=? WHERE name=?', [
        login,
        name,
      ]);
      await db.audit(name, first ? 'bootstrap' : 'sign-up', name);
    } else {
      await db.customStatement('UPDATE accounts SET verifier=? WHERE name=?', [
        _encodeLink(login, id),
        name,
      ]);
    }
    final session = await _openSession(name);
    return (token: session.token, sid: session.sid, name: name);
  });

  Future<({String token, int sid})> _openSession(String name) async {
    final time = now();
    final token = base64Url.encode(_random(32)).replaceAll('=', '');
    await db.customStatement('DELETE FROM sessions WHERE expires<=?', [time]);
    await db.customStatement(
      'INSERT INTO sessions(name,hash,created,expires) VALUES (?,?,?,?)',
      [name, _digest(token), time, time + sessionLifetime],
    );
    final sid =
        (await db.rows('SELECT last_insert_rowid() AS id')).single['id'] as int;
    await db.audit(name, 'login', '$sid');
    return (token: token, sid: sid);
  }

  Future<String> _save(
    RowData data,
    bool create, {
    List<Uint8List>? credentials,
  }) async {
    final name = data['name'],
        role = data['role'],
        keys = data['projects'],
        enabled = data['enabled'];
    if (name is! String ||
        !_username.hasMatch(name) ||
        !const ['admin', 'operator', 'developer', 'viewer'].contains(role) ||
        enabled is! bool ||
        keys is! List ||
        keys.any((key) => key is! String || !projects.contains(key))) {
      throw const FormatException('Invalid account');
    }
    final scope = jsonEncode(
      role == 'admin' ? [] : (keys.toSet().toList()..sort()),
    );
    if ((await _user(name) != null) == create)
      throw const FormatException('Account changed');
    if (create) {
      await db.customStatement(
        'INSERT INTO accounts(name,display,role,projects,enabled,salt,verifier) VALUES (?,?,?,?,?,?,?)',
        [
          name,
          name,
          role,
          scope,
          enabled ? 1 : 0,
          ...credentials ??
              (data['github'] != null
                  ? await _githubCredentials(name, data['github'])
                  : await _credentials(data['password'])),
        ],
      );
    } else {
      await db.customStatement(
        'UPDATE accounts SET role=?,projects=?,enabled=? WHERE name=?',
        [role, scope, enabled ? 1 : 0, name],
      );
      if (data['password'] != null && data['password'] != '')
        await _setPassword(name, data['password']);
      if (data['github'] != null) await _setGithub(name, data['github']);
      await db.customStatement('DELETE FROM sessions WHERE name=?', [name]);
    }
    if ((await db.rows(
      "SELECT 1 FROM accounts WHERE enabled=1 AND role='admin' LIMIT 1",
    )).isEmpty) {
      throw const FormatException('Last administrator');
    }
    return name;
  }

  Future<void> _setPassword(String name, Object? password) async {
    await db.customStatement(
      'UPDATE accounts SET salt=?,verifier=? WHERE name=?',
      [...await _credentials(password), name],
    );
  }

  Future<({String token, int sid})> login(RowData data) async {
    final name = data['name'], password = data['password'];
    if (name is! String ||
        !_username.hasMatch(name) ||
        password is! String ||
        password.runes.length > 256)
      throw const FormatException();
    final result = await db.write(() async {
      final time = now();
      await db.customStatement('DELETE FROM failures WHERE stamp<=?', [
        time - 300,
      ]);
      if (await empty) throw const Denied(401, 'setup');
      final failures = (await db.rows(
        'SELECT count(*) AS total,sum(name=?) AS personal FROM failures',
        [name],
      )).single;
      if (failures['total'] >= 30 || (failures['personal'] ?? 0) >= 5)
        throw const Denied(429, 'limited');
      final row = await _user(name);
      final check = await _derive(password, row?['salt'] ?? Uint8List(16));
      if (row != null &&
          row['enabled'] == 1 &&
          _githubLink(row) == null &&
          _equal(check, row['verifier'])) {
        await db.customStatement('DELETE FROM failures WHERE name=?', [name]);
        return _openSession(name);
      }
      await db.customStatement('INSERT INTO failures VALUES (?,?)', [
        name,
        time,
      ]);
      await db.audit(row == null ? '?' : name, 'login.failed');
      return null;
    });
    // Commit the failure and its audit event before denying the request.
    return result ?? (throw const Denied(401, 'invalid'));
  }

  Future<RowData> current(String token, String? expected) async {
    final row = (await db.rows(
      '''SELECT accounts.*,sessions.id AS sid FROM sessions
      JOIN accounts USING(name) WHERE hash=? AND expires>? AND enabled=1''',
      [_digest(token), now()],
    )).firstOrNull;
    if (row == null || expected != null && row['sid'].toString() != expected)
      throw Denied(401, await empty ? 'setup' : 'login');
    return {..._public(row), 'sid': row['sid']};
  }

  Future<RowData> account(String token, String? expected, RowData data) =>
      db.write(() async {
        final user = await current(token, expected);
        final name = user['name'] as String,
            admin = user['role'] == 'admin',
            action = data['action'];
        var target = name;
        var signedOut = false;
        switch (action) {
          case 'create':
          case 'update':
            if (!admin || data['name'] == name) throw const Denied();
            target = await _save(data, action == 'create');
          case 'profile':
            final display = data['display'];
            if (display is! String ||
                display.trim().isEmpty ||
                display.trim().runes.length > 60)
              throw const FormatException();
            await db.customStatement(
              'UPDATE accounts SET display=? WHERE name=?',
              [display.trim(), name],
            );
            user['display'] = display.trim();
          case 'password':
            final old = data['old'], row = (await _user(name))!;
            if (old is! String ||
                !_equal(await _derive(old, row['salt']), row['verifier']))
              throw const Denied();
            await _setPassword(name, data['password']);
            await db.customStatement('DELETE FROM sessions WHERE name=?', [
              name,
            ]);
            signedOut = true;
          case 'logout':
          case 'revoke':
            final sid = action == 'logout' ? user['sid'] : data['sid'];
            if (sid is! int) throw const FormatException();
            final row = (await db.rows('SELECT name FROM sessions WHERE id=?', [
              sid,
            ])).firstOrNull;
            if (row == null || (!admin && row['name'] != name))
              throw const Denied();
            await db.customStatement('DELETE FROM sessions WHERE id=?', [sid]);
            target = "${row['name']} #$sid";
            signedOut = sid == user['sid'];
          case 'list':
            break;
          default:
            throw const FormatException();
        }
        if (action != 'list') await db.audit(name, action, target);
        if (signedOut) return {'signedOut': true};
        return {
          'user': user,
          'sessions': await db.rows(
            'SELECT id,name,created,expires FROM sessions WHERE expires>? AND (name=? OR ?) ORDER BY id DESC',
            [now(), name, admin ? 1 : 0],
          ),
          if (admin)
            'users': (await db.rows('SELECT * FROM accounts ORDER BY name'))
                .map(_public)
                .toList(),
          if (admin)
            'audit': await db.rows(
              'SELECT * FROM audit ORDER BY id DESC LIMIT 100',
            ),
        };
      });
}
