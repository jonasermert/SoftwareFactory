import 'dart:convert';

/// A page can replace the focused input's initial editing state after focus.
/// Let that initial value settle first, then wait for a stable value before
/// navigating to the next field. Only write again when the page cleared the
/// field or put its initial value back. Never submit the form or include credentials in failures.
Future<void> fillEditor(
  String value,
  Future<void> Function(String) fill,
  Future<String> Function() read, {
  Duration interval = const Duration(milliseconds: 60),
}) async {
  if (value.isEmpty) throw ArgumentError('Expected non-empty input');
  var initial = await read();
  for (var same = 0, reads = 0; same < 2 && reads < 20; reads++) {
    await Future<void>.delayed(interval);
    final next = await read();
    same = next == initial ? same + 1 : 0;
    initial = next;
  }
  for (var attempt = 0; attempt < 3; attempt++) {
    await fill(value);
    var stable = 0;
    while (stable < 3) {
      await Future<void>.delayed(interval);
      final actual = await read();
      if (actual != value && (actual.isEmpty || actual == initial)) break;
      if (actual != value) {
        throw StateError('Unexpected editor content');
      }
      stable++;
    }
    if (stable == 3) return;
  }
  throw StateError('Editor did not retain input');
}

/// A popup can absorb the first wheel event while closing. Wait
/// for the next frame after each small scroll. Never retry a tap
/// or repeat a mutation when a control is missing.
Future<void> revealControl(
  Future<bool> Function() visible,
  Future<void> Function() scroll, {
  Duration interval = const Duration(milliseconds: 250),
}) async {
  for (var attempt = 0; attempt <= 10; attempt++) {
    if (await visible()) return;
    if (attempt == 10) break;
    await scroll();
    await Future<void>.delayed(interval);
  }
  throw StateError('Control stayed outside the visible board');
}

/// Selects the dropdown that currently shows [option].
String dropdown(String option) =>
    'select:has(option:checked:text-is(${jsonEncode(option)}))';
