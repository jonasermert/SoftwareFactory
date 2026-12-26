# Riverpod search sample

Run `flutter pub get` and `flutter test` in `examples/riverpod_search`. Tests use controlled responses and the widget tester’s virtual clock. They require no server or account.

## What to verify

1. Hold an old search open and finish the new one first. The late result must never replace it. A failure can be retried without retaining the error. A write to the in-memory store is read again after invalidation.
2. Run the timer to 1,999 ms, then advance one millisecond. Leaving the results page cancels pending work while the provider owner is still mounted. The test checks the provider no longer exists. A separate lifecycle test counts cancellations across three containers, both on last unsubscribe and disposal.
3. Search the same term with two accounts and two independently overridden sources. Switching accounts clears the field before fetching. Flutter restoration rehydrates the term for its account and reads fresh data. No provider response is serialized.

The restoration probe uses the Flutter test binding. It does not terminate a physical device process. Web and Windows share the widget and use the same test expectations.
