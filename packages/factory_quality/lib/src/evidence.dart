part of '../factory_quality.dart';

Map<String, Object> coverageSummary(String text, int minimum) {
  if (minimum < 0 || minimum > 100)
    throw const FormatException('Coverage threshold must be between 0 and 100');
  final lines = <(String, int), bool>{};
  final record = <int, bool>{};
  final totals = <String, int>{};
  String? source;
  for (final line in const LineSplitter().convert(text)) {
    if (line.startsWith('SF:')) {
      if (source != null || line.substring(3).trim().isEmpty)
        throw const FormatException('Invalid LCOV file block');
      source = line.substring(3).trim();
      totals.clear();
      record.clear();
    } else if (line.startsWith('DA:')) {
      if (source == null)
        throw const FormatException('LCOV line without source');
      final parts = line.substring(3).split(',');
      if (parts.length != 2 && parts.length != 3)
        throw const FormatException('Invalid LCOV line');
      final number = int.parse(parts.first, radix: 10),
          count = int.parse(parts[1], radix: 10);
      if (number <= 0 || count < 0)
        throw const FormatException('Invalid LCOV counters');
      record[number] = record[number] == true || count > 0;
    } else if (line.startsWith('LF:') || line.startsWith('LH:')) {
      final field = line.substring(0, 2), value = line.substring(3);
      if (source == null ||
          totals.containsKey(field) ||
          !RegExp(r'^[0-9]+$').hasMatch(value))
        throw const FormatException('Invalid LCOV rowsum');
      totals[field] = int.parse(value);
    } else if (line == 'end_of_record') {
      if (source == null)
        throw const FormatException('LCOV end without source');
      // Validate each block before combining repeated sources.
      if ((totals.containsKey('LF') && totals['LF'] != record.length) ||
          (totals.containsKey('LH') &&
              totals['LH'] != record.values.where((v) => v).length)) {
        throw const FormatException(
          'LCOV line sums contradict the measurement data',
        );
      }
      for (final entry in record.entries) {
        final key = (source, entry.key);
        lines[key] = entry.value || lines[key] == true;
      }
      source = null;
    }
  }
  if (source != null || lines.isEmpty)
    throw const FormatException('Incomplete or empty coverage');
  final hit = lines.values.where((v) => v).length;
  return {
    'covered': hit,
    'total': lines.length,
    'percent': reportPercentage(hit, lines.length),
    'minimum': minimum,
    'passed': 100 * hit >= minimum * lines.length,
  };
}

File _coverageFile(Directory package) {
  final folder = p.join(package.path, 'coverage');
  final path = p.join(folder, 'lcov.info');
  if (FileSystemEntity.isLinkSync(folder) ||
      FileSystemEntity.isLinkSync(path) ||
      (Directory(folder).existsSync() &&
          !p.equals(folder, Directory(folder).resolveSymbolicLinksSync()))) {
    throw const FormatException(
      'Coverage outside of checkout or symbolic link',
    );
  }
  return File(path);
}

String? _stamp(File file) {
  if (!file.existsSync()) return null;
  final stat = file.statSync();
  if (stat.type != FileSystemEntityType.file)
    throw const FormatException('Invalid LCOV file');
  return '${stat.modified.microsecondsSinceEpoch}:${stat.size}:${sha256.convert(file.readAsBytesSync())}';
}

bool _matches(Directory package, List<int> measured) {
  try {
    return const ListEquality<int>().equals(
      _coverageFile(package).readAsBytesSync(),
      measured,
    );
  } on Exception {
    return false;
  }
}

List<List<String>> selectTests(
  Directory package,
  Iterable<String> suites,
  String? device,
) {
  final result = <List<String>>[];
  for (final suite in suites.toSet()) {
    if (!const ['golden', 'accessibility', 'integration'].contains(suite))
      throw const FormatException('Unknown test suite');
    final integration = suite == 'integration';
    final folder = Directory(
      p.join(package.path, integration ? 'integration_test' : 'test'),
    );
    final matches = <String>[];
    if (folder.existsSync()) {
      if (!p.equals(folder.path, folder.resolveSymbolicLinksSync()))
        throw const FormatException('Test path outside the project');
      for (final entity in folder.listSync(
        recursive: true,
        followLinks: false,
      )) {
        final name = p.basename(entity.path);
        final relative = p.split(p.relative(entity.path, from: package.path));
        if (!name.endsWith('_test.dart') ||
            !(integration ||
                relative.contains(suite) ||
                name.endsWith('_${suite}_test.dart') ||
                name == '${suite}_test.dart'))
          continue;
        if (!File(entity.path).existsSync() ||
            !p.isWithin(package.path, entity.resolveSymbolicLinksSync()))
          throw const FormatException('Test path outside the project');
        matches.add(relative.join('/'));
      }
    }
    if (matches.isEmpty) throw FormatException('No suitable tests for $suite');
    if (integration &&
        (device == null ||
            device.isEmpty ||
            device.startsWith('-') ||
            device.toLowerCase() == 'all')) {
      throw const FormatException(
        'Select a specific isolated device with --device',
      );
    }
    result.add([
      'flutter',
      'test',
      if (integration) ...['-d', device!],
      ...matches..sort(),
    ]);
  }
  return result;
}
