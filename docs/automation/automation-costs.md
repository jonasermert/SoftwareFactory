# Cost and quality of automation · 941–950

From the repository root [Example data](../automation-example.json) check.

```sh
dart run packages/factory_cli/bin/factory.dart automation-costs docs/automation-example.json
(cd extensions/factory_reports && dart test test/planning/pilot_costs_test.dart)
```

The local comparison reads a JSON export. An order needs a unique ID, a fixed scope (z). B. Hash of the specification), manual reference time and all attempts including failures. The mission, reference and tests shall be of the same scope. The exporter confirms the final result with `completed: true`. Time stamps need a UTC offset. All amounts of money are whole cents of the same currency.

In the example, remain of 600 seconds of manual work after 170 seconds of operation and 50 Seconds of additional rework 380 Seconds of savings. The 45 Seconds waiting time is the sum per attempt, no total time elapsed. Both trials cost together 40 Cent. The sample remains below the set minimum value of two pairs.

Missing measured values, varying scope and unfinished orders are in `excluded`. Without a valid pair, savings and paired costs are null. Negative values show additional effort. The sums for budget and findings also include excluded orders. A cost value is expected per attempt, even if this 0 shall be. The caller must provide all attempts.

Set the estimated cost of the next run in `next_cents`. Exit code 2 means that a cost is missing, the budget would be exceeded or the input is invalid. Warnings are JSON, input errors a message on stderr. Using the budget exactly is allowed. The command does not start a worker.

Finding and trial IDs are clearly export-wide. Only confirmed findings count by severity (low, medium, high, critical)). Open reviews and false reports count separately as pending and false_positive. The CLI takes over the review decision from export.
