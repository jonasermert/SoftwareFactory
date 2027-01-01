# Device cards

A small app with synthetic cards for install, update, lifecycle and sandbox checks. It is never published and contains no real account or server.

- Saved cards must survive an update. The text in `Entwurf` is an unsaved draft and must survive rotation and process loss.
- `Demo` and `Live` have separate application IDs, endpoints and Android icons. See [variants.json](variants.json).
- `Ordner öffnen` reads the names in a selected folder. Nothing is written.

## Tests without a device

```sh
flutter test
```

## Android

Build two versions of `demo` and one of `live`. Copy each APK before the next build and continue with the [Android rehearsal](../../docs/platforms/android-rehearsal.md).

```sh
flutter build apk --debug --flavor demo --build-name 1.0.0 --build-number 1 --dart-define=PRODUCT_NAME=CardsDemo --dart-define=API_BASE=https://demo.invalid/v1
```

## iPhone and iPad

Run the integration test on a [temporary simulator](../../docs/platforms/apple-probe.md) with the scheme `Demo` or `Live` from the factory root.

```sh
dart run packages/factory_cli/bin/factory.dart apple-probe examples/device_cards "$RUNTIME" "$DEVICE_TYPE" --scheme Demo --test integration_test/cards_test.dart
```

## macOS sandbox

The entitlements only allow reading folders that the user selects.

1. Run `flutter build macos --debug` and open the app from `build/macos/Build/Products/Debug`.
2. Choose `Ordner öffnen` and cancel. Nothing changes.
3. Choose `Ordner öffnen` again and select a folder with test files. Their names appear.
4. Quit and reopen the app. macOS denies the remembered path and the app asks you to select the folder again. The sample does not store a security-scoped bookmark.

Use `--dart-define=START_FOLDER=PATH` to open the dialog at a test folder.
