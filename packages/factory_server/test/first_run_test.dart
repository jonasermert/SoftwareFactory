import 'dart:convert';
import 'dart:io';

import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  final root = Directory('../..');
  late Directory temp, target;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('training ');
    target = Directory('${temp.path}/board');
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('fresh private board, first sign-in and no overwrite', () async {
    await seedTrainingBoard(root, target);
    await expectLater(seedTrainingBoard(root, target), throwsA(isA<Denied>()));
    final app = await Dashboard.open(root, target, desktopMode: true);
    addTearDown(app.close);
    final client = DesktopSession(app);
    Future<RowData> call(String path, [String body = '']) =>
        client.dispatch(jsonEncode({'path': path, 'body': body}));
    expect((await call('snapshot'))['body'], {
      'error': 'setup',
      'localTools': true,
    });
    expect(
      (await call(
        'setup',
        jsonEncode({'name': 'admin', 'password': 'only-a-test-fixture'}),
      ))['status'],
      200,
    );
    final snapshot = (await call('snapshot'))['body'];
    expect(snapshot['firstRun'], 'order');
    expect(snapshot['tasks'], hasLength(2));
    expect(snapshot['tasks'].map((t) => t['project']).toSet(), {
      'softwarefactory',
    });
    expect(
      (await DesktopSession(app)
          .dispatch(jsonEncode({'path': 'snapshot', 'body': ''})))['status'],
      401,
    );
    expect((await call('../outside'))['status'], 400);
    expect((await call('snapshot', 'x' * 65537))['status'], 400);
  });
  test(
    'unknown project leaves no folder and explicit selection survives restart',
    () async {
      await expectLater(
        seedTrainingBoard(root, target, project: 'not-a-project'),
        throwsA(isA<Denied>()),
      );
      expect(target.existsSync(), isFalse);
      final sample = await Dashboard.open(
        root,
        Directory('${temp.path}/sample'),
      );
      final key = sample.board.projects.entries
          .firstWhere(
            (e) =>
                e.value['type'] == 'flutter-app' &&
                e.value['available'] != false,
          )
          .key;
      await sample.close();
      await seedTrainingBoard(root, target, project: key);
      final app = await Dashboard.open(root, target);
      addTearDown(app.close);
      expect(() => DesktopSession(app), throwsA(isA<Denied>()));
      expect(await app.access.empty, isTrue);
      final tasks = await app.db.rows('SELECT project, details FROM tasks');
      expect(tasks, hasLength(2));
      for (final task in tasks) {
        expect(task['project'], key);
        expect(jsonDecode(task['details'])['labels'], ['demo']);
      }
    },
  );
  test(
    'desktop backup, intervening edit, restore and re-authentication',
    () async {
      final result = await desktopRehearsal(root, target);
      expect(result, containsPair('restored', 2));
      expect(result, containsPair('fresh', true));
      expect(result, containsPair('sessionInvalidated', true));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test('durable lease expiry preserves busy node slot exactly once', () async {
    expect(await runnerRehearsal(root), {
      'leased': 'waiting',
      'remote': 'interrupted',
    });
  });
}
