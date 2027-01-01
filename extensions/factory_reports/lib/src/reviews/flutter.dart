part of '../../factory_reports.dart';

List _flutter(int phase, _Map data) {
  final files = (data['files'] as Map? ?? {}).keys.cast<String>().toSet();
  final Map spec = data['spec'] ?? {}, flutter = spec['flutter'] ?? {};
  final List fonts = flutter['fonts'] ?? [];
  final output = [];
  switch (phase) {
    case 171:
      for (final entry in flutter['assets'] ?? []) {
        final path = entry is Map ? entry['path'] : entry;
        if (!populated(path) ||
            path.startsWith('/') ||
            path.split('/').contains('..')) {
          output.add('Check the path manually');
        } else if (path.endsWith('/')) {
          if (!files.any(
            (k) =>
                k.startsWith(path) && !k.substring(path.length).contains('/'),
          ))
            output.add(path);
        } else if (!files.contains(path)) {
          output.add(path);
        }
      }
      return output;
    case 172:
      for (final family in fonts) {
        for (final entry in family['fonts']) {
          final String path = entry['asset'];
          if (!files.contains(path))
            output.add({
              'family': family['family'],
              'missing': path.startsWith('/') || path.contains('..')
                  ? 'Path invalid'
                  : path,
            });
        }
      }
      return output;
    case 173:
      final counts = _counts([
        for (final family in fonts)
          for (final row in family['fonts'])
            (family['family'], row['weight'] ?? 400, row['style'] ?? 'normal'),
      ]);
      return [
        for (final e in counts.entries)
          if (e.value > 1)
            {
              'family': e.key.$1,
              'weight': e.key.$2,
              'style': e.key.$3,
              'entries': e.value,
            },
      ];
    case 174:
      const markers = {
        'android': ['android/app/build.gradle', 'android/app/build.gradle.kts'],
        'ios': ['ios/Runner/Info.plist'],
        'macos': ['macos/Runner/Info.plist'],
        'web': ['web/index.html'],
        'linux': ['linux/CMakeLists.txt'],
        'windows': ['windows/CMakeLists.txt'],
      };
      return [
        if (files.isNotEmpty)
          for (final e in markers.entries)
            {
              'platform': e.key,
              'entry': e.value.firstWhereOrNull(files.contains),
            },
      ];
    case 175:
      return [
        if (files.isNotEmpty)
          for (final folder in ['test', 'integration_test'])
            {
              'kind': folder,
              'tests': files
                  .where(
                    (k) => k.startsWith('$folder/') && k.endsWith('_test.dart'),
                  )
                  .sorted(),
            },
      ];
    case 176:
      if (spec.isEmpty || files.contains('lib/main.dart')) return [];
      return [
        {
          'package': spec['name'],
          'missing': [
            if (!files.contains('example/pubspec.yaml')) 'manifest',
            if (!files.contains('example/lib/main.dart')) 'entry',
            if (!files.any(
              (k) => k.startsWith('example/test/') && k.endsWith('_test.dart'),
            ))
              'tests',
          ],
        },
      ];
    case 177:
    case 179:
      for (final section in ['dependencies', 'dev_dependencies']) {
        for (final e in ((spec[section] ?? {}) as Map).entries) {
          var v = e.value;
          if (phase == 177) {
            if (v is! Map || !v.containsKey('path')) continue;
          } else {
            if (v is Map) {
              if (['sdk', 'git', 'path'].any(v.containsKey)) continue;
              v = v['version'];
            }
            if (v != null && !['', 'any'].contains(v.toString().trim()))
              continue;
          }
          output.add({'section': section, 'package': e.key});
        }
      }
      return output;
    case 178:
      return [
        ...((spec['dependency_overrides'] ?? {}) as Map).keys
            .cast<String>()
            .sorted(),
        if (files.contains('pubspec_overrides.yaml')) 'pubspec_overrides.yaml',
      ];
    default:
      if (!files.contains('lib/main.dart')) return [];
      return [
        if (!RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][\w.+-]+)?$')
            .hasMatch(spec['version'].toString()))
          'Version missing or unclear',
        if (!populated(spec['environment']?['sdk']))
          'SDK specification missing',
        if (spec['publish_to'] != 'none') 'Checking publication protection',
      ];
  }
}
