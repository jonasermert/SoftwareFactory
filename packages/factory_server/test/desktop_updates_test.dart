import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:factory_server/desktop_provider.dart';
import 'package:test/test.dart';

RowData release(String version) => {
  'tag_name': 'windows-v$version',
  'draft': false,
  'prerelease': version.contains('-rc.'),
  'assets': [
    for (final name in [
      'SoftwareFactory-Setup-x64.exe',
      'SoftwareFactory-Windows-x64.zip',
      'SHA256SUMS.txt',
    ])
      {'name': name, 'state': 'uploaded', 'size': 1},
  ],
};

class Releases extends DesktopClient {
  Releases(this.pages);
  final List<Object> pages;
  int calls = 0;
  @override
  Future<dynamic> api(String path, [Map? graph]) async {
    expect(graph, isNull);
    expect(
      path,
      'repos/jonasermert/softwarefactory/releases?per_page=100&page=${++calls}',
    );
    final result = pages.removeAt(0);
    if (result is ProviderProblem) throw result;
    return result;
  }
}

void main() {
  test('stable and numeric preview ordering', () async {
    final page = [
      release('2.0.0'),
      release('2.1.0-rc.10'),
      release('2.1.0-rc.9'),
    ];
    Future<RowData> check(String version, bool previews) =>
        checkWindowsUpdates(Releases([page]), version, previews);
    expect(await check('2.0.0-rc.11', false), {
      'status': 'available',
      'latest': '2.0.0',
    });
    expect((await check('2.0.0', true))['latest'], '2.1.0-rc.10');
    expect((await check('2.1.0', true))['status'], 'current');
    expect((await check('2.0.0', false))['status'], 'current');
  });
  test('exclude drafts, malformed versions, wrong channel, partial assets and foreign tags', () async {
    final partial = release('3.0.0');
    partial['assets'][0]['size'] = 0;
    final normal = release('2.0.0');
    final client = Releases([
      [
        partial,
        {...normal, 'draft': true},
        {...normal, 'tag_name': 'v3.0.0'},
        {...normal, 'assets': []},
        release('2.0.0/../../evil'),
        release('2.0.0-rc.09'),
        {...normal, 'prerelease': true},
      ],
    ]);
    expect(await checkWindowsUpdates(client, '1.0.0', true), {
      'status': 'empty',
    });
  });
  test('incomplete pagination never advertises an older build', () async {
    final page = List.filled(100, release('2.0.0'));
    expect(
      (await checkWindowsUpdates(
        Releases([
          page,
          [release('2.1.0')],
        ]),
        '1.0.0',
        false,
      ))['latest'],
      '2.1.0',
    );
    for (final pages in [
      [page, const ProviderProblem('limited')],
      List.filled(10, page, growable: true),
    ]) {
      await expectLater(
        checkWindowsUpdates(Releases(pages), '1.0.0', true),
        throwsA(isA<ProviderProblem>()),
      );
    }
  });
  // tests/test_desktop_updates.py checks the desktop transport itself.
  test(
    'desktop updates require an authenticated administrator on every request',
    () async {
      final state = Directory.systemTemp.createTempSync('update permissions ');
      addTearDown(() => state.delete(recursive: true));
      final app = await Dashboard.open(
        Directory('../..'),
        state,
        desktopMode: true,
      );
      addTearDown(app.close);
      final desktop = DesktopSession(app);
      Future<RowData> send(
        String path,
        RowData data, {
        int status = 200,
      }) async {
        final result = await desktop.dispatch(
          jsonEncode({'path': path, 'body': jsonEncode(data)}),
        );
        expect(result['status'], status, reason: path);
        return result['body'];
      }

      const password = 'local disposable test profile';
      const version = {'action': 'version'};
      await send('updates', {}, status: 401);
      await send('setup', {'name': 'admin', 'password': password});
      final installed = await send('updates', version);
      expect(
        installed['installed'],
        installedWindowsVersion(Directory('../..')),
      );
      await send('account', {
        'action': 'create',
        'name': 'tester',
        'password': password,
        'enabled': true,
        'role': 'viewer',
        'projects': ['demoexpenses'],
      });
      await send('login', {'name': 'tester', 'password': password});
      final viewerCookie = desktop.cookie;
      expect(viewerCookie, isNotNull);
      for (final action in ['version', 'status', 'check']) {
        final response = await send('updates', {'action': action}, status: 403);
        expect(response, isNot(contains('installed')));
        expect(response, isNot(contains('latest')));
        expect(app.updates.running, isNull);
      }
      expect(
        (await send('account', {'action': 'logout'}))['signedOut'],
        isTrue,
      );
      await send('updates', version, status: 401);
      desktop.cookie = viewerCookie;
      await send('updates', version, status: 401);
    },
  );
  test('version is local, remote result is scoped, jobs defer checks and roles are revalidated', () async {
    final state = Directory.systemTemp.createTempSync('desktop update ');
    addTearDown(() => state.delete(recursive: true));
    final app = await Dashboard.open(
      Directory('../..'),
      state,
      desktopMode: true,
    );
    addTearDown(app.close);
    final pending = Completer<List>();
    final client = Releases([pending.future]);
    var opens = 0;
    final updates = DesktopUpdates(
      app,
      client: () {
        opens++;
        return opens == 1
            ? client
            : Releases([
                [release('99.0.0')],
              ]);
      },
    );
    Future<RowData> call(String action, {int sid = 1, String role = 'admin'}) =>
        updates.handle({
          'action': action,
          'previews': true,
        }, () async => {'sid': sid, 'role': role});
    expect(
      (await call('version'))['installed'],
      installedWindowsVersion(Directory('../..')),
    );
    const owner = {'sid': 1, 'role': 'admin'};
    for (final changed in [
      {'sid': 2, 'role': 'admin'},
      {'sid': 1, 'role': 'viewer'},
    ]) {
      var reads = 0;
      await expectLater(
        updates.handle({
          'action': 'check',
          'previews': true,
        }, () async => reads++ == 0 ? owner : changed),
        throwsA(isA<Denied>()),
      );
      expect(reads, 2);
      expect(updates.running, isNull);
    }
    expect(opens, 0);
    await expectLater(call('version', role: 'viewer'), throwsA(isA<Denied>()));
    expect((await call('check'))['status'], 'checking');
    expect((await call('status', sid: 2))['status'], 'busy');
    pending.completeError(const ProviderProblem('network'));
    await updates.running;
    expect((await call('status'))['status'], 'network');
    expect((await call('status', sid: 2))['status'], 'idle');
    await app.db.customStatement(
      'INSERT INTO operations(project,kind,id,body) VALUES(?,?,?,?)',
      ['softwarefactory', 'run', 'job', '{"state":"running"}'],
    );
    Future<void> jobState(String value) => app.db.customStatement(
      "UPDATE operations SET body=? WHERE kind='run' AND id='job'",
      ['{"state":"$value"}'],
    );
    for (final value in ['running', 'cancelling']) {
      await jobState(value);
      for (final action in ['check', 'status']) {
        expect((await call(action))['status'], 'deferred');
      }
    }
    expect(opens, 1);
    await jobState('passed');
    expect((await call('check'))['status'], 'checking');
    await updates.running;
    expect((await call('status'))['status'], 'available');
    expect(opens, 2);
  });
}
