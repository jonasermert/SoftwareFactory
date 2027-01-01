# Rehearse an Android app on a disposable emulator

`factory android-rehearsal` installs two reviewed test versions of an app and a second variant. It checks what happens to saved data and unsaved input. Use synthetic data only.

## What is checked

| Step | Expected result |
|---|---|
| `install` | The old version starts and shows its synthetic data |
| `update` | A newer version code is installed over it and the saved card is still there |
| `rotation` | The unsaved draft survives landscape and portrait |
| `background` | The draft survives the home screen in the same process |
| `process-loss` | Android stops the process and the restarted app restores the draft |
| `permission-withdrawal` | Android ends the process, the permission is gone and the card is kept |
| `forced-stop` | The saved card survives a forced stop |
| `variants` | Both variants are installed, and neither can read the other's data |

Rotation, background and process loss are repeated for each round while two busy loops load the emulator.

## Requirements

- Android SDK with `adb` and `emulator` on the path, and your own test AVD. The emulator starts with a cold boot, without a window and in read-only mode. All changes are discarded.
- Debug APKs. The data check needs `run-as`, which Android refuses for release builds.
- An app with one text field that uses Flutter state restoration, a labelled save action and a runtime permission in its manifest.

## Run the sample

Build the [device cards sample](../../examples/device_cards/README.md) first. Paths in the plan are relative to the plan file.

```json
{
  "application": "org.softwarefactory.cards.demo",
  "old": "demo1.apk",
  "new": "demo2.apk",
  "seed": "Konto Ada",
  "save": "Speichern",
  "permission": "android.permission.CAMERA",
  "variant": {"application": "org.softwarefactory.cards.live", "apk": "live1.apk"}
}
```

```sh
dart run packages/factory_cli/bin/factory.dart android-rehearsal plan.json --avd TestPhone --rounds 3 --trusted
```

`--trusted` confirms that you reviewed the APK files, because their code runs on the emulator. The report lists the Android version, APK checksums, version codes and completed steps. `failed` names the first unmet expectation. Exit code 0 means passed, 1 means an expectation was not met and 2 means the plan or a tool needs attention.

A pass applies to this emulator image and these APK files. It does not replace a check on a physical device.
