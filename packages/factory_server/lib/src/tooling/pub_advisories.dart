part of '../../factory_server.dart';

const _feedLimit = 16 * 1024 * 1024;
const _feedLevels = ['CRITICAL', 'HIGH', 'MODERATE', 'LOW', 'UNKNOWN'];
final _pubName = RegExp(r'^[a-zA-Z_][a-zA-Z_0-9]{0,127}$');

bool pubNewer(String candidate, String installed) {
  List<String> split(String v) {
    final match = RegExp(r'^([0-9]+\.[0-9]+\.[0-9]+)(?:-([^+]*))?(?:\+(.*))?$')
        .firstMatch(v);
    _ensure(match != null, 'unsupported');
    return [match![1]!, match[2] ?? '', match[3] ?? ''];
  }

  int compare(String a, String b) {
    final left = a.isEmpty ? <String>[] : a.split('.'),
        right = b.isEmpty ? <String>[] : b.split('.');
    for (var i = 0; i < min(left.length, right.length); i++) {
      BigInt? number(String part) =>
          RegExp(r'^[0-9]+$').hasMatch(part) ? BigInt.parse(part) : null;
      final x = number(left[i]), y = number(right[i]);
      final cmp = x == null
          ? y == null
                ? left[i].compareTo(right[i])
                : 1
          : y == null
          ? -1
          : x.compareTo(y);
      if (cmp != 0) return cmp;
    }
    return left.length.compareTo(right.length);
  }

  final a = split(candidate), b = split(installed);
  for (var i = 0; i < 3; i++) {
    if (i == 1 && a[i].isEmpty != b[i].isEmpty) return a[i].isEmpty;
    final cmp = compare(a[i], b[i]);
    if (cmp != 0) return cmp > 0;
  }
  return false;
}

RowData _pubYaml(List<int> raw) {
  _ensure(raw.length <= 262144, 'manifest');
  try {
    final data = jsonDecode(jsonEncode(loadYaml(utf8.decode(raw))));
    _ensure(data is RowData, 'manifest');
    return data;
  } catch (_) {
    throw const CheckFailure('manifest');
  }
}

RowData _pubFile(Directory dir, String name) {
  final file = File(p.join(dir.path, name));
  _ensure(
    file.existsSync() &&
        !FileSystemEntity.isLinkSync(file.path) &&
        file.lengthSync() <= 262144 &&
        p.equals(file.resolveSymbolicLinksSync(), file.absolute.path),
    'manifest',
  );
  return _pubYaml(file.readAsBytesSync());
}

Map<String, RowData> _directDependencies(Directory dir) {
  final spec = _pubFile(dir, 'pubspec.yaml');
  final deps = <String, RowData>{};
  for (final section in ['dependencies', 'dev_dependencies']) {
    for (final entry in ((spec[section] ?? {}) as Map).entries) {
      final value = entry.value;
      if (_pubName.hasMatch(entry.key) && (value is String || value == null)) {
        deps[entry.key] = {
          'constraint': _present(value) ? value : 'any',
          'dev': section == 'dev_dependencies',
        };
      }
    }
  }
  return deps;
}

typedef AdvisoryIndex = Map<String, List<(RowData, RowData)>>;

AdvisoryIndex decodePubFeed(List<int> raw) {
  _ensure(raw.length <= _feedLimit, 'archive');
  final index = <String, List<(RowData, RowData)>>{};
  final entries = zip.ZipDirectory();
  var remaining = _feedLimit * 4;
  for (final header in entries.headers(
    zip.InputMemoryStream(raw),
    verify: true,
  )) {
    _ensure(
      header.uncompressedSize >= 0 && header.uncompressedSize <= remaining,
      'size',
    );
    remaining -= header.uncompressedSize;
    if (!header.filename.endsWith('.json')) continue;
    final member = header.file;
    _ensure(
      member != null &&
          member.uncompressedSize == header.uncompressedSize &&
          member.filename == header.filename,
      'archive',
    );
    final sink = zip.OutputMemoryStream();
    member!
      ..verify = true
      ..throwOnError = true
      ..decompress(sink);
    _ensure(sink.length == header.uncompressedSize, 'archive');
    final doc = jsonDecode(utf8.decode(sink.getBytes())) as RowData;
    if (_present(doc['withdrawn'])) continue;
    final id = doc['id'];
    _ensure(
      id is String && RegExp(r'^[a-zA-Z0-9._-]{1,128}$').hasMatch(id),
      'id',
    );
    var level = "${doc['database_specific']?['severity'] ?? ''}".toUpperCase();
    if (level == 'MEDIUM') level = 'MODERATE';
    for (final item in doc['affected']) {
      final package = item['package'];
      if (package?['ecosystem'] != 'Pub') continue;
      final summary = _present(doc['summary'])
          ? doc['summary'].toString()
          : id as String;
      final info = <String, dynamic>{
        'id': id,
        'summary': String.fromCharCodes(summary.runes.take(280)),
        'severity': _feedLevels.contains(level) ? level : 'UNKNOWN',
        'cves': [
          for (final value in doc['aliases'] ?? [])
            if (RegExp(r'^CVE-\d{4}-\d{4,}$').hasMatch(value)) value,
        ],
      };
      index.putIfAbsent(package['name'], () => []).add((info, item as RowData));
    }
  }
  _ensure(index.isNotEmpty, 'empty');
  return index;
}

(bool, List<String>) affectedVersion(String version, RowData item) {
  var hit = (item['versions'] ?? []).contains(version) as bool, unknown = false;
  final fixes = <String>[];
  for (final span in item['ranges'] ?? []) {
    if (!['SEMVER', 'ECOSYSTEM'].contains(span['type'])) {
      unknown = true;
      continue;
    }
    var active = false;
    for (final event in (span['events'] as List).cast<RowData>()) {
      if (event.containsKey('introduced')) {
        final start = event['introduced'];
        active = start == '0' || !pubNewer(start, version);
      } else if (['fixed', 'last_affected', 'limit'].any(event.containsKey)) {
        final end = event['fixed'] ?? event['limit'] ?? event['last_affected'];
        final inside = event.containsKey('last_affected')
            ? !pubNewer(version, end)
            : pubNewer(end, version);
        if (active && inside) {
          hit = true;
          if (event.containsKey('fixed')) fixes.add(end);
        }
        active = false;
      } else {
        unknown = true;
      }
    }
    hit = hit || active;
  }
  _ensure(
    hit || !unknown && (_present(item['versions']) || _present(item['ranges'])),
    'unsupported',
  );
  return (hit, fixes);
}

RowData inspectPackages(RowData packages, AdvisoryIndex index) {
  _ensure(packages.isNotEmpty, 'manifest');
  final hits = <(String, String), RowData>{};
  var checked = 0, skipped = 0;
  for (final entry in packages.entries) {
    final name = entry.key, pkg = entry.value;
    _ensure(pkg is RowData && _pubName.hasMatch(name), 'manifest');
    final desc = pkg['description'];
    if (pkg['source'] != 'hosted' ||
        desc is! RowData ||
        desc['name'] != name ||
        desc['url'] is! String ||
        ![
          'https://pub.dev',
          'https://pub.dartlang.org',
        ].contains(desc['url'].replaceFirst(RegExp(r'/+$'), ''))) {
      skipped++;
      continue;
    }
    final version = pkg['version'];
    _ensure(
      version is String &&
          RegExp(r'^\d+\.\d+\.\d+(?:[-+][\w.+-]+)?$').hasMatch(version),
      'manifest',
    );
    checked++;
    for (final (info, item) in index[name] ?? <(RowData, RowData)>[]) {
      final (affected, fixed) = affectedVersion(version, item);
      if (affected)
        hits[(name, info['id'])] = {
          ...info,
          'name': name,
          'version': version,
          'fixed': fixed,
          'direct': ['direct main', 'direct dev'].contains(pkg['dependency']),
        };
    }
  }
  final findings = hits.values.toList()
    ..sort((a, b) {
      final level = _feedLevels
          .indexOf(a['severity'])
          .compareTo(_feedLevels.indexOf(b['severity']));
      if (level != 0) return level;
      final cmp = (a['name'] as String).compareTo(b['name']);
      return cmp != 0 ? cmp : (a['id'] as String).compareTo(b['id']);
    });
  return {'checked': checked, 'skipped': skipped, 'findings': findings};
}

void guardUpgrade(
  List<int> before,
  List<int> after,
  String name,
  AdvisoryIndex index,
) {
  Set<(String, String)> matches(RowData packages) => {
    for (final row in inspectPackages(packages, index)['findings'])
      (row['name'], row['id']),
  };
  final old = matches(_pubYaml(before)['packages']);
  final packages = _pubYaml(after)['packages'] as RowData;
  final hits = matches(packages);
  _ensure(old.any((pair) => pair.$1 == name), 'securityChanged');
  _ensure(
    !hits.any((pair) => pair.$1 == name) && hits.difference(old).isEmpty,
    'securityBlocked',
  );
  for (final (dep, _) in old) {
    if (packages.containsKey(dep)) {
      _ensure(
        inspectPackages({dep: packages[dep]}, index)['checked'] != 0,
        'securityBlocked',
      );
    }
  }
}
