# DemoButton · First work order

Prepare an issue in DemoButton using the following acceptance criteria.

> Add a widget test for the depth limit in the button. Distinguish a child at the limit from one beyond it using the public API. If the behavior is correct, leave the version and rendering code unchanged.

1. Read the existing tests and check how `lib/src/demo_button.dart` defines depth.
2. After approval, run the package test and check the example app separately.
3. State which regression the test catches. Do not publish a package.

The SDK must also satisfy `example/pubspec.yaml`. The example requires Flutter 3.47 or later and Dart 3.13 or later within the 3.x series. Use the manifests in the checkout if the constraints have changed.
