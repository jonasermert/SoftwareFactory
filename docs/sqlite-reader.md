# Check older SQLite readers

Use an approved, closed SQLite sample without a WAL or rollback journal. The database must fit in memory. Put the approved SHA-256 in the plan and run `dart run packages/factory_cli/bin/factory.dart sqlite-reader sample.db plan.json` from the factory root.

```json
{"sha256":"HASH","start":1,"target":2,"reader":{"notes":["title"]},"steps":[{"from":1,"to":2,"action":"rename","table":"notes","column":"title","new":"label"}]}
```

The Old Reader Expects Title. In the sample this column is missing after renaming. For add additional type, for index specify the index name in index. The output does not contain line content. Complex drift migrations and opening with an earlier app version are required separately.

The probe validates identifier syntax and accepts only consecutive add, rename and index steps. It checks database integrity and foreign keys after each step. An incompatible reader exits 1. Invalid input, a changed source or an invalid plan exits 2.
