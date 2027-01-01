# Opening of the error position

The JSON comparison from `factory analyzer-diff` Save outside of the checked, clean git checkout.

```sh
dart run packages/factory_cli/bin/factory.dart open-diagnostic ../my_app ../diagnostics.json
dart run packages/factory_cli/bin/factory.dart open-diagnostic ../my_app ../diagnostics.json --editor cursor
```

The first call shows file, row and UTF-16-Column. The second opens the position in cursor. For VS Code use the value code. After a commit change, recreate the report.
