import 'dart:async';

import 'package:factory_riverpod_search/search.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const first = (account: 'a', term: 'old');
const next = (account: 'a', term: 'new');
const other = (account: 'b', term: 'new');

class Controlled implements SearchSource {
  final requests = <Query, Completer<String>>{};
  final disposed = <Query>[];

  @override
  Future<String> fetch(
      Query query, void Function(VoidCallback) registerCancel) {
    final response = Completer<String>();
    requests[query] = response;
    registerCancel(() => disposed.add(query));
    return response.future;
  }
}

class Timed implements SearchSource {
  bool cancelled = false;

  @override
  Future<String> fetch(
      Query query, void Function(VoidCallback) registerCancel) {
    final response = Completer<String>();
    final timer =
        Timer(const Duration(seconds: 2), () => response.complete('ready'));
    registerCancel(() {
      cancelled = timer.isActive;
      timer.cancel();
    });
    return response.future;
  }
}

ProviderContainer scope(SearchSource source) =>
    ProviderContainer(overrides: [sourceProvider.overrideWithValue(source)]);

Widget view(ProviderContainer container, Query query) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Results(query: query)),
    );

// Keep the owner alive while its search page is removed. Unmounting the
// uncontrolled scope as well would detach its scheduler before disposal.
Future<void> leave(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: SizedBox.shrink()),
  ));
  await tester.pumpAndSettle();
  expect(container.exists(resultProvider(next)), isFalse);
}

class Store implements SearchSource {
  final values = <Query, String>{};
  final reads = <Query>[];
  @override
  Future<String> fetch(
      Query query, void Function(VoidCallback) registerCancel) async {
    reads.add(query);
    return values[query]!;
  }
}

void main() {
  testWidgets('a different account never inherits a private term',
      (tester) async {
    final source = Controlled();
    Widget app(String account) => ProviderScope(
        overrides: [sourceProvider.overrideWithValue(source)],
        child: MaterialApp(
            restorationScopeId: 'trial', home: SearchPage(account: account)));
    await tester.pumpWidget(app('a'));
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump();
    await tester.pumpWidget(app('b'));
    await tester.pumpAndSettle();
    expect(find.text('new'), findsNothing);
    expect(source.requests.containsKey(other), isFalse);
    expect(source.disposed, [next]);
  });
  testWidgets('restart restores only the term and fetches fresh account data',
      (tester) async {
    final source = Controlled();
    await tester.pumpWidget(ProviderScope(
        overrides: [sourceProvider.overrideWithValue(source)],
        child: const MaterialApp(
            restorationScopeId: 'trial', home: SearchPage(account: 'a'))));
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump();
    final pending = source.requests[next]!;
    pending.complete('old snapshot');
    await tester.pumpAndSettle();
    expect(find.text('old snapshot'), findsOneWidget);
    await tester.restartAndRestore();
    await tester.pump();
    expect(find.text('new'), findsOneWidget);
    expect(find.text('old snapshot'), findsNothing);
    expect(source.requests[next], isNot(same(pending)));
    source.requests[next]!.complete('fresh snapshot');
    await tester.pumpAndSettle();
    expect(find.text('fresh snapshot'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(source.disposed, [next, next]);
  });
  testWidgets('a failed search can retry without retaining the error',
      (tester) async {
    final source = Controlled();
    final container = scope(source);
    addTearDown(container.dispose);
    await tester.pumpWidget(view(container, next));
    source.requests[next]!.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Search failed'), findsOneWidget);
    await tester.tap(find.text('Refresh'));
    await tester.pump();
    expect(find.text('Search is ongoing'), findsOneWidget);
    source.requests[next]!.complete('back online');
    await tester.pumpAndSettle();
    expect(find.text('Search failed'), findsNothing);
    expect(find.text('back online'), findsOneWidget);
    await leave(tester, container);
    expect(source.disposed, [next, next]);
  });

  test('owned subscriptions are released once at the container boundary',
      () async {
    for (var i = 0; i < 3; i++) {
      final source = Controlled();
      final container = scope(source);
      final listener = container.listen(resultProvider(first), (old, value) {});
      expect(container.exists(resultProvider(first)), isTrue);
      expect(source.disposed, isEmpty);
      listener.close();
      await container.pump();
      expect(container.exists(resultProvider(first)), isFalse);
      expect(source.disposed, [first]);
      container.listen(resultProvider(other), (old, value) {});
      container.dispose();
      expect(source.disposed, [first, other]);
    }
  });

  testWidgets('a late result cannot replace the active query', (tester) async {
    final source = Controlled();
    final container = scope(source);
    addTearDown(container.dispose);
    await tester.pumpWidget(view(container, first));
    expect(find.text('Search is ongoing'), findsOneWidget);
    final old = source.requests[first]!;
    await tester.pumpWidget(view(container, next));
    await tester.pump();
    source.requests[next]!.complete('new value');
    await tester.pumpAndSettle();
    old.complete('obsolete');
    await tester.pumpAndSettle();
    expect(find.text('new value'), findsOneWidget);
    expect(find.text('obsolete'), findsNothing);
    expect(source.disposed, contains(first));
    await leave(tester, container);
    expect(source.disposed, contains(next));
  });

  testWidgets('an invalidation after a write reads the new value',
      (tester) async {
    final source = Store()..values[next] = 'before';
    final container = scope(source);
    addTearDown(container.dispose);
    await tester.pumpWidget(view(container, next));
    await tester.pumpAndSettle();
    expect(find.text('before'), findsOneWidget);
    source.values[next] = 'after';
    expect(source.reads, [next]);
    await tester.tap(find.text('Refresh'));
    await tester.pump();
    expect(source.reads, [next, next]);
    await tester.pumpAndSettle();
    expect(find.text('after'), findsOneWidget);
    expect(find.text('before'), findsNothing);
  });

  testWidgets('widget clock and route exit cancel pending work',
      (tester) async {
    final source = Timed();
    final container = scope(source);
    addTearDown(container.dispose);
    await tester.pumpWidget(view(container, first));
    await tester.pump(const Duration(milliseconds: 1999));
    expect(find.text('Search is ongoing'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('ready'), findsOneWidget);
    await tester.pumpWidget(view(container, next));
    await leave(tester, container);
    expect(source.cancelled, isTrue);
  });

  test('family keys and scope overrides remain independent', () async {
    final one = Controlled();
    final two = Controlled();
    final a = scope(one);
    final b = scope(two);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    final values = [
      a.read(resultProvider(next).future),
      a.read(resultProvider(other).future),
      b.read(resultProvider(next).future),
    ];
    one.requests[next]!.complete('A');
    one.requests[other]!.complete('B');
    two.requests[next]!.complete('other scope');
    expect(await Future.wait(values), ['A', 'B', 'other scope']);
  });
}
