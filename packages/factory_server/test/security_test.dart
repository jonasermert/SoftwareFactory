import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

final fixture = jsonDecode(
  File('../../docs/contracts/security.json').readAsStringSync(),
);
final archive = base64Decode(fixture['zip']);
final index = decodePubFeed(archive);
const admin = <String, dynamic>{'role': 'admin', 'sid': 5, 'name': 'tester'};
const key = 'demoexpenses';
RowData package(
  String version, {
  String name = 'demo',
  String url = 'https://pub.dev',
}) => {
  'dependency': 'direct main',
  'version': version,
  'source': 'hosted',
  'description': {'url': url, 'name': name},
};
List<int> lock(String version, {RowData extra = const {}}) => utf8.encode(
  jsonEncode({
    'packages': {'demo': package(version), ...extra},
  }),
);
Matcher code(String value) =>
    throwsA(isA<CheckFailure>().having((e) => e.code, 'code', value));

class Fixture {
  late Dashboard app;
  late Directory state, dir;
  File get lockfile => File('${dir.path}/pubspec.lock');
  Future<void> git(List<String> args) async {
    final result = await Process.run('git', ['-C', dir.path, ...args]);
    expect(result.exitCode, 0, reason: result.stderr);
  }

  Future<void> init({bool web = false}) async {
    final temp = Directory.systemTemp.createTempSync('pub-guard-');
    addTearDown(() => temp.delete(recursive: true));
    state = Directory(temp.resolveSymbolicLinksSync());
    dir = Directory('${state.path}/repo')..createSync();
    dir = Directory(dir.resolveSymbolicLinksSync());
    File('${dir.path}/pubspec.yaml').writeAsStringSync(
      'name: $key\ndependencies:\n  flutter: {sdk: flutter}\n  demo: ^1.0.0\n',
    );
    lockfile.writeAsBytesSync(lock('1.0.0'));
    await git(['init', '-b', 'main']);
    await git([
      'remote',
      'add',
      'origin',
      'https://github.com/sample_apps/$key.git',
    ]);
    await git(['add', '.']);
    await git([
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.com',
      'commit',
      '-m',
      'fixture',
    ]);
    File('${state.path}/checkouts.json')
        .writeAsStringSync(jsonEncode({key: dir.path}));
    app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: !web,
      webCheckoutConfig: web ? File('${state.path}/checkouts.json') : null,
    );
    addTearDown(app.close);
  }
}

void main() {
  test('Python advisory archive and public versus private package sources', () {
    expect(index['demo'], hasLength(1));
    expect(inspectPackages(fixture['input'], index), fixture['output']);
    for (final e in {
      '0.9.9': 0,
      '1.0.0': 1,
      '1.2.0-beta.1': 1,
      '1.2.0': 0,
      '1.2.1': 0,
    }.entries) {
      expect(
        inspectPackages({'demo': package(e.key)}, index)['findings'],
        hasLength(e.value),
      );
    }
    expect(
      inspectPackages({
        'demo': package('1.0.0', url: 'https://private.invalid'),
      }, index)['skipped'],
      1,
    );
    expect(() => decodePubFeed([1, 2, 3]), throwsA(anything));
  });

  test(
    'inclusive end, Pub build order, exact versions and unsupported ranges',
    () {
      final event = <String, dynamic>{
        'ranges': [
          {
            'type': 'ECOSYSTEM',
            'events': [
              <String, dynamic>{'introduced': '0'},
              <String, dynamic>{'last_affected': '2.0.0'},
            ],
          },
        ],
      };
      expect(affectedVersion('2.0.0', event).$1, isTrue);
      expect(affectedVersion('2.0.0+1', event).$1, isFalse);
      expect(
        affectedVersion('2.0.0', {
          'versions': ['2.0.0'],
        }).$1,
        isTrue,
      );
      expect(pubNewer('1.10.0', '1.9.9'), isTrue);
      expect(pubNewer('1.0.0', '1.0.0-beta.3'), isTrue);
      expect(pubNewer('1.0.0-beta.1', '1.0.0'), isFalse);
      expect(pubNewer('2.0.0', '2.0.0'), isFalse);
      expect(pubNewer('1.1.1', '1.1.1+2'), isFalse);
      expect(pubNewer('1.0.0+10', '1.0.0+9'), isTrue);
      expect(pubNewer('1.0.0-beta.2', '1.0.0-beta.11'), isFalse);
      expect(
        () => affectedVersion('2.0.0', {
          'ranges': [
            {'type': 'GIT'},
          ],
        }),
        code('unsupported'),
      );
    },
  );

  test(
    'upgrades cannot replace a finding with another or hide a prior source',
    () {
      guardUpgrade(lock('1.0.0'), lock('1.2.0'), 'demo', index);
      expect(
        () => guardUpgrade(lock('1.0.0'), lock('1.1.0'), 'demo', index),
        code('securityBlocked'),
      );
      expect(
        () => guardUpgrade(lock('1.2.0'), lock('1.3.0'), 'demo', index),
        code('securityChanged'),
      );
      expect(
        () => guardUpgrade(
          lock('1.0.0'),
          lock('1.2.0', extra: {'other': package('1.1.0', name: 'other')}),
          'demo',
          {...index, 'other': index['demo']!},
        ),
        code('securityBlocked'),
      );
      expect(
        () => guardUpgrade(
          lock('1.0.0'),
          lock(
            '1.2.0',
            extra: {'demo': package('1.2.0', url: 'https://private.invalid')},
          ),
          'demo',
          index,
        ),
        code('securityBlocked'),
      );
    },
  );

  test('cache reuse, latest advisories, administrator scope, missing lock and expiry', () async {
    final f = Fixture();
    await f.init();
    var downloads = 0;
    final service = SecurityCenter(
      f.app,
      download: () async {
        downloads++;
        return archive;
      },
    );
    service.request();
    service.request(force: true);
    await service.running;
    await service.scan();
    expect(downloads, 1);
    expect(service.warnings.single['severity'], 'HIGH');
    expect(
      service.result['rows'].single['findings'].single['upgradable'],
      isTrue,
    );
    expect(
      () => service.handle({'action': 'securityStatus'}, {'role': 'viewer'}),
      throwsA(isA<Denied>()),
    );
    await f.app.security.scan();
    expect(
      (await f.app.snapshotFor(admin))['securityAlerts'].single['advisory'],
      'GHSA-demo-advisory',
    );
    expect(
      (await f.app.snapshotFor({
        'name': 'other',
        'role': 'viewer',
        'projects': [key],
      })).containsKey('securityAlerts'),
      isFalse,
    );
    service.cache.setLastModifiedSync(
      DateTime.now().subtract(Duration(days: 2)),
    );
    final restored = SecurityCenter(
      f.app,
      download: () async => throw const SocketException('offline'),
    );
    await restored.scan(force: true);
    expect(restored.result['status'], 'cached');
    expect(() => restored.freshIndex, code('securityStale'));
    f.lockfile.deleteSync();
    await restored.scan();
    expect(restored.result['rows'].single['error'], 'lock');
  });

  test(
    'unavailable feed is never treated as clean, wrong origins rejected',
    () async {
      final f = Fixture();
      await f.init();
      final service = SecurityCenter(
        f.app,
        download: () async => throw const SocketException('offline'),
      );
      await service.scan();
      expect(service.result['status'], 'unavailable');
      expect(service.result['rows'].single['error'], 'feed');
      await f.git([
        'remote',
        'set-url',
        'origin',
        'https://github.com/other/$key',
      ]);
      await service.scan();
      expect(service.result['rows'].single['error'], 'lock');
    },
  );
}
