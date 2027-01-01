part of '../../factory_reports.dart';

String featureIdentifier(String term) {
  final words = term.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m[1]}_${m[2]}',
  );
  final folded = _caseFold(words)
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue');
  final key = unicode
      .nfkd(folded)
      .replaceAll(RegExp(r'[^\x00-\x7f]'), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (!RegExp(r'^[a-z][a-z0-9_]{0,59}$').hasMatch(key))
    throw const FormatException('Feature identifier');
  return key;
}

Map<String, String> featureFiles(
  String package,
  String term, [
  String profile = 'feature',
]) {
  if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(package) ||
      !['module', 'feature'].contains(profile))
    throw const FormatException('Package or profile');
  final key = featureIdentifier(term);
  final cls = key
      .split('_')
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join();
  final obj = cls[0].toLowerCase() + cls.substring(1);
  final module = '${profile}s/$key';
  final root = 'package:$package/$module';
  return {
    'lib/$module/repository.dart':
        """sealed class ${cls}Result {
  const ${cls}Result();
}

final class ${cls}Data extends ${cls}Result {
  const ${cls}Data(this.items);
  final List<String> items;
}

final class ${cls}Failure extends ${cls}Result {
  const ${cls}Failure(this.message);
  final String message;
}

abstract interface class ${cls}Repository {
  Future<${cls}Result> load();
}

final class Memory${cls}Repository implements ${cls}Repository {
  const Memory${cls}Repository({this.items = const [], this.fail = false});
  final List<String> items;
  final bool fail;

  @override
  Future<${cls}Result> load() async => fail
      ? const ${cls}Failure('load_failed')
      : ${cls}Data(List<String>.unmodifiable(items));
}
""",
    'lib/$module/page.dart':
        """import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'repository.dart';

final ${obj}RepositoryProvider = Provider<${cls}Repository>(
  (ref) => const Memory${cls}Repository(),
);

final ${obj}Provider = FutureProvider.autoDispose<List<String>>((ref) async {
  final result = await ref.watch(${obj}RepositoryProvider).load();
  return switch (result) {
    ${cls}Data(:final items) => items,
    ${cls}Failure(:final message) => throw StateError(message),
  };
});

class ${cls}Page extends ConsumerWidget {
  const ${cls}Page({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: ref.watch(${obj}Provider).when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: FilledButton(
            onPressed: () => ref.invalidate(${obj}Provider),
            child: const Icon(Icons.refresh),
          ),
        ),
        data: (items) => ListView(
          children: [for (final item in items) ListTile(title: Text(item))],
        ),
      ),
    );
  }
}
""",
    'test/$module/page_test.dart':
        """import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '$root/page.dart';
import '$root/repository.dart';

void main() {
  for (final fail in [false, true]) {
    testWidgets('${cls} load failure = \$fail', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ${obj}RepositoryProvider.overrideWithValue(
            Memory${cls}Repository(items: const ['fixture'], fail: fail),
          ),
        ],
        child: const MaterialApp(home: ${cls}Page()),
      ));
      await tester.pumpAndSettle();
      expect(fail ? find.byIcon(Icons.refresh) : find.text('fixture'), findsOneWidget);
    });
  }
}
""",
    'factory/proposals/$key/route.txt':
        """import '$root/page.dart';

GoRoute(path: '/${key.replaceAll('_', '-')}', builder: (_, __) => const ${cls}Page()),
""",
    'factory/proposals/$key/keys.json':
        """[
  "${obj}Title",
  "${obj}Retry",
  "${obj}LoadError"
]
""",
  };
}
