# Notes starter for Flutter

Copy [notes.json](../examples/notes.json) to `templates/demoexpenses/notes-1/template.json` in the Factory profile. Open [Project templates](starters.md), select the template and enter a package name such as `field_notes` and an organization such as `de.beispiel`. Configure the [isolated Flutter SDK](starter-build.md) before generating files. The generator uses the standalone Material package and keeps the SDK template's existing version constraint.

| Feature | Result |
|---|---|
| `routing` | Material 3 with light and dark theme, GoRouter, Riverpod and repository in memory |
| `offline` | Contains the Notes interface and incorporates a local shared preferences adapter instead of the in-memory repository |
| `tests` | Complements the repository test and an integration start for routing or offline |

The example features replace the default entry point, the README and the associated example files in the temporary copy. They are intended for the Notes template. The file list after generation shows the actual inventory. Install dependencies exclusively in the confirmed, trusted project.

```sh
flutter pub get
dart format lib test integration_test
flutter analyze
flutter test
flutter test integration_test/start_test.dart -d DEVICE
```

The following negative test simulates a repository that discards changes. The first call must fail, the second must pass.

```sh
flutter test --dart-define=SIMULATE_LOSS=true test/repository_test.dart
flutter test test/repository_test.dart
```

For offline mode, additionally check on the target device whether a stored test note is retained after full closing and reopening. Do not use confidential data.

## Reproduce the demo from a clean checkout

On a host with Flutter 3.50.4, Git and cached packages for the generated app, run the following command in `packages/factory_server`.

```sh
FACTORY_FLUTTER_SDK=/absolute/path/to/flutter FACTORY_STARTER_TEST=1 \
  dart run test:test -r expanded test/flutter/starter_build_test.dart
```

The test generates the app in a disposable profile, confirms installation, resolves packages offline and commits the project and lockfile locally. It clones the result into a new directory without hard links, checks that the build cache is absent and resolves the locked versions again. The simulated loss must fail an assertion before the unmodified suite passes. The release build must contain a nonempty `main.dart.js` and leave a clean checkout. The fixture is removed after the run. No remote repository or publication is involved.

For the interactive demo, select **offline** and **tests**, install the reviewed project and run `flutter run -d chrome` inside it. Select **Open note**, enter a short non-sensitive value and save. Reload the page on the same origin and open the note again. The saved value should still be present. Native Windows builds and device integration tests require the corresponding host.
