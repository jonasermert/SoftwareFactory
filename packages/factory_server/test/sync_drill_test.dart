import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  test('lost receipt, profile restore and conflicting client match the offline fixture', () async {
    expect(await syncDrill(), {
      'first': 'interrupted',
      'integrity': 'ok',
      'replay': 'applied',
      'second': 'conflict',
      'revision': 1,
      'receipts': 1,
      'pending': 1,
    });
  });
  test(
    'token replay, changed payload, restart and independent clients',
    () async {
      final exercise = SyncExercise();
      addTearDown(exercise.close);
      await exercise.start();
      exercise
        ..enqueue('first', 'same', 0, 'München')
        ..enqueue('first', 'same', 0, 'München')
        ..enqueue('second', 'same', 0, 'changed');
      expect(await exercise.flush('first'), 'applied');
      await exercise.stop();
      await exercise.start();
      expect(await exercise.flush('first'), 'applied');
      expect(await exercise.flush('first'), 'empty');
      expect(await exercise.flush('second'), 'key_reuse');
      expect(exercise.pending('second'), 1);
      expect(exercise.revision, 1);
      expect(exercise.receipts, 1);
    },
  );
  test(
    'concurrent writers commit one revision and preserve one pending operation',
    () async {
      final exercise = SyncExercise();
      addTearDown(exercise.close);
      await exercise.start();
      exercise
        ..enqueue('first', 'a', 0, 'A')
        ..enqueue('second', 'b', 0, 'B');
      final statuses = await Future.wait([
        exercise.flush('first'),
        exercise.flush('second'),
      ]);
      expect(statuses, unorderedEquals(['applied', 'conflict']));
      expect(exercise.pending('first') + exercise.pending('second'), 1);
      expect(exercise.receipts, 1);
      expect(exercise.revision, 1);
    },
  );
  test(
    'bounded loopback fixture refuses excessive input without acknowledging',
    () async {
      final exercise = SyncExercise();
      addTearDown(exercise.close);
      await exercise.start();
      exercise.enqueue('first', 'one', 0, 'ä' * 3000);
      await expectLater(exercise.flush('first'), throwsA(isA<Denied>()));
      expect(exercise.pending('first'), 1);
      expect(exercise.receipts, 0);
    },
  );
}
