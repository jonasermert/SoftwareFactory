# Local web acceptance

## Flutter dashboard and Shelf

Use a resolved Pub workspace with the Flutter SDK on PATH. Install the matching Playwright driver and its Chromium, Firefox and WebKit binaries. Export `FACTORY_PROBE_CHROMIUM`, `FACTORY_PROBE_FIREFOX` and `FACTORY_PROBE_WEBKIT` with the three absolute executable paths (including the WebKit launcher). Leave `FACTORY_GITHUB` and `FACTORY_WEB_CHECKOUTS` unset for this isolated run.

Run from the repository root on Linux.

```bash
(cd apps/factory_dashboard && flutter build web --no-pub --release \
  --no-web-resources-cdn --output=build/dart-web) &&
dart run packages/factory_browser/bin/contracts.dart --flutter
```

The full run fails if a browser is absent or two paths resolve to the same file. Each engine exercises the dashboard's Dart transport against a loopback Shelf server in a temporary profile. The test verifies conditional requests, competing edits, stale writes and session cleanup. A separate journey opens the compiled Flutter app, follows a task link, edits data and checks reload, network recovery and logout. At 320 CSS pixels the public status journey loads the compiled app from Shelf and substitutes only a fixed incident history for `/api/status`. It checks that no private API is requested, then tests day navigation and filtering across the UTC window. The planning journey checks the downloaded setup diagnostics, platform history and a cancelled, rejected and retried backup rehearsal against Shelf. Run sequentially to bound browser memory use.

For a static client rollback and second upgrade, export `FACTORY_PREVIOUS_WEB` with the absolute path to a trusted earlier Flutter web build outside the output directory. With the browser paths still exported, run the rollout journey separately from the fresh-profile checks.

```bash
(cd packages/factory_browser && FACTORY_WEB_ACCEPTANCE=1 \
  dart test -j 1 -r expanded test/task_entry_test.dart \
  --plain-name 'static client rollback and re-upgrade')
```

Look for `verified client rollback and re-upgrade` for each engine. Both builds must read a card saved by the new client without a second write or sign-in. This leaves Shelf and the training database running throughout.

The GitHub journey uses two sample issues from an offline provider. It cancels the first preview, checks that one confirmed import creates one local card, reopens it and verifies read-only access from a second browser context. Leave `FACTORY_GITHUB` and `FACTORY_WEB_CHECKOUTS` unset.

The terminal journey compiles the repository's Dart fixture and uses two local Git checkouts on a disposable Shelf server. It checks that the client displays redacted output, cancels the active job and clears its output when switching projects.

The reports journey reads saved run reports from Shelf, compares coverage in the selected project, and checks that the CSV and JSON downloads match the scoped response.

The personal view journey closes an administrator’s sprint and signs into a scoped viewer account in the same context. It checks project and account isolation, saves a filtered startup view at 390 pixels, reloads it and then renames and deletes it at desktop width.

The board journey uses touch controls at 390 pixels to edit, comment on, archive and restore a card. At 1360 pixels it creates a dependency, checks movement and archive restrictions, then edits the same card from two tabs. The stale editor must announce the conflict and keep the winning revision. These checks use a separate training database. The Playwright driver is external test infrastructure.

## Importable Flutter report

Run the following on a clean, trusted Linux checkout with Docker, Buildx and both Linux architectures available. The Docker context must be local and port 8765 free. The runner uses the Dart Playwright browsers by default. To use local installations, set all three absolute paths as described above.

```bash
flutter pub get --enforce-lockfile
(cd packages/factory_browser && dart run playwright install --with-deps chromium firefox webkit)
dart run tools/web/web_acceptance.dart --out .factory/acceptance/flutter.json
```

The v2 report records the Flutter build, HTTP checks, three browser engines and two native images. HTTP checks compare all asset checksums and verify anonymous access restrictions. Each engine must pass the named [compiled browser contracts](../architecture/pure-dart-migration.md#compiled-dashboard-checks). The container runs use temporary image tags, create a board, sign in, store a task, recreate the container and check the same task after signing in again. Emulation cannot qualify as a physical Raspberry Pi.

Import the new JSON under Projects → Acceptance. A missing SDK, browser, failed build, changed checkout or skipped check prevents acceptance. Exit codes are 0 for passed, 1 for failed and 2 for incomplete or invalid arguments. Use `--skip-docker` or `--skip-browsers` for focused checks. Use a new output filename each time.

| Check | What is measured |
|---|---|
| Web build | Flutter builds the dashboard and the status page. |
| HTTP | A temporary Shelf server delivers the pages and files. The test compares SHA-256 with the list from the build, reads the public measurements and expects HTTP 401 without a session. |
| Chromium, Firefox, WebKit | Every named browser check must pass. Skipped or missing results prevent acceptance. |
| Docker · AMD64 and ARM64 | Buildx creates a local image for each architecture and a temporary container runs the storage test. The container and the test tag are removed afterwards. |

## Read report in web or Windows

1. As an administrator **Projects → Acceptance** open and **Import report** Selection.
2. Select the JSON file. If there is a report, confirm the replacement. The application checks scheme, fields, measured values and size until 32 KiB. An invalid import allows the last valid report to pass.
3. Commit, timestamp, host and compare tool versions. **Re-test** Reads the saved report and compares the commit again. The button does not start programs.

Per profile, the last imported report for admins remains. Web and desktop use separate files. A deviant commit appears as **Stale**. Missing on one side of the commit, appears **Commit not testable**. For a new acceptance after the merge, the new status must be checked again.

A git checkout delivers the local HEAD-SHA. Windows builds get a commit file when packaged. For self-built Docker images from a git checkout, the revision can be entered in the repository root.

```bash
docker compose -f compose/compose.yaml build --build-arg FACTORY_BUILD_SHA="$(git rev-parse HEAD)" dashboard
```

For images without an embedded SHA, the bundled web build version can provide a commit ID. Without a busy status, the assignment remains open. The UI compares the commit, it does not prove an unchanged installation. Imported reports are unsigned information. Neither the import nor a successful result triggers a release release.

## Evidence and limits

The [runner tests](../../tools/test/release/web_acceptance_test.dart) use simulated Docker calls. The [HTTP tests](../../tools/test/release/web_smoke_test.dart) deliver a deliberately damaged file. The [browser test](../../packages/factory_browser/test/flutter_planning_test.dart) and the [dashboard test](../../apps/factory_dashboard/test/quality/acceptance_panel_test.dart) check the import. Reports of the earlier Python and React version (v1) can still be read. A successful emulation replaces the hardware removal from Phase 44 not.
