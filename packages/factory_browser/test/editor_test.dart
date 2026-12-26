import 'package:factory_browser/editor.dart';
import 'package:test/test.dart';

void main() {
  test('restore only if Flutter resets the controlled field', () async {
    final writes = <String>[];
    final reads = ['input', '', 'input', 'input', 'input'];
    await fillEditor(
      'input',
      (v) async => writes.add(v),
      () async => reads.removeAt(0),
      interval: Duration.zero,
    );
    expect(reads, isEmpty);
    expect(writes, ['input', 'input']);
  });

  for (final (label, response, count) in [
    ('stable', 'private', 1),
    ('continually cleared', '', 3),
    ('different value', 'other', 1),
  ]) {
    test('bounded writes for $label without credential output', () async {
      var writes = 0;
      final task = fillEditor(
        'private',
        (v) async {
          writes++;
        },
        () async => response,
        interval: Duration.zero,
      );
      if (label == 'stable') {
        await task;
      } else {
        await expectLater(
          task,
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'safe description',
              isNot(anyOf(contains('private'), contains('other'))),
            ),
          ),
        );
      }
      expect(writes, count);
    });
  }

  for (final pending in [0, 1, 4, 10, 11]) {
    test('wait for mobile controls after $pending unapplied frames', () async {
      var scrolls = 0;
      final task = revealFlutterControl(
        () async => scrolls >= pending,
        () async {
          scrolls++;
        },
        interval: Duration.zero,
      );
      if (pending <= 10) {
        await task;
        expect(scrolls, pending);
      } else {
        await expectLater(task, throwsStateError);
        expect(scrolls, 10);
      }
    });
  }
}
