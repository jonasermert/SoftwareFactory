import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_core/factory_core.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  final a = 'a' * 40, b = 'b' * 40;
  Directory fixture() {
    final root = Directory.systemTemp.createTempSync('private release ');
    addTearDown(() => root.delete(recursive: true));
    return root;
  }

  test(
    'environment comparisons request Python only when present in evidence',
    () {
      final native = <String, dynamic>{
        'tools': {'dartSdkVersion': '3.14.4'},
      };
      final historical = <String, dynamic>{
        'tools': {'dartSdkVersion': '3.14.3', 'python': '3.12.16'},
      };
      final same = compareEnvironments(native, native);
      expect(same.any((v) => v.startsWith('tools.python ')), isFalse);
      expect(same, contains('tools.dartSdkVersion · 3.14.4 → 3.14.4 · Equal'));
      final mixed = compareEnvironments(native, historical);
      expect(
        mixed,
        contains(
          'tools.python · missing → 3.12.16 · Other environment · Re-examine steps',
        ),
      );
      expect(
        compareEnvironments(historical, native),
        contains(
          'tools.python · 3.12.16 → missing · Other environment · Re-examine steps',
        ),
      );
    },
  );

  final binary = Platform.environment['FACTORY_DART_BINARY'];
  test(
    'compiled environment reports standalone Dart but never invents an SDK',
    () async {
      final root = fixture();
      Future<Map> probe(String path) async {
        final result = await Process.run(
          binary!,
          ['environment', root.path],
          workingDirectory: root.path,
          includeParentEnvironment: false,
          environment: {
            'PATH': path,
            'FACTORY_ROOT': Directory('../..').absolute.path,
            if (Platform.isWindows)
              for (final e in Platform.environment.entries)
                if (['SYSTEMROOT', 'TEMP', 'TMP'].contains(e.key.toUpperCase()))
                  e.key: e.value,
          },
        );
        expect(result.exitCode, 0, reason: result.stderr);
        final data = jsonDecode(result.stdout) as RowData;
        expect(data['schema'], 'factory.environment.v1');
        expect(data['sha256'], evidenceDigest(data, 'sha256'));
        expect(jsonEncode(data), isNot(contains(root.path)));
        return data['tools'] as Map;
      }

      expect(await probe(root.path), isEmpty);
      final bin = File(Platform.resolvedExecutable).parent;
      final version = await Process.run(Platform.resolvedExecutable, [
        '--version',
      ]);
      final sdk = RegExp(r'^Dart SDK version: (\S+)')
          .firstMatch(version.stdout)![1]!;
      final tools = await probe(bin.path);
      expect(tools['dartSdkVersion'], sdk);
      expect(tools.containsKey('python'), isFalse);
      expect(tools.containsKey('frameworkVersion'), isFalse);
    },
    skip: binary == null ? 'Requires the native Dart engine' : false,
  );

  test('an artifact proof exposes package versions but no paths or private lock metadata', () async {
    final root = fixture();
    File('${root.path}/pubspec.lock')
        .writeAsStringSync('packages: {demo: {version: 1.2.3, url: SECRET}}');
    final file = File('${root.path}/a.zip')..writeAsStringSync('fixture');
    final proof = await buildArtifactProof(
      {
        'head': a,
        'target': 'package',
        'passed': ['analyze', 'coverage'],
      },
      root,
      'a.zip',
      sha256.convert(file.readAsBytesSync()).toString(),
    );
    expect(proof['packages'].single['version'], '1.2.3');
    expect(jsonEncode(proof), isNot(contains('SECRET')));
    expect(jsonEncode(proof), isNot(contains(root.path)));
    // A recorded v1 host may have different SDK versions from this runner.
    final v1 = <String, dynamic>{
      ...proof,
      'schema': 'factory.artifact.v1',
      'missing': [],
      'tools': {'python': '3', 'dartSdkVersion': '3', 'frameworkVersion': '3'},
    };
    v1['checksum'] = evidenceDigest(v1, 'checksum');
    await verifyArtifact(v1, file, a);
    await expectLater(verifyArtifact(v1, file, b), throwsFormatException);
    final noReports = {...v1, 'reports': []};
    noReports['checksum'] = evidenceDigest(noReports, 'checksum');
    await expectLater(
      verifyArtifact(noReports, file, a),
      throwsFormatException,
    );
    file.writeAsStringSync('other');
    await expectLater(verifyArtifact(v1, file, a), throwsFormatException);
  });

  test('stable acceptance requires a fresh and real report per duty', () {
    final entry = {
      'commit': stableCandidate,
      'reference': 'report1',
      'mode': 'real',
      'at': 100,
      'status': 'passed',
    };
    final checks = <String, dynamic>{
      for (final key in [
        'Browser',
        'macOS',
        'Windows',
        'Raspberry Pi',
        'Docker',
        'Warp',
        'Pilot',
        'Artifacts',
        'Rollback',
      ])
        key: entry,
    };
    expect(stableReport(stableCandidate, checks, 101)['open'], isEmpty);
    for (final delta in [
      {'commit': b},
      {'mode': 'simulated'},
      {'at': -900000},
      {'reference': ''},
    ]) {
      final open = stableReport(stableCandidate, {
        ...checks,
        'Windows': {...entry, ...delta},
      }, 101)['open'];
      expect(open.single['key'], 'Windows');
    }
  });

  test(
    'classify CI startup, skip and step failures and propagate a failed fetch',
    () async {
      final job = <String, dynamic>{
        'name': 'qa',
        'status': 'completed',
        'steps': [],
        'conclusion': 'failure',
      };
      expect(classifyJob(job)['state'], 'before-steps');
      for (final code in ['cancelled', 'skipped']) {
        expect(classifyJob({...job, 'conclusion': code})['state'], code);
      }
      final failed = classifyJob({
        ...job,
        'message': 'secret /tmp',
        'steps': [
          {'name': 'Tests', 'started_at': 'now', 'conclusion': 'failure'},
        ],
      });
      expect(failed['state'], 'step-failed');
      expect(failed['message'], '–');
      var calls = 0;
      await expectLater(
        observeRun(
          (_) async {
            calls++;
            throw const SocketException('missing');
          },
          'jonasermert/softwarefactory',
          1,
        ),
        throwsA(isA<SocketException>()),
      );
      expect(calls, 1);
    },
  );

  test(
    'hardware cannot be substituted by emulation or by a different commit',
    () {
      final rows = [
        [a, 'browser', 'unknown', 'firefox', 'local', 'passed', 'local'],
        [a, 'browser', 'unknown', 'firefox', 'github', 'step-failed', 'ci'],
        [a, 'pi', 'arm64', 'acceptance', 'emulated', 'passed', 'qemu'],
        [b, 'pi', 'arm64', 'acceptance', 'hardware', 'passed', 'pi'],
      ];
      expect(evidenceMatrix(a, rows)['rows'], hasLength(3));
      expect(evidenceMatrix(a, rows)['open'], hasLength(7));
      expect(evidenceMatrix(b, rows)['open'], hasLength(6));
    },
  );

  test(
    'environment changes expose exactly a changed lock digest and SDK',
    () async {
      final root = fixture();
      final before = await captureEnvironment(root);
      File('${root.path}/pubspec.lock').writeAsStringSync('password: SECRET');
      final after = await captureEnvironment(root);
      after['tools'] = {...before['tools'], 'frameworkVersion': '1.0'};
      expect(jsonEncode(after), isNot(contains('SECRET')));
      expect(jsonEncode(after), isNot(contains(root.path)));
      final differences = compareEnvironments(
        before,
        after,
      ).where((s) => s.contains('Other environment'));
      expect(differences, hasLength(2));
      expect(differences.any((s) => s.startsWith('locks.pubspec.lock')), true);
    },
  );

  test(
    'whitespace reproduction requires an explicit corrected revision',
    () async {
      final root = fixture();
      await checkoutGit(root, ['init', '-b', 'main']);
      Future<String> save(String data) async {
        File('${root.path}/demo.txt').writeAsStringSync(data);
        await checkoutGit(root, ['add', 'demo.txt']);
        await checkoutGit(root, [
          '-c',
          'user.name=Testing',
          '-c',
          'user.email=test@example.invalid',
          'commit',
          '-qm',
          'saved',
        ]);
        return checkoutGit(root, ['rev-parse', 'HEAD']);
      }

      await save('base\n');
      final packet = <String, dynamic>{
        'schema': 'factory.reproduction.v1',
        'step': 'whitespace',
        'commit': await save('bad  \n'),
        'profile': await captureEnvironment(root),
      };
      packet['checksum'] = evidenceDigest(packet);
      expect((await reproduce(packet, root))['state'], 'preview');
      expect(
        (await reproduce(packet, root, step: 'whitespace'))['state'],
        'failed',
      );
      final fixed = await save('good\n');
      await expectLater(
        reproduce(packet, root, step: 'whitespace'),
        throwsFormatException,
      );
      final rerun = await reproduce(
        packet,
        root,
        step: 'whitespace',
        corrected: true,
      );
      expect(rerun['state'], 'passed');
      expect(rerun['commit'], fixed);
      expect(rerun['origin'], packet['checksum']);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
