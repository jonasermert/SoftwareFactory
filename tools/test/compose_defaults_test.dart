import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Map<String, dynamic> readCompose(String path) =>
    jsonDecode(jsonEncode(loadYaml(File(path).readAsStringSync())))
        as Map<String, dynamic>;

void main() {
  for (final directory in ['', 'infrastructure/']) {
    final context = directory.isEmpty ? '.' : '..';
    test(
      '${directory}compose.yaml builds the Dart service with isolated state',
      () {
        final expected = readCompose('compose.dart.yaml');
        final defaults = readCompose('${directory}compose.yaml');
        final service = defaults['services']['dashboard'] as Map;
        expect(service.remove('build'), {
          'context': context,
          'dockerfile': 'infrastructure/Dockerfile.dart',
        });
        expect(defaults['name'], 'softwarefactory-dart');
        expect(defaults['volumes'].keys, ['dart-board', 'projects']);
        expect(service['healthcheck']['test'], [
          'CMD',
          '/app/bin/factory_server',
          'health',
        ]);
        expect(service['ports'], ['127.0.0.1:8765:8765']);
        expect(service['volumes'], [
          'dart-board:/data',
          'projects:/projects',
          '$context/.factory/runs:/reports:ro',
        ]);
        expect(service['read_only'], isTrue);
        expect(service['cap_drop'], ['ALL']);
        expect(service['security_opt'], ['no-new-privileges:true']);
        expect(service['privileged'], isNot(true));
        expected['services']['dashboard']['volumes'][2] =
            '$context/.factory/runs:/reports:ro';
        expect(defaults, expected);
      },
    );
  }
}
