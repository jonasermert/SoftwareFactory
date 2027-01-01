part of '../../lab.dart';

final _secretField = RegExp(
  'token|secret|password|authorization|cookie|email|api.?key',
  caseSensitive: false,
);
final _email = RegExp(
  r'[\p{L}\p{N}_.+%\-]+@[\p{L}\p{N}_.\-]+\.[a-zA-Z]{2,}',
  unicode: true,
);
final _personalRoot = RegExp(
  r'(?:/Users/|/home/|[A-Za-z]:[\\/]Users[\\/])[^\\/\s]+',
  caseSensitive: false,
);
dynamic _redactRecord(dynamic v) {
  if (v is _Map)
    return {
      for (final e in v.entries)
        e.key: _secretField.hasMatch(e.key)
            ? '[redacted]'
            : _redactRecord(e.value),
    };
  if (v is List) return v.map(_redactRecord).toList();
  if (v is String)
    return (v.contains('@') ? v.replaceAll(_email, '[redacted]') : v)
        .replaceAll(_personalRoot, '~');
  return v;
}

final _sha256 = RegExp(r'^[0-9a-f]{64}$');
bool blockedForExport(String path) => _exclude([path]).isNotEmpty;

/// The keyring comes from the operator, independently of the signed bytes.
Future<String> verifyEvidence(
  String identity,
  _Map trusted,
  List<int> message,
  List<int> signature,
) async {
  if (!trusted.containsKey(identity)) return 'unknown_identity';
  final bytes = _hexBytes(trusted[identity]);
  if (bytes.length != 32 || signature.length != 64) return 'invalid';
  final key = signing.SimplePublicKey(bytes, type: signing.KeyPairType.ed25519);
  try {
    final valid = await signing.Ed25519().verify(
      message,
      signature: signing.Signature(signature, publicKey: key),
    );
    return valid ? 'match' : 'invalid';
  } on UnsupportedError {
    return 'unavailable';
  } catch (_) {
    return 'invalid';
  }
}

dynamic _supply(int phase, _Map a) {
  switch (phase) {
    case 391:
      final invalid = [];
      for (final row in a['items']) {
        _check(row.length >= 4);
        if (![4, 5].contains(row.length) ||
            !_present(row[0]) ||
            !_present(row[1]) ||
            !_present(row[2]) ||
            !_sha256.hasMatch(row[3]) ||
            row.length == 5 && row[4] != row[3])
          invalid.add(row[0]);
      }
      return invalid;
    case 392:
      final missing = [
        for (final k in ['locks', 'tools'])
          if (!_present(a[k])) k,
      ];
      if (missing.isNotEmpty)
        return {'payload': null, 'sha256': null, 'missing': missing};
      final payload = _jsonText(a, compact: true);
      return {
        'payload': payload,
        'sha256': sha256.convert(utf8.encode(payload)).toString(),
      };
    case 393:
      return _components(a['dart'], a['native']);
    case 394:
      final found = [];
      for (final row in a['alerts']) {
        var version = a['versions'][row[1]];
        if (version is _Map) {
          if (version['shipped'] != true) continue;
          version = version['version'];
        }
        if (version != null &&
            row[2].contains(version) &&
            row[3].contains(a['platform']))
          found.add(row[0]);
      }
      return found;
    case 395:
      return _exclude(_strings(a['files']));
    case 396:
      return _redactRecord(a['data']);
    case 397:
      final _Map artifacts = a['artifacts'];
      _check(
        artifacts.isNotEmpty &&
            artifacts.values.every((v) => _sha256.hasMatch(v)),
      );
      return _jsonText({
        '_type': 'https://in-toto.io/Statement/v1',
        'subject': [
          for (final k in artifacts.keys.sorted())
            {
              'name': k,
              'digest': {'sha256': artifacts[k]},
            },
        ],
        'predicateType': 'urn:softwarefactory:build:v1',
        'predicate': {
          'commit': a['commit'],
          'tools': a['tools'],
          'inputs': a['inputs'],
        },
      }, compact: true);
    case 398:
      if (!a['trusted'].containsKey(a['identity'])) return 'unknown_identity';
      return verifyEvidence(
        a['identity'],
        a['trusted'],
        _hexBytes(a['message_hex']),
        _hexBytes(a['signature']),
      );
    case 399:
      _check(_present(a['left']) && a['left'] == a['right']);
      final diff = packageChanges(a['files1'], a['files2']).keys;
      return {
        'content': [
          for (final k in diff)
            if (!a['variable'].contains(k)) k,
        ],
        'metadata': [
          for (final k in diff)
            if (a['variable'].contains(k)) k,
        ],
      };
    case 400:
      final _Map expected = a['expected'];
      return {
        'questions': [
          ...a['questions'],
          if (expected.isEmpty) 'missing artifacts',
        ],
        'unconfirmed': [
          for (final e in expected.entries)
            if (!_present(e.value) || a['verified'][e.key] != e.value) e.key,
        ],
        'decision': null,
      };
    default:
      throw const FormatException();
  }
}
