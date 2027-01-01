part of '../../lab.dart';

// Match historical simulation seeds. MT19937 is only used for deterministic
// fixture data, never for identities, credentials, sessions or security checks.
class _FixtureRandom {
  final _state = Uint32List(624);
  int _next = 624;
  _FixtureRandom(dynamic seed) {
    final words = <int>[];
    if (seed is String) {
      final bytes = utf8.encode(seed);
      final data = [...bytes, ...sha512.convert(bytes).bytes];
      for (var end = data.length; end > 0; end -= 4) {
        var word = 0;
        for (var j = max(0, end - 4); j < end; j++) {
          word = (word << 8) | data[j];
        }
        words.add(word);
      }
    } else {
      var n = (seed as int).abs();
      do {
        words.add(n & 0xffffffff);
        n >>= 32;
      } while (n != 0);
    }
    _state[0] = 19650218;
    int mix(int x) => x ^ (x >> 30);
    for (var i = 1; i < 624; i++)
      _state[i] = 1812433253 * mix(_state[i - 1]) + i;
    var i = 1, j = 0;
    void advance() {
      if (++i == 624) {
        _state[0] = _state.last;
        i = 1;
      }
    }

    for (var k = max(624, words.length); k > 0; k--) {
      _state[i] = (_state[i] ^ (mix(_state[i - 1]) * 1664525)) + words[j] + j;
      advance();
      j = (j + 1) % words.length;
    }
    for (var k = 623; k > 0; k--) {
      _state[i] = (_state[i] ^ (mix(_state[i - 1]) * 1566083941)) - i;
      advance();
    }
    _state[0] = 0x80000000;
  }
  int _word() {
    if (_next == 624) {
      for (var i = 0; i < 624; i++) {
        final x =
            (_state[i] & 0x80000000) | (_state[(i + 1) % 624] & 0x7fffffff);
        _state[i] =
            _state[(i + 397) % 624] ^ (x >> 1) ^ (x.isOdd ? 0x9908b0df : 0);
      }
      _next = 0;
    }
    var y = _state[_next++];
    y ^= y >> 11;
    y ^= (y << 7) & 0x9d2c5680;
    y ^= (y << 15) & 0xefc60000;
    return y ^ (y >> 18);
  }

  double unit() =>
      ((_word() >> 5) * 67108864 + (_word() >> 6)) / 9007199254740992;
  int below(int bound) {
    _check(bound > 0);
    final bits = bound.bitLength;
    while (true) {
      final value = bits <= 32
          ? _word() >> (32 - bits)
          : _word() | ((_word() >> (64 - bits)) << 32);
      if (value < bound) return value;
    }
  }
}

// Python's JSON digests for schema snapshots and generation records use
// escaped non-ASCII characters. Some older report types also include spaces.
String _jsonText(
  dynamic value, {
  bool compact = false,
  bool sorted = true,
  bool asciiOnly = true,
}) {
  String encode(dynamic v) {
    if (v is Map) {
      final keys = v.keys.cast<String>();
      final entries = sorted ? keys.sorted() : keys;
      return '{${entries.map((k) => jsonEncode(k) + (compact ? ':' : ': ') + encode(v[k])).join(compact ? ',' : ', ')}}';
    }
    if (v is List) return '[${v.map(encode).join(compact ? ',' : ', ')}]';
    return jsonEncode(v);
  }

  final text = encode(value);
  return asciiOnly
      ? text.replaceAllMapped(
          RegExp(r'[^\x00-\x7e]'),
          (m) => '\\u${m[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
        )
      : text;
}

String _digestJson(dynamic value, {bool compact = false}) =>
    sha256.convert(utf8.encode(_jsonText(value, compact: compact))).toString();

/// Canonical JSON used by existing SDK lock files and per-project caches.
String canonicalEvidenceJson(Object? value, {bool compact = false}) =>
    _jsonText(value, compact: compact);
