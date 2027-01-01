# iOS-Simulator sample

On a Mac with Xcode and Flutter the identifiers from `xcrun simctl list --json` Selection. The Trustworthy Flutter Project Needs ios/Runner.xcworkspace and an existing integration test. The pre-check reads the schemes and checks the selected runtime.

```sh
dart run packages/factory_cli/bin/factory.dart apple-probe ../my_app "$RUNTIME" "$DEVICE_TYPE"
dart run packages/factory_cli/bin/factory.dart apple-probe ../my_app "$RUNTIME" "$DEVICE_TYPE" --language de --region DE --test integration_test/home_test.dart
```

The second call generates its own device. He only resets the permissions and writes language presets. Then the simulator is restarted. Deletion is also attempted in the event of a test error or regular termination. After a host failure, check the state in Xcode. For iPhone and iPad Select a suitable device type.

After Ctrl+C the terminal prompt can return before cleanup ends. The temporary simulator named `factory-…` is shut down and removed within a few seconds. Existing simulators stay unchanged. The [device cards sample](../../examples/device_cards/README.md) contains an integration test for both device sizes.
