import 'package:factory_quality/factory_quality.dart';
import 'package:test/test.dart';

void main() {
  test('lint replacements require the exact rule, offset and source token', () {
    for (final e in const {
      'unnecessary_new': 'new ',
      'unnecessary_const': 'const ',
      'unnecessary_this': 'this.',
      'unnecessary_non_null_assertion': '!',
    }.entries) {
      expect(lintReplacement('info • ${e.key}  ', '😀${e.value}x', 1), '😀x');
      expect(lintReplacement(e.key, 'x${e.value}', 0), isNull);
      expect(lintReplacement('unrecognized', '${e.value}x', 0), isNull);
    }
    expect(lintReplacement("expected_token ';'", 'x()', 3), 'x();');
    expect(lintReplacement("expected_token ';'", 'x()', 1), isNull);
  });
  test('align repeated lines and separate unrelated context blocks', () {
    const old = [
      'start',
      'old',
      'repeat',
      'repeat',
      'A',
      'B',
      'C',
      'D',
      'E',
      'F',
      'G',
      'old 2',
    ];
    final current = old.toList()
      ..[1] = 'new'
      ..[11] = 'new 2';
    final result = reviewLines(old, current, 'ab123456789', 11);
    expect(result.previous, 'old 2');
    expect(result.changes, """--- Commit ab123456
+++ Checkout
@@ -1,5 +1,5 @@
 start
-old
+new
 repeat
 repeat
 A
@@ -9,4 +9,4 @@
 E
 F
 G
-old 2
+new 2""");
    expect(
      reviewLines(old, [...current, 'extra'], 'ab123456789', 11).previous,
      isNull,
    );
    expect(reviewLines(old, old, 'ab123456789', 0).changes, isEmpty);
  });
  test('compare additions and cap Unicode output', () {
    expect(
      reviewLines([], ['added'], '01234567', 0).changes,
      contains('@@ -0,0 +1 @@\n+added'),
    );
    final output = reviewLines([], ['😀' * 13000], '01234567', 0);
    expect(output.previous, isNull);
    expect(
      output.changes.split('\n… Comparison reduced').first.runes,
      hasLength(12000),
    );
  });
}
