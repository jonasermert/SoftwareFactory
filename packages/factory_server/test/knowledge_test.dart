import 'dart:convert';
import 'dart:io';

import 'package:factory_server/knowledge.dart';
import 'package:test/test.dart';

void main() {
  const keys = {'softwarefactory', 'demobutton', 'demoexpenses'};
  final knowledge = Knowledge(Directory('../..'), keys);
  test('verified notes render the existing skill exactly', () {
    expect(knowledge.notes().where((n) => n['status'] == 'stale'), isEmpty);
    expect(
      knowledge.render(),
      File('../../factory/skills/project-knowledge/SKILL.md')
          .readAsStringSync()
          .replaceAll('\r\n', '\n'),
    );
  });
  test('verified project and global FTS5 sources respect query limits', () {
    expect(knowledge.retrieve('Ledger', 'demoexpenses').first['id'], 'ledger');
    expect(knowledge.retrieve('Ledger', 'demobutton'), isEmpty);
    expect(knowledge.retrieve('Push', 'demobutton').first['id'], 'origin');
    expect(
      knowledge.retrieve(
        'Coverage " OR Reparatur',
        'softwarefactory',
        limit: 1,
      ),
      hasLength(1),
    );
    for (final term in ['', '*/'])
      expect(
        () => knowledge.retrieve(term, 'softwarefactory'),
        throwsFormatException,
      );
    expect(
      () => knowledge.retrieve('any', 'softwarefactory', limit: 21),
      throwsFormatException,
    );
  });
  test(
    'stale, retired, draft and external content never become trusted context',
    () {
      final root = Directory.systemTemp.createTempSync('notes-');
      addTearDown(() => root.delete(recursive: true));
      final notes = Directory('${root.path}/knowledge')..createSync();
      final instance = Knowledge(root, keys);
      final first = knowledge.notes().first;
      final path = File('${notes.path}/${first["id"]}.yaml');
      void write(Note value) => path.writeAsStringSync(jsonEncode(value));
      write(first);
      expect(instance.notes().single['status'], 'stale');
      expect(instance.render(), isNot(contains(first['title'])));
      final source = File('${root.path}/${first["source"]}')
        ..parent.createSync(recursive: true);
      File('../../${first["source"]}').copySync(source.path);
      expect(instance.notes().single['status'], 'verified');
      for (final status in ['draft', 'retired']) {
        write({...first, 'status': status});
        expect(instance.render(), isNot(contains(first['title'])));
      }
      write({...first, 'source': '../outside'});
      expect(() => instance.notes().toList(), throwsFormatException);
    },
  );
}
