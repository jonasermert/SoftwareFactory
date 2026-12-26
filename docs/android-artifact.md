# Android artifacts

Run the operator on a trusted host after resolving the workspace dependencies. Supply a local, trusted tool and the artifact you want it to inspect. Neither command installs the application or connects to a device.

## App bundles

With Java on the path, validate an Android App Bundle using a verified local copy of bundletool.

```sh
dart run packages/factory_cli/bin/factory.dart platform bundle /path/to/bundletool.jar app.aab --trusted
```

A failed validation includes the exit code, stage and first diagnostic line, truncated to 300 characters. Review diagnostics locally before sharing them. Phase 337 also accepts an `exit_code` object containing a code and reason.

## APKs

Use `apkanalyzer` from the Android SDK command-line tools. On Windows, point to the SDK's `apkanalyzer.bat` with Java on the path. The operator uses the Java classpath from that SDK installation.

```sh
dart run packages/factory_cli/bin/factory.dart platform apk app.apk /path/to/apkanalyzer --application-id org.example.app --proofs proofs.json --trusted
```

Set `proofs.json` to an empty object to check identity before collecting evidence. Record the SHA-256 digest of the APK at each independent check under `variants`, `manifest`, `install` and `sha256`. Phase 340 uses the same keys. Keep installation evidence separate until an actual installation test has succeeded.

The operator checks for changes to the APK during inspection and reports the observed identifier, expected identifier, digest, missing or mismatched evidence and pass status. Exit 0 means the supplied checks passed. Exit 1 indicates an unsuccessful validation, identifier mismatch or incomplete evidence. Exit 2 indicates unusable evidence, an invalid identifier or a tool error. The operator returns 64 for incorrect command usage, including a missing trust flag. A matching set of digests cannot establish that the underlying checks were performed.
