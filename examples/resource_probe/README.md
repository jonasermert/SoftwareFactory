# Capture test resources

Run `dart pub get --offline` followed by `dart run bin/check.dart`. Create one `ResourceProbe` per test. Register timers with `delay` or `repeat` and subscriptions with `listen`. Call the function returned by `listen` to cancel that subscription.

Call `await probe.finish()` during teardown. It records resources still open before cleanup and waits for cancellations. Include the returned entries in the `open` field of the `factory suite-stability FILE` report. The probe tracks only registered resources.

For the report integration, run `dart run test:test test/analysis/resource_lifetime_test.dart` inside `extensions/factory_reports`. The test alternates a clean run, a timer and subscription leak, and two clean runs. It checks the test name and both counts before disposal. The report retains the historical failure while requiring two consecutive passes for the new streak.
