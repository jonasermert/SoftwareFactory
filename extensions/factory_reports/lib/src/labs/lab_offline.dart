part of '../../lab.dart';

List _network(dynamic seed, int requests, dynamic jitter, num drop) {
  _check(requests >= 1 && requests <= 512 && drop >= 0 && drop <= 1);
  final rng = _FixtureRandom(seed);
  if (jitter is _Map) {
    final int latency = jitter['latencyMs'],
        spread = jitter['spreadMs'],
        rate = jitter['bytesPerSecond'];
    final sizes = (jitter['sizes'] as List).cast<int>();
    _check(
      rate > 0 &&
          sizes.length == requests &&
          latency >= 0 &&
          spread >= 0 &&
          sizes.every((n) => n >= 0),
    );
    return [
      for (final size in sizes)
        if (rng.unit() < drop)
          {'lost': true}
        else
          {
            'lost': false,
            'ms':
                latency +
                rng.below(spread + 1) +
                (size * 1000 + rate - 1) ~/ rate,
          },
    ];
  }
  return [
    for (var i = 0; i < requests; i++)
      rng.unit() < drop ? null : rng.below(jitter + 1),
  ];
}

dynamic _boot(bool online, dynamic cache) {
  final details = cache is _Map && cache.containsKey('entries');
  if (details) {
    _check(cache['entries'] is List);
    cache = cache['entries'];
  }
  final status = online
      ? 'fetch'
      : cache.isNotEmpty
      ? 'cached'
      : 'offline-empty';
  if (!details) return status;
  return {
    'state': status,
    'loading': online,
    'message': const {
      'fetch': 'Data is loaded.',
      'cached': 'Stored data available.',
      'offline-empty': 'Offline. Connect to the first store.',
    }[status],
  };
}

_Map mergeOfflineFields(_Map base, _Map local, _Map remote) {
  final detailed =
      base.length == 2 && base['snapshot'] is _Map && base['rules'] is _Map;
  final _Map original = detailed ? base['snapshot'] : base;
  final out = <String, dynamic>{}, conflicts = <String, dynamic>{};
  final blocked = <String>[], deferred = <String>[];
  for (final key in {
    ...original.keys,
    ...local.keys,
    ...remote.keys,
  }.sorted()) {
    // Distinguish an explicit null from deletion, and booleans from integers.
    String? version(_Map row) =>
        row.containsKey(key) ? orderJson(row[key]) : null;
    final a = version(original), b = version(local), c = version(remote);
    _Map selected;
    if (b != a && c != a && b != c) {
      if (!detailed) {
        blocked.add(key);
        continue;
      }
      final choice = base['rules'][key] ?? 'defer';
      _check(['local', 'remote', 'defer'].contains(choice));
      conflicts[key] = {
        'choice': choice,
        'versions': [
          for (final side in [original, local, remote])
            {'present': side.containsKey(key), 'value': side[key]},
        ],
      };
      if (choice == 'defer') {
        deferred.add(key);
        blocked.add(key);
        continue;
      }
      selected = choice == 'local' ? local : remote;
    } else {
      selected = b == a ? remote : local;
    }
    if (selected.containsKey(key)) out[key] = selected[key];
  }
  return {
    'merged': out,
    'blocked': blocked,
    if (detailed) ...{'deferred': deferred, 'conflicts': conflicts},
  };
}

_Map _journey(List events) {
  var pending = <String>{},
      blocked = <String>{},
      confirmed = <String>{},
      resolved = <String>{};
  final server = <String>{};
  var online = true, detailed = false;
  for (final [op, key] in events) {
    if (op == 'restart') {
      final copy = jsonDecode(
        jsonEncode([
          pending.sorted(),
          blocked.sorted(),
          confirmed.sorted(),
          resolved.sorted(),
        ]),
      ) as List;
      pending = _strings(copy[0]).toSet();
      blocked = _strings(copy[1]).toSet();
      confirmed = _strings(copy[2]).toSet();
      resolved = _strings(copy[3]).toSet();
      continue;
    }
    if (op == 'offline' || op == 'online') {
      online = op == 'online';
      detailed = true;
      continue;
    }
    _check(key is String && key.isNotEmpty);
    switch (op) {
      case 'write':
        if (!confirmed.contains(key)) pending.add(key);
      case 'conflict':
        _check(
          pending.contains(key) &&
              !resolved.contains(key) &&
              !server.contains(key),
        );
        blocked.add(key);
        detailed = true;
      case 'resolve':
        _check(blocked.remove(key));
        resolved.add(key);
      case 'send':
        if (online && pending.contains(key) && !blocked.contains(key))
          server.add(key);
      case 'ack':
        if (online && server.contains(key)) {
          pending.remove(key);
          confirmed.add(key);
        }
      default:
        throw const FormatException();
    }
  }
  return {
    'pending': pending.sorted(),
    'server': server.sorted(),
    if (detailed) ...{
      'blocked': blocked.sorted(),
      'confirmed': confirmed.sorted(),
      'resolved': resolved.sorted(),
      'consistent': pending.isEmpty && _equal.equals(confirmed, server),
    },
  };
}

dynamic _offline(int phase, _Map a) {
  switch (phase) {
    case 281:
      return _network(a['seed'], a['requests'], a['jitter'], a['drop']);
    case 282:
      return _boot(a['online'], a['cache']);
    case 283:
      final queue = <String, dynamic>{};
      for (final row in <dynamic>[...a['pending'], ...a['events']]) {
        final [String key, value] = row as List;
        _check(
          key.isNotEmpty &&
              (!queue.containsKey(key) || _equal.equals(queue[key], value)),
        );
        queue[key] = value;
      }
      return [
        for (final e in queue.entries)
          if (!a['acks'].contains(e.key)) [e.key, e.value],
      ];
    case 284:
      final ledger = <dynamic, num>{};
      final List deliveries = a['deliveries'];
      for (final [key, num amount] in deliveries) {
        _check(!ledger.containsKey(key) || ledger[key] == amount);
        ledger[key] = amount;
      }
      return {
        'total': ledger.values.sum,
        'duplicates': deliveries.length - ledger.length,
      };
    case 285:
    case 286:
      final merged = mergeOfflineFields(a['base'], a['local'], a['remote']);
      return phase == 285 ? merged['blocked'] : merged;
    case 287:
      num elapsed = a['start'];
      final int limit = a['limit'];
      final hints = (a['hints'] as List).cast<num>();
      _check(limit >= 0 && hints.every((n) => n >= 0));
      return [
        for (final (i, hint) in hints.take(min(limit, 32)).indexed)
          elapsed += max<num>(1 << i, hint),
      ];
    case 288:
      final num age = a['now'] - a['stored'];
      _check(age >= 0 && a['ttl'] >= 0);
      return {'age': age, 'stale': age >= a['ttl'], 'source': a['source']};
    case 289:
      final user = a['user'];
      if (user is! String || user.trim().isEmpty) return [];
      return [
        for (final e in a['events'])
          if (e[0] == user) e[1],
      ];
    case 290:
      return _journey(a['events']);
    default:
      throw const FormatException();
  }
}
