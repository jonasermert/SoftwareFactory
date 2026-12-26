part of '../factory_quality.dart';

/// Only fix the token at the exact position reported by the analyzer.
String? lintReplacement(String title, String source, int column) {
  final chars = source.runes.toList();
  if (column < 0 || column > chars.length) return null;
  final left = String.fromCharCodes(chars.take(column));
  final right = source.substring(left.length);
  for (final entry in const {
    'unnecessary_new': 'new ',
    'unnecessary_const': 'const ',
    'unnecessary_non_null_assertion': '!',
    'unnecessary_this': 'this.',
  }.entries) {
    if (title.trimRight().endsWith(entry.key) &&
        right.startsWith(entry.value)) {
      return left + right.substring(entry.value.length);
    }
  }
  if (title.contains('expected_token') &&
      title.contains("';'") &&
      right.isEmpty)
    return '$source;';
  return null;
}

typedef _Span = (int, int, int, int);

/// Find ordered equal blocks, with the same tie breaks and suppression of
/// highly repetitive lines as the original review tool.
List<_Span> _matchingLines(List<String> a, List<String> b) {
  final positions = <String, List<int>>{};
  for (final (i, line) in b.indexed) {
    positions.putIfAbsent(line, () => []).add(i);
  }
  if (b.length >= 200)
    positions.removeWhere((_, list) => list.length > b.length ~/ 100 + 1);
  final stack = <_Span>[(0, a.length, 0, b.length)];
  final blocks = <_Span>[];
  while (stack.isNotEmpty) {
    final (alo, ahi, blo, bhi) = stack.removeLast();
    int x = alo, y = blo, len = 0;
    var last = <int, int>{};
    for (var i = alo; i < ahi; i++) {
      final current = <int, int>{};
      for (final j in positions[a[i]] ?? const <int>[]) {
        if (j < blo) continue;
        if (j >= bhi) break;
        final size = current[j] = (last[j - 1] ?? 0) + 1;
        if (size > len) {
          x = i - size + 1;
          y = j - size + 1;
          len = size;
        }
      }
      last = current;
    }
    while (x > alo && y > blo && a[x - 1] == b[y - 1]) {
      x--;
      y--;
      len++;
    }
    while (x + len < ahi && y + len < bhi && a[x + len] == b[y + len]) {
      len++;
    }
    if (len == 0) continue;
    blocks.add((x, x + len, y, y + len));
    if (alo < x && blo < y) stack.add((alo, x, blo, y));
    if (x + len < ahi && y + len < bhi) stack.add((x + len, ahi, y + len, bhi));
  }
  blocks.sort((a, b) => a.$1.compareTo(b.$1));
  return blocks..add((a.length, a.length, b.length, b.length));
}

String _range(int first, int end) {
  final count = end - first;
  if (count == 1) return '${first + 1}';
  return '${count == 0 ? first : first + 1},$count';
}

/// Produce three lines of unified context. A prior line may be proposed
/// only when both sides of the containing edit have the same line count.
({String changes, String? previous}) reviewLines(
  List<String> before,
  List<String> after,
  String commit,
  int line,
) {
  if (before.length > 4000 || after.length > 4000 || commit.length < 8)
    throw const FormatException('Unsupported comparison');
  var x = 0, y = 0;
  final changes = <_Span>[];
  String? previous;
  for (final (a, b, c, d) in _matchingLines(before, after)) {
    if (a != x || c != y) {
      changes.add((x, a, y, c));
      if (a - x == c - y &&
          y <= line &&
          line < c &&
          before[x + line - y].runes.length <= 1200) {
        previous = before[x + line - y];
      }
    }
    x = b;
    y = d;
  }
  final output = <String>[];
  if (changes.isNotEmpty)
    output.addAll(['--- Commit ${commit.substring(0, 8)}', '+++ Checkout']);
  var i = 0;
  while (i < changes.length) {
    final start = i;
    while (i + 1 < changes.length && changes[i + 1].$1 - changes[i].$2 <= 6) {
      i++;
    }
    final (a, _, c, _) = changes[start];
    final (_, b, _, d) = changes[i];
    final left = min(3, a), right = min(3, before.length - b);
    output.add(
      '@@ -${_range(a - left, b + right)} +${_range(c - left, d + right)} @@',
    );
    var cursor = a - left;
    for (var j = start; j <= i; j++) {
      final (u, v, w, z) = changes[j];
      for (; cursor < u; cursor++) {
        output.add(' ${before[cursor]}');
      }
      for (; cursor < v; cursor++) {
        output.add('-${before[cursor]}');
      }
      for (var k = w; k < z; k++) {
        output.add('+${after[k]}');
      }
    }
    for (; cursor < b + right; cursor++) {
      output.add(' ${before[cursor]}');
    }
    i++;
  }
  final text = output.join('\n');
  return (
    previous: previous,
    changes: text.runes.length > 12000
        ? '${String.fromCharCodes(text.runes.take(12000))}\n… Comparison reduced'
        : text,
  );
}
