import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../containers/registry.dart';

void main() {
  final version = File('VERSION').readAsStringSync().trim();
  final sha = 'a' * 40;
  final env = {
    'GITHUB_EVENT_NAME': 'release',
    'GITHUB_REF_NAME': 'v$version',
    'GITHUB_SHA': sha,
    'GITHUB_ACTIONS': 'true',
    'GITHUB_REPOSITORY': 'jonasermert/SoftwareFactory',
  };
  final flow = loadYaml(File('.github/workflows/ghcr.yml').readAsStringSync());
  final job = flow['jobs']['publish'];
  test('release tag must match the checkout', () {
    expect(registryTags(env, version), [
      '$image:sha-$sha',
      '$image:latest',
      '$image:$version',
    ]);
    for (final change in [
      {'GITHUB_REF_NAME': 'bad/tag'},
      {'GITHUB_REF_NAME': 'v0.0.0-invalid'},
      {'GITHUB_REF_NAME': 'v$version\nextra'},
      {'GITHUB_SHA': 'main'},
      {'GITHUB_REPOSITORY': 'fork/softwarefactory'},
      {'GITHUB_EVENT_NAME': 'pull_request'},
    ]) {
      expect(
        () => registryTags({...env, ...change}, version),
        throwsFormatException,
      );
    }
  });
  test('manual run on the release tag adds the version', () {
    final tag = {
      ...env,
      'GITHUB_EVENT_NAME': 'workflow_dispatch',
      'GITHUB_REF_TYPE': 'tag',
    };
    expect(registryTags(tag, version), [
      '$image:sha-$sha',
      '$image:latest',
      '$image:$version',
    ]);
    for (final change in [
      {'GITHUB_REF_NAME': 'v0.0.1'},
      {'GITHUB_REF_NAME': 'main'},
      // A branch may carry the same name as the tag.
      {'GITHUB_REF_TYPE': 'branch'},
      {'GITHUB_EVENT_NAME': 'push'},
    ]) {
      expect(
        () => registryTags({...tag, ...change}, version),
        throwsFormatException,
      );
    }
    expect(job['if'], contains("startsWith(github.ref, 'refs/tags/v')"));
  });
  test('manual bootstrap is scoped to main and pushes never upload', () async {
    for (final event in ['push', 'workflow_dispatch']) {
      final main = {
        ...env,
        'GITHUB_REF_NAME': 'main',
        'GITHUB_EVENT_NAME': event,
      };
      expect(registryTags(main, version), ['$image:sha-$sha', '$image:latest']);
      expect(
        () => registryTags({...main, 'GITHUB_REF_NAME': 'feature'}, version),
        throwsFormatException,
      );
      if (event == 'push')
        await expectLater(
          publish(main, version, (_) => fail('unexpected docker invocation')),
          throwsStateError,
        );
    }
    expect(flow['on'].keys, ['workflow_dispatch']);
    expect(flow['permissions'], {'contents': 'read'});
    expect(job['permissions'], {'contents': 'read', 'packages': 'write'});
    final steps = job['steps'] as List;
    final runs = steps.map((s) => s['run']).whereType<String>().toList();
    for (final arch in architectures) {
      expect(
        runs,
        containsAllInOrder([
          'dart run tools/dart_distribution.dart container $arch',
          'dart run tools/checks/check_distribution.dart container $arch',
          'dart tools/containers/registry.dart publish',
        ]),
      );
    }
    for (final step in steps.where(
      (s) =>
          s['run'] == 'dart tools/containers/registry.dart publish' ||
          s['uses'] == 'docker/login-action@v4',
    )) {
      expect(step['if'], "github.event_name != 'push'");
    }
  });
  test('pull-only stack keeps isolated data and invokes native health', () {
    final stack = loadYaml(
      File('compose/compose.ghcr.yaml').readAsStringSync(),
    );
    final service = stack['services']['dashboard'];
    expect(stack['name'], 'softwarefactory-dart');
    expect(service.containsKey('build'), isFalse);
    expect(service['image'], image + r':${FACTORY_TAG:-latest}');
    expect(service['volumes'], ['dart-board:/data', 'projects:/projects']);
    expect(service['read_only'], isTrue);
    expect(service['ports'], ['127.0.0.1:8765:8765']);
    expect(service['cap_drop'], ['ALL']);
    expect(service['security_opt'], ['no-new-privileges:true']);
    expect(service['healthcheck']['test'], [
      'CMD',
      '/app/bin/factory_server',
      'health',
    ]);
  });
  for (final (store, failure) in [
    for (final store in ['classic', 'containerd'])
      for (final failure in [
        'revision',
        'platform',
        'digest',
        'nested',
        'index',
        'none',
      ])
        (store, failure),
  ]) {
    test('promotion from $store store with $failure discrepancy', () async {
      final calls = <List<String>>[];
      final ids = {
        'amd64': 'sha256:${'1' * 64}',
        'arm64': 'sha256:${'2' * 64}',
      };
      // The containerd store names an image by its manifest digest.
      final digests = store == 'containerd' && failure != 'digest'
          ? ids
          : {'amd64': 'sha256:${'3' * 64}', 'arm64': 'sha256:${'4' * 64}'};
      Future<String> docker(List<String> args) async {
        calls.add(args);
        if (args[0] == 'image') {
          final arch = args.last.endsWith('amd64') ? 'amd64' : 'arm64';
          return jsonEncode([
            {
              'Id': ids[arch],
              'Architecture': failure == 'platform' ? 'amd64' : arch,
              'Os': 'linux',
              'Config': {
                'Labels': {
                  'org.opencontainers.image.revision': failure == 'revision'
                      ? 'b' * 40
                      : sha,
                },
              },
              'RepoDigests': ['$image@${digests[arch]}'],
            },
          ]);
        }
        if (args.contains('inspect')) {
          if (args[3].contains('@')) {
            final arch = architectures.singleWhere(
              (a) => args[3].endsWith(digests[a]!),
            );
            if (failure == 'nested') return jsonEncode({'manifests': []});
            return jsonEncode({
              'config': {
                'digest': failure == 'digest' || store == 'containerd'
                    ? 'sha256:${'5' * 64}'
                    : ids[arch],
              },
            });
          }
          return jsonEncode({
            'manifests': [
              for (final arch in architectures)
                if (arch != 'arm64' || failure != 'index')
                  {
                    'digest': digests[arch],
                    'platform': {'os': 'linux', 'architecture': arch},
                  },
            ],
          });
        }
        return '';
      }

      final result = publish(env, version, docker);
      if (failure == 'none') {
        await result;
        expect(
          calls.last,
          containsAll([
            '$image:latest',
            '$image:$version',
            for (final d in digests.values) '$image@$d',
          ]),
        );
        expect(
          calls.where((c) => c.first == 'tag').map((c) => c[1]),
          ids.values,
        );
      } else {
        await expectLater(result, throwsStateError);
        expect(calls.expand((c) => c), isNot(contains('$image:latest')));
        if (failure == 'revision' || failure == 'platform')
          expect(calls.every((c) => c.first == 'image'), isTrue);
      }
    });
  }
}
