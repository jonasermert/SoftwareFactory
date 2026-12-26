# Testing a single condition

Use a trusted Git checkout with a prepared stable Flutter SDK and local dependencies.

```sh
dart run packages/factory_cli/bin/factory.dart mutation-check ../app lib/rules.dart 12 27 --sdk /opt/flutter
```

Choose one to twenty distinct lines, each with a single condition such as `if (amount > 0) {`. The command runs the original commit first and requires a passing baseline. Each subsequent clone contains exactly one changed comparison. The source checkout stays untouched.

A test failure with a nonzero exit is recorded as `killed`. A successful run yields `survived`, indicating a possible test gap. A missing completion event, no visible tests or inconsistent exit status yields `unknown`. The command exits 1 if any result differs from `killed` and 2 for invalid inputs or an unusable baseline. Use phase 309 to compare the line numbers with the confirmed failures.
