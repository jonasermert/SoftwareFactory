import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory home;
  setUp(() {
    home = Directory.systemTemp.createTempSync('portable profile ');
  });
  tearDown(() => home.deleteSync(recursive: true));

  test('checkout discovery keeps existing data separate and requires an explicit selection on conflict', () {
    final root = Directory(
      p.join(home.path, 'IdeaProjects', 'softwarefactory'),
    );
    for (final name in ['config/projects.yaml', 'scripts/dashboard.py']) {
      File(p.join(root.path, name)).createSync(recursive: true);
    }
    for (final trial in [false, true]) {
      final suffix = trial ? '-dart' : '';
      Directory select({
        String? override,
        Map<String, String> env = const {},
      }) => portableState(home, home, env, trial: trial, selected: override);
      final checkout = p.join(
        root.resolveSymbolicLinksSync(),
        '.factory$suffix',
      );
      final standalone = p.join(home.path, '.softwarefactory$suffix');
      expect(select().path, checkout);
      File(p.join(standalone, 'board.sqlite3')).createSync(recursive: true);
      expect(select().path, standalone);
      File(p.join(checkout, 'board.sqlite3')).createSync(recursive: true);
      expect(() => select(), throwsFormatException);
      expect(select(env: {'FACTORY_STATE': checkout}).path, checkout);
      expect(
        select(
          override: '~/.softwarefactory$suffix',
          env: {'FACTORY_STATE': checkout},
        ).path,
        standalone,
      );
    }
  });

  test('first start rejects short, mismatched and overlong passwords, restart is silent', () async {
    final db = await BoardStore.open(home);
    addTearDown(db.close);
    final access = Access(db, {});
    final inputs = [
      'short',
      'x' * 257,
      'portable-test-password',
      'different',
      'portable-test-password',
      'portable-test-password',
    ];
    Future<void> start() => portableAccount(
      access,
      secret: (_) => inputs.removeAt(0),
      show: (_) {},
    );
    await start();
    expect(inputs, isEmpty);
    await start();
    expect(await db.rows('SELECT name,role FROM accounts'), [
      {'name': 'admin', 'role': 'admin'},
    ]);
  });
  test('portable flags exclude container binds and reject bad ports', () {
    for (final bad in [
      ['--port', '0'],
      ['--port', '65536'],
      ['--port', 'hi'],
      ['--ephemeral', '--port', '8765'],
      ['--container'],
      ['exec'],
      ['--state', ''],
    ]) {
      expect(() => PortableLaunch.parse(bad), throwsFormatException);
    }
    final options = PortableLaunch.parse([
      '--offline',
      '--state',
      home.path,
      '--no-browser',
    ]);
    expect(options.offline && options.noBrowser, isTrue);
    expect(options.port, 8765);
    expect(PortableLaunch.parse(['--ephemeral', '--state', home.path]).port, 0);
    final plan = options.manifest(Directory('../..'));
    expect(
      plan.readAsBytesSync(),
      File('../../campaigns/regression-pilot.yaml').readAsBytesSync(),
    );
    plan.writeAsStringSync('local changes');
    expect(
      options.manifest(Directory('../..')).readAsStringSync(),
      'local changes',
    );
  });
  test(
    'SSH instructions never interpolate arbitrary host or login strings',
    () {
      expect(
        tunnelHint(12345, 'local', 'mac.local'),
        'ssh -NT -o ExitOnForwardFailure=yes -L 127.0.0.1:12345:127.0.0.1:12345 local@mac.local',
      );
      for (final bad in ['user@other', 'localhost;id', '-o', 'bad\nname', '']) {
        expect(tunnelHint(8765, bad, 'localhost'), isNull);
        expect(tunnelHint(8765, 'local', bad), isNull);
      }
    },
  );
}
