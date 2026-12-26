import 'package:factory_core/factory_core.dart';
import 'package:test/test.dart';

void main() {
  test('nested field identity respects JSON escapes and object boundaries', () {
    for (final input in [
      r'{"a":1,"\u0061":2}',
      r'{"m":[{"n":1, "n" :2}]}',
      r'{"a" : "a","a":false}',
      r'["a\\"]]',
      r'{"n":1e9999}',
      r'{"z":"a\"}',
    ]) {
      expect(
        () => decodeUniqueJson(input),
        throwsFormatException,
        reason: input,
      );
    }
    expect(
      decodeUniqueJson(r'[{"key":"{} \"key\": 1"},{"key":true}]')[1]['key'],
      true,
    );
    expect(() => decodeUniqueJson('[{}]', maxDepth: 1), throwsFormatException);
  });
}
