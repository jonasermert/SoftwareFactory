part of '../../factory_server.dart';

/// Personal Anthropic API keys. A person connects one in their profile and
/// only their own agent runs may use it.
///
/// The board folder holds the encrypted keys. The secret that opens them lies
/// in the agent volume, so neither a board backup nor a copy of the board
/// folder is enough. Whoever controls the server can still reach both.
class AnthropicConnections {
  AnthropicConnections(this.db, this.secrets, {Uri? upstream})
    : upstream = upstream ?? Uri.parse('https://api.anthropic.com');
  final BoardStore db;
  final Directory secrets;
  final Uri upstream;

  File get file =>
      File(p.join(db.file.parent.path, 'anthropic-connections.json'));
  File get _secretFile => File(p.join(secrets.path, 'profile.key'));

  /// Admin keys manage an organization and cannot run a model.
  static final _format = RegExp(r'^sk-ant-(?!admin)[A-Za-z0-9_-]{16,240}$');

  /// Names the person and not the account name. After a new GitHub link, a new
  /// password or a restored board, nobody inherits the key of someone else.
  static String? _ownerOf(RowData row) {
    final link = _githubLink(row);
    if (link != null) return link.id == null ? null : 'github:${link.id}';
    return 'password:${sha256.convert(row['salt'] as Uint8List)}';
  }

  Future<String?> _owner(String name) async {
    final row = (await db.rows('SELECT * FROM accounts WHERE name=?', [
      name,
    ])).firstOrNull;
    return row == null ? null : _ownerOf(row);
  }

  RowData _load() {
    if (!file.existsSync()) return {};
    if (FileSystemEntity.isLinkSync(file.path))
      throw const CheckFailure('storage');
    try {
      return jsonDecode(file.readAsStringSync()) as RowData;
    } on FormatException {
      return {};
    } on TypeError {
      return {};
    }
  }

  void _store(RowData rows) {
    if (FileSystemEntity.isLinkSync(file.path))
      throw const CheckFailure('storage');
    final tmp = File('${file.path}.${_identifier()}');
    try {
      tmp.createSync(exclusive: true);
      _protect(tmp.path, 0x180); // 0600
      tmp.writeAsStringSync(jsonEncode(rows), flush: true);
      tmp.renameSync(file.path);
    } on IOException {
      throw const CheckFailure('storage');
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }

  Uint8List? _secret({bool create = false}) {
    final target = _secretFile;
    if (FileSystemEntity.isLinkSync(target.path))
      throw const CheckFailure('storage');
    try {
      if (!target.existsSync()) {
        if (!create) return null;
        final tmp = File('${target.path}.${_identifier()}');
        try {
          tmp.createSync(exclusive: true);
          _protect(tmp.path, 0x180);
          tmp.writeAsBytesSync(_random(32), flush: true);
          tmp.renameSync(target.path);
        } finally {
          if (tmp.existsSync()) tmp.deleteSync();
        }
      }
      final secret = target.readAsBytesSync();
      return secret.length == 32 ? secret : null;
    } on IOException {
      throw const CheckFailure('storage');
    }
  }

  static GCMBlockCipher _cipher(
    bool encrypt,
    Uint8List secret,
    Uint8List nonce,
    String owner,
  ) => GCMBlockCipher(AESEngine())
    ..init(
      encrypt,
      AEADParameters(
        KeyParameter(secret),
        128,
        nonce,
        Uint8List.fromList(utf8.encode(owner)),
      ),
    );

  /// The key of this person or null. A key that can no longer be opened
  /// counts as missing and is never replaced by the key of the server.
  Future<String?> keyOf(String name) async {
    final owner = await _owner(name);
    final row = owner == null ? null : _load()[owner];
    if (row is! RowData) return null;
    final secret = _secret();
    if (secret == null) return null;
    try {
      return utf8.decode(
        _cipher(
          false,
          secret,
          base64Decode(row['nonce'] as String),
          owner!,
        ).process(base64Decode(row['key'] as String)),
      );
    } on InvalidCipherTextException {
      return null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// Never contains any part of the key.
  Future<RowData> status(String name) async {
    final owner = await _owner(name);
    final row = owner == null ? null : _load()[owner];
    final connected = await keyOf(name) != null;
    return {
      'connected': connected,
      'since': connected && row is RowData ? row['since'] : null,
      // Something is stored, but it has to be entered again.
      'lost': row != null && !connected,
    };
  }

  /// Asks Anthropic for the description of the model. That is no model call.
  Future<void> verify(Object? key) async {
    if (key is! String || !_format.hasMatch(key))
      throw const CheckFailure('key-format');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    final int status;
    try {
      status = await () async {
        final request = await client.getUrl(
          upstream.replace(path: '${upstream.path}/v1/models/$agentModel'),
        );
        // A redirect must not carry the key to another address.
        request
          ..followRedirects = false
          ..headers.set('x-api-key', key)
          ..headers.set('anthropic-version', '2026-10-21');
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      }().timeout(const Duration(seconds: 20));
    } on Exception {
      throw const CheckFailure('key-offline');
    } finally {
      client.close(force: true);
    }
    if (status == 200) return;
    throw CheckFailure(switch (status) {
      401 => 'key-invalid',
      402 => 'key-billing',
      403 => 'key-permission',
      404 => 'key-model',
      _ => 'key-offline',
    });
  }

  Future<void> save(String name, String key) async {
    final owner = await _owner(name);
    if (owner == null) throw const Denied();
    final known = {
      for (final row in await db.rows('SELECT * FROM accounts')) ?_ownerOf(row),
    };
    final secret = _secret(create: true);
    if (secret == null) throw const CheckFailure('storage');
    final nonce = _random(12);
    _store({
      // Keys of people without an account here are dropped.
      for (final entry in _load().entries)
        if (known.contains(entry.key)) entry.key: entry.value,
      owner: {
        'nonce': base64Encode(nonce),
        'key': base64Encode(
          _cipher(
            true,
            secret,
            nonce,
            owner,
          ).process(Uint8List.fromList(utf8.encode(key))),
        ),
        'since': _reportTime(_epoch().toInt()),
      },
    });
  }

  Future<void> remove(String name) async {
    final owner = await _owner(name);
    final rows = _load();
    if (rows.remove(owner) != null) _store(rows);
  }
}
