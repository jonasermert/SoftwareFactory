# Checking local changes

Start in a terminal in the factory checkout with a local Flutter repository.

```sh
dart run packages/factory_cli/bin/factory.dart dev-cycle ../notes --debounce-ms 400
```

The first data set marks the starting position. Save a dart file in a second window. After the rest period, the next dataset shows the changed files, the affected packages and the accessible tests. The program reads the checkout including new dart files. It does not start in this mode either Flutter or tests. End with Ctrl+C.

## Perform tests

For a trusted checkout with already resolved dependencies and prepared SDK, specify the absolute Flutter SDK path.

```sh
dart run packages/factory_cli/bin/factory.dart dev-cycle ../notes --run /opt/flutter
```

The local process starts the analysis and selected tests via the Flutter Tools snapshot. The execution has the rights of the calling user. Applying the command only to trusted projects. The tool output appears directly in the terminal. A result with state stale is discarded and rescheduled after the next rest period.

## Boundaries

The detection reads all relevant files at intervals of at least 250 ms. The time feedbackMs starts with the first detected change and ends at the issuance of the plan. It does not include a Flutter runtime. Another branch, commit or package configuration changes triggers a full selection. For deleted files, the old import edges are included. The detection of simple import, export and part directives does not replace analyzer resolution. Conditional imports, dynamic resources and hidden directories may be missing. Continue to run the full suite before releases.
