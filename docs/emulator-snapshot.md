# Android test from a snapshot

Use your own test AVD on an Android SDK host with Flutter with synthetic accounts and prepared snapshot. Do not choose personal profiles. The sample runs code of the selected app.

```sh
dart run packages/factory_cli/bin/factory.dart emulator-test ../app --avd TestPhone --snapshot clean --test integration_test/home_test.dart
```

The call requests the named snapshot and checks the AVD name after launch. A fallback of the emulator to a cold start cannot be recognized from this alone. For tests with a defined data status, the selected test scenario must therefore check its expected initial state. The default port is 5556.
