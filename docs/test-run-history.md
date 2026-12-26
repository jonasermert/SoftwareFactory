# Course of complete runs

With `dart run packages/factory_cli/bin/factory.dart test-run-history history.db record.json --minimum 3` Include a cleaned report in your own local database. Under tests, specify the stable test identifiers and under coverage, specify the relative source files reached in each case.

```json
{"project":"app","commit":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","sdk":"3.9.0","platform":"web","fixture":"sample","run":"attempt-1","full":true,"tests":{"login":"passed"},"coverage":{"login":["lib/login.dart"]}}
```

The order of import is the chronological order. An identifier may only be used once per project. Identical repetitions are ineffective. Confirmed are successive complete successful runs at the same stand with existing cover. The evaluation alone does not prove any technical error correction.

Dart reads and appends the existing SQLite `samples` table. Use a dedicated test file in a trusted directory. Each SDK, platform and fixture combination has a separate streak. Partial runs, missing coverage, missing tests and non-passing results break a streak. Coverage in the query response comes from the most recent full run in that environment.
