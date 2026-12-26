part of '../factory_quality.dart';

final stableVersion = RegExp(
  r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\+(0|[1-9][0-9]*))?$',
);
final breakingChange = RegExp(
  r'^[a-z]+(?:\([^)]+\))?!:|^BREAKING[ -]CHANGE:',
  multiLine: true,
);
final featureChange = RegExp(r'^feat(?:\([^)]+\))?:');
String bumpVersion(String current, List<String> messages) {
  final parsed = stableVersion.firstMatch(current);
  if (parsed == null)
    throw const FormatException('Stable version X.Y.Z or X.Y.Z+N expected');
  final parts = [for (var i = 1; i <= 3; i++) BigInt.parse(parsed[i]!)];
  final field = messages.any(breakingChange.hasMatch)
      ? 0
      : messages.any(featureChange.hasMatch)
      ? 1
      : 2;
  parts[field] += BigInt.one;
  for (var i = field + 1; i < 3; i++) {
    parts[i] = BigInt.zero;
  }
  final build = parsed[4];
  return parts.join('.') +
      (build == null ? '' : '+${BigInt.parse(build) + BigInt.one}');
}

void requireReleaseEvidence(
  Object? report,
  String key,
  Json identity,
  Json profile,
) => _requireEvidence(report, key, identity, profile, native: false);

/// A self-check verifies a local run. It cannot authorize a release.
void requireDartSelfCheck(
  Object? report,
  String key,
  Json identity,
  Json profile,
) => _requireEvidence(report, key, identity, profile, native: true);

void _requireEvidence(
  Object? report,
  String key,
  Json identity,
  Json profile, {
  required bool native,
}) {
  if (report is! Json)
    throw const FormatException('JSON object required as test report');
  for (final entry in {
    'project': key,
    'repository': identity['repository'],
    'head': identity['head'],
    'status': 'passed',
  }.entries) {
    if (report[entry.key] != entry.value)
      throw FormatException('Test report does not conform: ${entry.key}');
  }
  final steps = report['steps'];
  if (steps is! List || steps.isEmpty)
    throw const FormatException('Full successful test run required');
  if (native
      ? report['factoryEngine'] != 'dart' || identity['type'] != 'warp-factory'
      : report.containsKey('factoryEngine')) {
    throw const FormatException('Invalid Factory engine');
  }
  if (native && report.containsKey('offline') && report['offline'] != true) {
    throw const FormatException('Invalid offline check marker');
  }
  final required = profilePlan(
    profile,
    dartFactory: native,
    offline: native && report['offline'] == true,
  );
  if (native && steps.length != required.length) {
    throw const FormatException('Unexpected Dart self-check length');
  }
  var next = 0;
  for (final step in steps) {
    if (step is! Json ||
        step['status'] != 'passed' ||
        step['exit_code'] is! int ||
        step['exit_code'] != 0 ||
        step['argv'] is! List ||
        step['argv'].isEmpty ||
        !(step['argv'] as List).every((a) => a is String)) {
      throw const FormatException('Full successful test run required');
    }
    if (next == required.length) continue;
    final command = required[next];
    final actual = (step['argv'] as List).cast<String>();
    final factory = !native && identity['type'] == 'warp-factory';
    if (factory &&
        !RegExp(r'^python(?:3(?:\.\d+)?)?(?:\.exe)?$')
            .hasMatch(p.basename(actual.first))) {
      throw const FormatException('Unexpected Python interpreter');
    }
    final offset = factory ? 1 : 0;
    if (step['cwd'] == command.cwd &&
        const IterableEquality<String>().equals(
          actual.skip(offset),
          command.argv.skip(offset),
        ))
      next++;
  }
  if (next != required.length)
    throw const FormatException(
      'Mandatory steps are missing or have the wrong order',
    );
  if (identity['type'].startsWith('flutter-')) {
    final summary = report['coverage'];
    if (summary is! Json || summary['passed'] != true)
      throw const FormatException('Successful Flutter Coverage Missing');
    final covered = summary['covered'],
        total = summary['total'],
        minimum = summary['minimum'],
        requested = report['minimum'] ?? 0;
    if (covered is! int ||
        total is! int ||
        minimum is! int ||
        requested is! int ||
        covered < 0 ||
        covered > total ||
        total <= 0 ||
        minimum < 0 ||
        minimum > 100 ||
        minimum != requested ||
        BigInt.from(covered) * BigInt.from(100) <
            BigInt.from(minimum) * BigInt.from(total)) {
      throw const FormatException(
        'Coverage counter or minimum value contradictory',
      );
    }
  }
}

// A version replacement changes exactly one line. Keep the three surrounding
// lines on each side so the draft can be checked with git apply --check.
String _manifestPatch(
  String path,
  String original,
  String current,
  String version,
) {
  final lines = const LineSplitter().convert(original);
  final match = RegExp(
    r'''^version:[ \t]*['"]?''' +
        RegExp.escape(current) +
        r'''['"]?([ \t]*(?:#.*)?)$''',
  );
  final positions = [
    for (final (i, line) in lines.indexed)
      if (match.hasMatch(line)) i,
  ];
  if (positions.length != 1)
    throw const FormatException('Version in the manifest not clear');
  final i = positions.single;
  final changed = 'version: $version${match.firstMatch(lines[i])![1]}';
  final start = i < 3 ? 0 : i - 3,
      end = i + 4 > lines.length ? lines.length : i + 4;
  final range = '${start + 1}${end - start == 1 ? "" : ",${end - start}"}';
  return [
    '--- a/$path',
    '+++ b/$path',
    '@@ -$range +$range @@',
    for (final line in lines.sublist(start, i)) ' $line',
    '-${lines[i]}',
    '+$changed',
    for (final line in lines.sublist(i + 1, end)) ' $line',
    '',
  ].join('\n');
}

Future<Json> prepareRelease(
  String key,
  Json profile,
  Directory checkout,
  String base,
  String? current,
  Object? report,
) async {
  final root = Directory(checkout.resolveSymbolicLinksSync());
  // This path validates historical release reports. Local Dart self-checks
  // have a separate contract and cannot grant release approval.
  final identity = await identifyCheckout(root, profile, dartFactory: false);
  final head = identity['head'] as String;
  Future<String> git(List<String> args) =>
      checkoutGit(root, ['--no-replace-objects', ...args]);
  if ((await git(['status', '--porcelain'])).isNotEmpty)
    throw const FormatException('Working Directory is not clean');
  requireReleaseEvidence(report, key, identity, profile);
  final start = await git([
    'rev-parse',
    '--verify',
    '--end-of-options',
    '$base^{commit}',
  ]);
  if (start == head || await git(['merge-base', start, head]) != start)
    throw const FormatException('Base must be a real ancestor of HEAD');
  final messages = (await git(['log', '--format=%B%x00', '$start..$head']))
      .split('\x00')
      .map((m) => m.trim())
      .where((m) => m.isNotEmpty)
      .toList();
  final paths = const LineSplitter().convert(
    await git(['diff', '--no-ext-diff', '--name-status', start, head]),
  );
  if (paths.isEmpty || messages.isEmpty)
    throw const FormatException('No changes since the base');
  String? manifest, original;
  if (identity['type'] != 'warp-factory') {
    manifest = p.posix.normalize(
      p.posix.join(identity['directory'] as String? ?? '.', 'pubspec.yaml'),
    );
    original = '${await git(["show", "$head:$manifest"])}\n';
    final found = (loadYaml(original)['version'] ?? '').toString();
    if (current != null && current.isNotEmpty && current != found)
      throw const FormatException('Version contradicts the manifest');
    current = found;
  }
  if (current == null || current.isEmpty)
    throw const FormatException('Specify --current X.Y.Z for the factory');
  final version = bumpVersion(current, messages);
  final patch = manifest == null
      ? ''
      : _manifestPatch(manifest, original!, current, version);
  await verifyGitOrigin(root, identity['repository'] as String);
  if (await git(['rev-parse', 'HEAD']) != head ||
      (await git(['status', '--porcelain'])).isNotEmpty)
    throw const FormatException('Checkout has changed during preparation');
  final changes = messages.map((m) => '- ${m.split("\n").first}').join('\n');
  final migration = messages.any(breakingChange.hasMatch)
      ? 'Incompatible change detected. Complete migration before release.'
      : 'Check compatibility manually using the diff.';
  final notes =
      '# $key $version · Draft\n\n$changes\n\n$migration\n\nRevision \x60$head\x60';
  return {
    'status': 'draft',
    'project': key,
    'repository': identity['repository'],
    'base': start,
    'head': head,
    'version': version,
    'paths': paths,
    'checks': (report as Json)['steps'].length,
    'notes': notes,
    'changelog': '## $version\n\n$changes\n',
    'readme':
        'Version in preparation **$version** · ${paths.length} Changed paths\n\n$changes',
    'manifest_patch': patch,
    'pr_title': 'chore: ready $key $version before',
    'pr_body':
        '$notes\n\n- [ ] Checking Changes and Migration\n- [ ] Re-test the changed status\n- [ ] Release separately',
  };
}

void exportRelease(Json draft, Directory checkout, Directory output) {
  final root = checkout.resolveSymbolicLinksSync();
  final parent = output.absolute.parent.resolveSymbolicLinksSync();
  final dest = p.join(parent, p.basename(output.path));
  if (p.equals(root, dest) ||
      p.isWithin(root, dest) ||
      ['.', '..', ''].contains(p.basename(output.path))) {
    throw const FormatException(
      'Select export folders outside the target project',
    );
  }
  if (FileSystemEntity.typeSync(dest, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw const FormatException('Release destination already exists');
  }
  final target = Directory(dest)..createSync();
  if (!p.equals(target.resolveSymbolicLinksSync(), dest))
    throw const FormatException('Release destination changed');
  final files = {
    'RELEASE.md': draft['notes'],
    'CHANGELOG.fragment.md': draft['changelog'],
    'README.fragment.md': draft['readme'],
    'PULL_REQUEST.md': draft['pr_body'],
    'pubspec.patch': draft['manifest_patch'],
    'release.json': const JsonEncoder.withIndent('  ').convert(draft),
  };
  for (final entry in files.entries) {
    if (entry.value.isNotEmpty) {
      File(p.join(dest, entry.key))
        ..createSync(exclusive: true)
        ..writeAsStringSync(entry.value);
    }
  }
}
