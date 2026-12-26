import 'dart:convert';

/// Reject duplicate object members, including spellings hidden by escapes.
/// Dart's decoder normally keeps only the last value. Scan the member names
/// before decoding and leave all grammar validation to the standard decoder.
dynamic decodeUniqueJson(String text, {int maxDepth = 512}) {
  final stack = <Set<String>?>[];
  int code(int i) => text.codeUnitAt(i);
  for (var i = 0; i < text.length; i++) {
    final c = code(i);
    if (c == 123 || c == 91) {
      if (stack.length >= maxDepth)
        throw const FormatException('Too many nestings.');
      stack.add(c == 123 ? <String>{} : null);
    } else if (c == 125 || c == 93) {
      if (stack.isEmpty || (stack.removeLast() == null) != (c == 93))
        throw const FormatException('Unbalanced JSON.');
    } else if (c == 34) {
      final start = i;
      for (i++; i < text.length; i++) {
        if (code(i) == 92) {
          i++;
          continue;
        }
        if (code(i) == 34) break;
      }
      if (i >= text.length)
        throw const FormatException('Unterminated JSON string.');
      if (stack.isEmpty || stack.last == null) continue;
      var j = i + 1;
      while (j < text.length && const [9, 10, 13, 32].contains(code(j))) {
        j++;
      }
      if (j < text.length && code(j) == 58) {
        final key = jsonDecode(text.substring(start, i + 1)) as String;
        if (!stack.last!.add(key))
          throw const FormatException('Double JSON key.');
      }
    }
  }
  return jsonDecode(
    text,
    reviver: (key, value) {
      if (value is num && !value.isFinite)
        throw const FormatException('Finite number required.');
      return value;
    },
  );
}
