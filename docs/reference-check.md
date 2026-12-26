# Compare reports before review

From the repository root, verify that the reference plan is complete before collecting results. When the reports are available, compare a local copy.

```sh
dart run packages/factory_cli/bin/factory.dart reference plan
dart run packages/factory_cli/bin/factory.dart reference check combined.json
```

Use a JSON object with the following fields.

- `hosts` contains the two reports from `factory reference capture`. Use the same approved revisions and SDKs on both hosts.
- `setup` contains the diagnostic exports from the web server and Windows.
- `terminal` contains structured results for the same command under `cli`, `web` and `windows`. Include project, arguments, effect, code, schema and hint. Exclude raw terminal output.
- `builds` contains the two build entries from `factory toolchain`.

For the comparison, exit 0 means no inconsistency was detected. Exit 1 reports outstanding checks and exit 2 indicates invalid input. Record the actual observations and deviations under **Acceptance → Reference projects 501–540**. The comparison cannot verify who supplied the data or authorize a release.
