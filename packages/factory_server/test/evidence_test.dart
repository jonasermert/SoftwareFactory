import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  final fixture = jsonDecode(
    File('../../docs/contracts/evidence.json').readAsStringSync(),
  );
  test(
    'hosted and hardware gates require unanimous evidence on the same commit',
    () {
      final expected = fixture['evidence'];
      expect(evidenceMatrix(stableCandidate, expected['rows']), expected);
      expect(
        stableReport(stableCandidate, fixture['checks'], 1000)['matrix'],
        fixture['stable'],
      );
      expect(() => evidenceMatrix('invalid', []), throwsFormatException);
      final checks = fixture['checks'];
      expect(
        stableReport(stableCandidate, checks, 999 + 7 * 86400)['open'],
        hasLength(9),
      );
      expect(stableReport(stableCandidate, checks, 998)['open'], hasLength(9));
    },
  );
  test('machine admission matches Python and keeps hysteresis', () {
    final node = Map<String, dynamic>.from(fixture['node']);
    expect(nodeReasons(node, fixture['request'], 1000), fixture['reasons']);
    for (final load in [90, 85, 71, 70, 89]) {
      nodeHeartbeat(node, {'loadPercent': load, 'sentAt': 975}, 1000);
      expect(node['overloaded'], [90, 85, 71].contains(load));
    }
    expect(
      () => nodeHeartbeat(node, {'loadPercent': 101}, 1000),
      throwsFormatException,
    );
    expect(
      () => nodeCapabilities({
        ...node,
        'slots': 1,
        'actions': ['exec'],
      }),
      throwsFormatException,
    );
    expect(
      nodeCapabilities({
        ...node,
        'slots': 1,
        'actions': ['tree', 'tree'],
      })['actions'],
      ['tree'],
    );
  });
  test(
    'artifact and nested report digests both bind to the revision',
    () async {
      final folder = Directory.systemTemp.createTempSync('proof-');
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/app.zip')
        ..writeAsStringSync('synthetic archive');
      final data = <String, dynamic>{
        'schema': 'factory.artifact.v1',
        'file': 'app.zip',
        'commit': stableCandidate,
        'sha256': sha256.convert(file.readAsBytesSync()).toString(),
        'packages': ['package'],
        'locks': ['pubspec.lock'],
        'missing': [],
        'tools': {
          'frameworkVersion': '3',
          'dartSdkVersion': '3',
          'python': '3',
        },
        'reports': [
          for (final step in ['coverage', 'analyze'])
            {'step': step, 'commit': stableCandidate, 'result': 'passed'},
        ],
      };
      for (final report in data['reports']) {
        report['sha256'] = evidenceDigest(report);
      }
      data['checksum'] = evidenceDigest(data);
      await verifyArtifact(data, file, stableCandidate);
      data['reports'].first['step'] = 'test';
      data['checksum'] = evidenceDigest(data, 'checksum');
      await expectLater(
        verifyArtifact(data, file, stableCandidate),
        throwsFormatException,
      );
    },
  );
  test(
    'reproduction validates profile and step before running fixed Git checks',
    () async {
      final root = Directory.systemTemp.createTempSync('repeat-');
      addTearDown(() => root.delete(recursive: true));
      await checkoutGit(root, ['init', '-q']);
      File('${root.path}/pubspec.lock').writeAsStringSync('synthetic');
      await checkoutGit(root, ['add', '.']);
      await checkoutGit(root, [
        '-c',
        'user.name=Testing',
        '-c',
        'user.email=test@example.invalid',
        'commit',
        '-qm',
        'base',
      ]);
      final head = await checkoutGit(root, ['rev-parse', 'HEAD']);
      final profile = await captureEnvironment(root);
      expect(profile['tools'], isNot(contains('python')));
      expect(jsonEncode(profile), isNot(contains(root.path)));
      expect(profile['locks']['pubspec.lock'], isNotEmpty);
      for (final step in gitChecks) {
        final data = <String, dynamic>{
          'schema': 'factory.reproduction.v1',
          'step': step,
          'commit': head,
          'profile': profile,
        };
        data['checksum'] = evidenceDigest(data);
        expect((await reproduce(data, root))['state'], 'preview');
        final result = await reproduce(data, root, step: step);
        expect(result['state'], 'passed');
        expect(result['environment'], 'same');
        await expectLater(
          reproduce(data, root, step: 'custom'),
          throwsFormatException,
        );
        await expectLater(
          reproduce({...data, 'commit': stableCandidate}, root),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'Dart artifact proofs require real tool identities and linked lock records',
    () async {
      final folder = Directory.systemTemp.createTempSync('proof-v2-');
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/app.zip')
        ..writeAsStringSync('synthetic archive');
      File('${folder.path}/pubspec.lock')
          .writeAsStringSync('packages: {fixture: {version: 1.0.0}}');
      final generated = await buildArtifactProof(
        {
          'head': stableCandidate,
          'target': 'package',
          'passed': ['coverage', 'analyze'],
        },
        folder,
        'app.zip',
        sha256.convert(file.readAsBytesSync()).toString(),
      );
      const tools = {
        'frameworkVersion': '3.50.4',
        'dartSdkVersion': '3.14.4',
        'dartRuntimeVersion': '3.14.3',
      };
      Future<void> check([Map<String, dynamic> changes = const {}]) async {
        final data = {
          ...generated,
          'schema': 'factory.artifact.v2',
          'runtime': 'dart',
          'tools': tools,
          'missing': [],
          ...changes,
        };
        data['checksum'] = evidenceDigest(data, 'checksum');
        await verifyArtifact(data, file, stableCandidate);
      }

      await check();
      for (final changes in <Map<String, dynamic>>[
        {'schema': 'factory.artifact.v1'},
        {'schema': 'factory.artifact.v3'},
        {'runtime': 'python'},
        {
          'tools': {...tools, 'python': '3.11'},
        },
        for (final name in tools.keys) ...[
          {
            'tools': {...tools}..remove(name),
          },
          {
            'tools': {...tools, name: '3.14.4 /home/private'},
          },
          {
            'tools': {...tools, name: 42},
          },
        ],
        {
          'locks': {'pubspec.lock': 'truncated'},
        },
        {
          'locks': {'package-lock.json': 'b' * 64},
        },
        {
          'packages': [
            {'package': '/path', 'version': '1.0.0', 'lock': 'pubspec.lock'},
          ],
        },
        {
          'missing': ['coverage'],
        },
        {
          'reports': [generated['reports'].first],
        },
        {
          'reports': [
            {...generated['reports'].first, 'result': 'failed'},
            generated['reports'].last,
          ],
        },
      ]) {
        await expectLater(
          check(changes),
          throwsFormatException,
          reason: changes.toString(),
        );
      }
      file.writeAsStringSync('changed');
      await expectLater(check(), throwsFormatException);
    },
  );
}
