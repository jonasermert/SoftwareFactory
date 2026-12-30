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

The board journey uses touch controls at 390 pixels to edit, comment on, archive and restore a card. At 1360 pixels it creates a dependency, checks movement and archive restrictions, then edits the same card from two tabs. The stale editor must announce the conflict and keep the winning revision. These checks use a separate training database. Keep the remaining reference journeys available for comparison. The Playwright driver is external test infrastructure.

## Importable Flutter report

Run the following on a clean, trusted Linux checkout with Docker, Buildx and both Linux architectures available. The Docker context must be local and port 8765 free. The runner uses the Dart Playwright browsers by default. To use local installations, set all three absolute paths as described above.

```bash
flutter pub get --enforce-lockfile
(cd packages/factory_browser && dart run playwright install --with-deps chromium firefox webkit)
dart run tools/web_acceptance.dart --out .factory/acceptance/flutter.json
```

The v2 report records the Flutter build, HTTP checks, three browser engines and two native images. HTTP checks compare all asset checksums and verify anonymous access restrictions. Each engine must pass the named [compiled browser contracts](pure-dart-migration.md#compiled-dashboard-checks). The container runs use temporary image tags, create a board, sign in, store a task, recreate the container and check the same task after signing in again. Emulation cannot qualify as a physical Raspberry Pi.

Import the new JSON under Projects → Acceptance. A missing SDK, browser, failed build, changed checkout or skipped check prevents acceptance. Exit codes are 0 for passed, 1 for failed and 2 for incomplete or invalid arguments. Use `--skip-docker` or `--skip-browsers` for focused checks. Use a new output filename each time.

## Phase 41 reference client

[Web-Dashboard](../apps/web/README.md) · [Platform acceptance](platform-acceptance.md)

The local run checks the current factory checkout with the browser and HTTP tests from phase 40. GitHub Actions is not needed for this. The run creates local test images and does not publish anything. For npm, Playwright and Docker downloads may be necessary.

## Preparation

Use a clean git checkout and an active Python environment with Python 3.12. Holding Node.js 24, npm, Git, Docker and Buildx ready. The Docker builder must be able to build Linux containers for AMD64 and ARM64, and the local engine must be able to launch both architectures. On a deviant host architecture, emulation may be required. Run the following commands in the repository root.

```bash
python -m pip install -r requirements-dev.txt
cd apps/web
npm ci
cd ../..
flutter pub get --enforce-lockfile
cd packages/factory_browser
dart run playwright install --with-deps chromium firefox webkit
cd ../..
```

The Python reference browser test server uses port 18765 by default on the loopback interface and a new temporary profile for each engine. Set `WEB_TEST_PORT` to select a different port. Set local browser paths with `CHROMIUM`, `FIREFOX` and `WEBKIT`. The web build replaces the content of `apps/factory_dashboard/build/web`. Use your own checkout for acceptance if the checkout is currently supplying a productive server.

### Running the v1 comparison

The Dart compatibility runner uses the same v1 report and exit codes. Prepare
the Flutter workspace and the reference frontend as above. Run on a trusted
checkout without operator environment variables.

```bash
flutter pub get --enforce-lockfile
dart run tools/web_acceptance.dart --react --out .factory/acceptance/reference.json
```

This command serves the reference frontend through an isolated Shelf profile
for HTTP and browser checks. Each Shelf browser fixture uses an ephemeral loopback port.
The Docker checks still measure the v1 Python image. Use
`tools/container_acceptance.dart` for the separate Dart distribution.
The report cannot establish native Raspberry Pi acceptance. Use `--reference` to run the HTTP and browser checks against the isolated Python service. The Dart runner owns both modes. Keep the two JSON reports in separate files. The v1 schema has no field for the selected backend.

```bash
dart run tools/web_acceptance.dart --reference --out .factory/acceptance/python-backend.json
```

At the end, the path to the JSON file is under `.factory/acceptance/`. For a fixed output file, use for example `--out .factory/abnahme-41.json`. Existing files are not overwritten. During the run, do not change the checkout checked.

| Check | What is measured |
|---|---|
| Web build | TypeScript and Vite generate the dashboard and status page. |
| HTTP | A temporary Shelf or Python server delivers the pages and files. The test checks for SHA-256 against the list generated during the build, public measurements and HTTP 401 For anonymous snapshot retrievals. |
| Chromium, Firefox, WebKit | Dart checks the full list of 30 test events per engine. Skipped, missing or unstable results prevent acceptance. |
| Docker · AMD64 and ARM64 | Buildx loads a local image for each architecture. A temporary container with a read-only file system and volatile data directory runs the HTTP test internally. No hostport is opened. Container and local test tag are then requested for removal. |

The options `--skip-docker` and `--skip-browsers` Allow partial runs. A missing Docker engine is displayed individually for both architectures. A faulty build blocks the subsequent local HTTP and browser checks. Docker builds run independently.

| Exit code | Significance |
|---|---|
| 0 | Passed all seven tests, complete tool versions and the same clean git stand before and after the run. |
| 1 | At least one test failed. Check the affected step and console output. |
| 2 | Acceptance incomplete, such as missing tools, skipped tests or unknown commit. Also invalid call parameters lead to code 2, Then, without a new report. |

## Read report in web or Windows

1. As an administrator **Projects → Acceptance** open and **Import report** Selection.
2. Select the JSON file. If there is a report, confirm the replacement. The application checks scheme, fields, measured values and size until 32 KiB. An invalid import allows the last valid report to pass.
3. Commit, timestamp, host and compare tool versions. **Re-test** Reads the saved report and compares the commit again. The button does not start programs.

Per profile, the last imported report for admins remains. Web and desktop use separate files. A deviant commit appears as **Stale**. Missing on one side of the commit, appears **Commit not testable**. For a new acceptance after the merge, the new status must be checked again.

A git checkout delivers the local HEAD-SHA. Windows builds get a commit file when packaged. For self-built Docker images from a git checkout, the revision can be entered in the repository root.

```bash
docker compose build --build-arg FACTORY_BUILD_SHA="$(git rev-parse HEAD)" dashboard
```

For images without an embedded SHA, the bundled web build version can provide a commit ID. Without a busy status, the assignment remains open. The UI compares the commit, it does not prove an unchanged installation. Imported reports are unsigned information. Neither the import nor a successful result triggers a release release.

## Evidence and limits

The Python tests, which have since been removed from the repository, checked the complete success case with simulated Docker calls, missing Docker, deviating commits, roles and a deliberately corrupted JavaScript file via a real HTTP server. The [browser tests](../packages/factory_browser/test/reference/acceptance.dart) and the [Desktop-Test](../apps/factory_dashboard/test/acceptance_panel_test.dart) Check the operation. A successful emulation replaces the hardware removal from Phase 44 not.
