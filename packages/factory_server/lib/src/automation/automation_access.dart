part of '../../factory_server.dart';

/// Connections created in the dashboard, one key per project. The file holds
/// digests only. It is not part of the board backup, so restoring a backup
/// never brings a revoked key back.
class _AutomationAccess {
  _AutomationAccess(this.file) {
    _load();
  }
  final File file;
  final keys = <String, RowData>{};
  String host = '';

  void _load() {
    if (!file.existsSync() || FileSystemEntity.isLinkSync(file.path)) return;
    try {
      if (file.lengthSync() > 1024 * 1024) return;
      final saved = jsonDecode(file.readAsStringSync()) as RowData;
      host = AutomationConfig._publicHost(saved['host'] as String);
      for (final entry in (saved['keys'] as RowData).entries) {
        final row = entry.value;
        if (row is RowData &&
            row['digest'] is String &&
            _automationDigest.hasMatch(row['digest']) &&
            row['created'] is String)
          keys[entry.key] = row;
      }
    } on FormatException {
      // A damaged file connects nothing. A new key replaces it.
    } on TypeError {
      // A damaged file connects nothing. A new key replaces it.
    }
  }

  void save({Map<String, RowData>? keys, String? host}) {
    final nextKeys = keys ?? {...this.keys}, nextHost = host ?? this.host;
    if (FileSystemEntity.isLinkSync(file.path)) throw const Denied(409, 'link');
    final tmp = File('${file.path}.${_identifier()}');
    try {
      tmp.createSync(exclusive: true);
      _protect(tmp.path, 0x180);
      tmp.writeAsStringSync(
        jsonEncode({'host': nextHost, 'keys': nextKeys}),
        flush: true,
      );
      tmp.renameSync(file.path);
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
    this.keys
      ..clear()
      ..addAll(nextKeys);
    this.host = nextHost;
  }
}

final _automationDigest = RegExp(r'^[a-f0-9]{64}$');

/// Reads one address of the tunnel. The header proves that the answer comes
/// from this server.
typedef AutomationProbe = Future<({int status, String body})> Function(
  Uri address,
  String proof,
);

Future<({int status, String body})> probeAutomation(
  Uri address,
  String proof,
) async {
  const limit = Duration(seconds: 8);
  final client = HttpClient()
    ..connectionTimeout = limit
    ..userAgent = 'SoftwareFactory';
  Future<({int status, String body})> read() async {
    final request = await client.getUrl(address);
    request
      ..followRedirects = false
      ..headers.set('x-factory-probe', proof);
    final response = await request.close();
    final body = <int>[];
    await for (final bytes in response) {
      body.addAll(bytes);
      if (body.length > 4096) break;
    }
    return (
      status: response.statusCode,
      body: utf8.decode(body, allowMalformed: true),
    );
  }

  try {
    return await read().timeout(limit);
  } finally {
    client.close(force: true);
  }
}
