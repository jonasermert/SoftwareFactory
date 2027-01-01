# Building Flutter variants

Review [both variants](variants.md) and print a build plan from the factory root.

```sh
dart run packages/factory_cli/bin/factory.dart variant-build ../app variants.json demo windows
```

Select `demo` or `production` and one target from `web`, `windows`, `apk` and `ios`. Use a trusted project, compatible host and prepared stable Flutter SDK for execution.

```sh
dart run packages/factory_cli/bin/factory.dart variant-build ../app variants.json demo web --run /opt/flutter
```

Execution runs a debug build in the selected checkout with a 30-minute limit. Web uses the chosen base path, APK the Android flavor and iOS the shared scheme with signing disabled. Build tools can run project code. Flutter writes artifacts under the project's build directory.

Read `VARIANT`, `API_BASE`, `PRODUCT_NAME` and `DATA_DIR` with `String.fromEnvironment`. See [the Windows example](../../examples/variant_profile/windows_profile.dart) for profile separation under LOCALAPPDATA. Installer and package identities stay under project control. API_BASE is hidden in the report but visible to build processes and embedded in the app. Use only public values.

## Windows profiles

A Windows build also receives `VARIANT_ID` from the checked plan. Copy [windows_profile.dart](../../examples/variant_profile/windows_profile.dart) into the app and use `productName` as the application title. Call `variantDirectory()` before opening any database or preferences and keep all profile data below the returned directory. On error, stop and show a configuration error. Never fall back to another profile.

A new empty directory receives a `.factory-variant` file with its role and ID. Later starts require the same pair. Back up existing unmarked data before adoption, confirm the owner independently, then migrate into a fresh matching directory with the app's supported import. Do not copy the ownership file between variants. Keep the existing profile until the import is verified.

Run `variant-gate` with `--previous` before changing a plan. The review rejects transfers of product names, IDs, data directories or API hosts between roles, even when both entries change together. Check the installer identity, title, icons, new setup and upgrade on Windows. The helper protects against configuration mistakes. For isolation from untrusted software, use separate OS identities and enforce server access independently.
