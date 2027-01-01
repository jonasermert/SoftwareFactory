import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../../examples/variant_profile/windows_profile.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('variant check ');
    addTearDown(() => root.deleteSync(recursive: true));
  });
  Directory open(String name, {String role = 'demo', String? id}) =>
      openVariantProfile(
        root,
        role: role,
        id: id ?? 'org.notes.$role',
        product: 'Notes$role',
        name: name,
      );

  test(
    'two profiles survive restarts and reject a reassigned directory or id',
    () {
      final live = open('Notes', role: 'production');
      final file = File(p.join(live.path, 'saved.txt'))
        ..writeAsStringSync('live');
      final demo = open('NotesDemo');
      expect(File(p.join(demo.path, 'saved.txt')).existsSync(), isFalse);
      expect(open('NotesDemo').path, demo.path);
      expect(() => open('Notes'), throwsStateError);
      expect(() => open('Notes', id: 'org.notes.production'), throwsStateError);
      expect(() => open('NotesDemo', id: 'org.notes.alt'), throwsStateError);
      expect(open('Notes', role: 'production').path, live.path);
      expect(file.readAsStringSync(), 'live');
    },
  );
  test(
    'unmarked data, reserved devices and traversal fail without adoption',
    () {
      final original = Directory(p.join(root.path, 'Old'))..createSync();
      File(p.join(original.path, 'data')).writeAsStringSync('untouched');
      for (final name in [
        'Old',
        '../Notes',
        r'..\Notes',
        'Lpt9',
        'cOn',
        'aux',
        'Notes.',
        'Notes ',
        'C:other',
        '',
      ]) {
        expect(() => open(name), throwsStateError, reason: name);
      }
      expect(original.listSync().map((e) => p.basename(e.path)), ['data']);
    },
  );
  test(
    'reject directory and marker links',
    () {
      final live = open('Notes', role: 'production');
      Link(p.join(root.path, 'Alias')).createSync(live.path);
      expect(() => open('Alias', role: 'production'), throwsStateError);
      final demo = open('NotesDemo');
      final marker = File(p.join(demo.path, '.factory-variant'));
      final moved = marker.renameSync(p.join(root.path, 'elsewhere'));
      Link(marker.path).createSync(moved.path);
      expect(() => open('NotesDemo'), throwsStateError);
    },
    skip: Platform.isWindows
        ? 'Symbolic links need Developer Mode on Windows'
        : false,
  );
}
