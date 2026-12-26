# Generate a Flutter feature

Start in the factory root. Use a disposable checkout of a Dart 3 Flutter project with `flutter_riverpod` and `flutter_test`. Preview the files before applying the change.

```sh
dart run packages/factory_cli/bin/factory.dart feature-kit ../notes "Open notes"
dart run packages/factory_cli/bin/factory.dart feature-kit ../notes "Open notes" --apply
dart run packages/factory_cli/bin/factory.dart feature-kit ../notes "Open notes"
```

The last preview should show no pending writes or conflicts. If the first preview reports a conflict, review the existing file before proceeding. A failed write can leave a partial result. Inspect the diff before retrying.

The default profile uses `lib/features` and `test/features`. With `--profile module`, both paths use `modules` instead. Review the GoRouter proposal and localization keys under `factory/proposals/open_notes/` and integrate them manually. The generator leaves the pubspec unchanged.

Run the generated test in the target checkout.

```sh
cd ../notes
flutter test test/features/open_notes/page_test.dart
```
