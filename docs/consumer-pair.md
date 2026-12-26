# Compare a consumer against a local package

Export the consumer plan from phase 83. Use trusted Git checkouts of the app and package and prepare the offline dependency cache. Run from the factory root.

```sh
dart run packages/factory_cli/bin/factory.dart consumer-trial plan.json ../app ../shared --trusted
```

The command creates separate Git copies for the baseline and candidate. Only the candidate uses a temporary path dependency on the local package. Both runs use the same test selection.

The default plan runs the full suite. For a focused local comparison, set `widgetTests` to a list of relative test paths under `test/`. A focused comparison has its own plan hash. Keep it separate from the full dashboard run.
