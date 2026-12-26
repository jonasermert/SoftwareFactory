import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('README navigation uses tasks and local links resolve', () {
    final text = File('README.md').readAsStringSync();
    expect(
      RegExp(r'\bphases?\b', caseSensitive: false).hasMatch(text),
      isFalse,
    );
    expect(text, contains('## Quick start'));
    expect(text, contains('## Checkout quality checks'));
    for (final match in RegExp(r'\]\(([^)]+)\)').allMatches(text)) {
      final link = match[1]!;
      if (link.contains('://') || link.startsWith('#')) continue;
      final target = link.split('#').first;
      expect(
        FileSystemEntity.typeSync(target),
        isNot(FileSystemEntityType.notFound),
        reason: link,
      );
    }
  });
}
