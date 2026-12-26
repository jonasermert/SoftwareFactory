# Apple dependencies and error tests

On macOS with Xcode, CocoaPods and Flutter for a trusted app with both lock files checked in `dart run packages/factory_cli/bin/factory.dart apple-evidence resolve ../app` Starting. The sample needs locally available Flutter packages. CocoaPods and Swift Package Managers May Need Network Access. Installation scripts run with the rights of the local account.

Export the tree structure for an existing test run and assign local widget tests to the test identifiers.

```sh
xcrun xcresulttool get test-results tests --path Run.xcresult > tests.json
dart run packages/factory_cli/bin/factory.dart apple-evidence failures tests.json mapping.json
```

mapping.json ordnet nodeIdentifier beziehungsweise testIdentifier the test path to. Unknown assignments remain visible. The evaluation takes into account failed test cases. It is not a statement about the completeness of the entire test run.
