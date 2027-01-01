part of '../../factory_server.dart';

// The catalog uses the real CLI feature generator. These additional files
// belong to the factory and pass through the same review as generator output.
const _notesCommand = 'generate feature notes_contract';
const _notesFiles = {
  'lib/notes_contract/source.dart': r'''import 'dart:convert';

abstract interface class NotesSource {
  Future<String?> title(int id);
}

class FakeNotes implements NotesSource {
  const FakeNotes(this.entries);
  final Map<int, String> entries;

  @override
  Future<String?> title(int id) async => entries[id];
}

class JsonNotes implements NotesSource {
  JsonNotes(String json) : entries = jsonDecode(json) as Map<String, dynamic>;
  final Map<String, dynamic> entries;

  @override
  Future<String?> title(int id) async => entries[id.toString()] as String?;
}
''',
  'test/notes_contract/source_test.dart': r'''import 'package:test/test.dart';

import '../../lib/notes_contract/source.dart';

void main() {
  for (final source in <NotesSource>[
    const FakeNotes({1: 'Grün', 2: ''}),
    JsonNotes('{"1":"Grün","2":""}'),
  ]) {
    group(source.runtimeType.toString(), () {
      test('returns an existing title unchanged', () async {
        expect(await source.title(1), 'Grün');
      });
      test('distinguishes empty from absent', () async {
        expect(await source.title(2), '');
        expect(await source.title(3), isNull);
      });
    });
  }
}
''',
};
