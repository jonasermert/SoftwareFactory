# General sample 981–990

Run from a trusted checkout with the Flutter SDK in `FLUTTER_ROOT` and its bin directory on PATH. Use a warm Flutter package cache. Pass `--online` to the run command for the first resolution if needed. Install Chromium with `dart run playwright install chromium` in `packages/factory_browser` or set `FACTORY_CHROMIUM` to a local executable.

```bash
revision=$(git rev-parse HEAD)
flutter pub get --enforce-lockfile
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --release --no-pub --no-web-resources-cdn)
dart run packages/factory_browser/bin/rehearsal.dart run --sdk "$FLUTTER_ROOT" --commit "$revision" --out ../trial.zip
```

On the reviewing host, use a matching checkout and the independently received digest. Set `revision` to the agreed commit. Run the following after resolving the workspace dependencies.

```bash
dart run packages/factory_browser/bin/rehearsal.dart verify --out ../trial.zip --commit "$revision" --sha256 "$EXPECTED_SHA256"
```

The Dart verifier also accepts v1 evidence created by the reference tools from `579bddb`. It checks the hashes of the retired programs against the pinned values for the local checkout's line endings. Live inputs and reference configuration still have to match. A changed or reintroduced program with a different digest invalidates the package. Keep the matching checkout for earlier revisions.

The transferred commit indicates the starting status. The tool also compares its input files via SHA-256. The three Git projects and the package are fixed references. The executable sample uses synthetic data and does not build foreign repositories.

1. On a new board, check for setup, backup and restore via the Windows adapter. The report identifies the actual host system. A Linux run through the Windows adapter does not prove a native Windows installation. Start on two browser widths each with an empty profile.
2. Reservation and active order across the Lease border. Only the reservation may be returned to the queue. This simulates runner loss in SQLite.
3. Generate, test, add and re-test a Notes app with local storage. Orders and Receipts before and after the change to common 2.0.0 Analyse and execute.
4. The ZIP contains generated dart sources, dependencies and the test protocol. Access data, temporary board and raw console outputs remain outside. Send the checksum separately. A hash alone does not confirm identity.
5. In **General sample** Submit the hash, location and observations. A second person checks the package in the same tool stand with verify, reads the report and repeats the sample in a new environment. Enter the checked checksum and the result including residual deficiencies in your own account. Selecting Rework for Gaps. Re-submission requires a new review.

Web and desktop use the same project permission. The application stores the confirmation of the examiner. It does not run uploaded programs and does not publish any version.
