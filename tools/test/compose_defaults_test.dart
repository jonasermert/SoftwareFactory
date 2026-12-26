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
        final reference = readCompose('${directory}compose.reference.yaml');
        final service = defaults['services']['dashboard'] as Map;
        final legacy = reference['services']['dashboard'] as Map;
        expect(service.remove('build'), {
          'context': context,
          'dockerfile': 'infrastructure/Dockerfile.dart',
        });
        expect(legacy['build'], {
          'context': context,
          'dockerfile': 'infrastructure/Dockerfile',
        });
        expect(defaults['name'], 'softwarefactory-dart');
        expect(reference.containsKey('name'), isFalse);
        expect(defaults['volumes'].keys, ['dart-board', 'projects']);
        expect(reference['volumes'].keys, ['board']);
        expect(service['healthcheck']['test'], [
          'CMD',
          '/app/bin/factory_server',
          'health',
        ]);
        expect(legacy['healthcheck']['test'][1], 'python');
        for (final entry in [(service, 'dart-board'), (legacy, 'board')]) {
          final (config, board) = entry;
          expect(config['ports'], ['127.0.0.1:8765:8765']);
          expect(config['volumes'], [
            '$board:/data',
            if (board == 'dart-board') 'projects:/projects',
            '$context/.factory/runs:/reports:ro',
          ]);
          expect(config['read_only'], isTrue);
          expect(config['cap_drop'], ['ALL']);
          expect(config['security_opt'], ['no-new-privileges:true']);
          expect(config['privileged'], isNot(true));
        }
        expected['services']['dashboard']['volumes'][2] =
            '$context/.factory/runs:/reports:ro';
        expect(defaults, expected);
      },
    );
  }
}
