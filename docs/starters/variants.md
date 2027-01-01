# Compare demo and production before build

A variant plan contains only the following fields. The example paths are relative to the Flutter app. Replace host names, identifiers and directories with their own values.

```json
{
  "demo": {
    "id": "org.notes.demo", "endpoint": "https://demo.invalid/v1",
    "flavor": "demo", "scheme": "Demo", "webBase": "/demo/",
    "product": "NotesDemo", "dataDir": "NotesDemo", "icon": "assets/demo.png"
  },
  "production": {
    "id": "org.notes.live", "endpoint": "https://live.invalid/v1",
    "flavor": "live", "scheme": "Live", "webBase": "/app/",
    "product": "Notes", "dataDir": "Notes", "icon": "assets/live.png"
  }
}
```

Run this command from the factory root to compare endpoints with a previous plan. Omit `--previous` to leave `endpointChanged` null. Reports omit both URLs.

```sh
dart run packages/factory_cli/bin/factory.dart variant-gate ../notes variants.json --previous previous.json
```

The check reads explicit Gradle flavor declarations, shared Xcode schemes and icon bytes. It rejects duplicate fields, common API hosts, matching icon hashes and conflicting identities, paths or names. It executes no project scripts. Verify dynamic Gradle declarations, server data separation and parallel installation with test accounts independently.

Use [variant-build](variant-build.md) to apply the same checks before planning or running a debug build.

To install both variants side by side on a disposable emulator and check that neither can read the other's data, use the [Android rehearsal](../platforms/android-rehearsal.md).
