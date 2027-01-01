# Platform acceptance for Web and Windows

[Local web checks](../delivery/local-acceptance.md) · [Setup](../projects/setup-check.md) · [Backup rehearsal](../projects/board-backups.md)

Use one clean Git revision for all three targets. Keep the reports separate and label the actual environment. A passing Linux engine test does not certify Windows. An emulated ARM64 run leaves the Pi requirement open.

| Target | Required environment | What to keep |
| --- | --- | --- |
| Raspberry Pi ARM64 | Physical Pi with 64-bit Linux and a local ARM64 Docker daemon | Hardware report plus the Pi model and image identity in the operator log |
| Web AMD64 | Linux x64 hardware or an x64 VM with a local Docker daemon | Report with the matching mode and image identity |
| Windows AMD64 | Fresh standard-user profile on Windows x64 hardware or an x64 Windows VM | Report and the matching installer checksum |

## Prepare the checkout

From the repository root, confirm the revision, inspect any local changes and resolve the locked workspace. Keep production credentials and data out of the test profile.

```sh
git rev-parse HEAD
git status --short
flutter pub get --enforce-lockfile
```

If tracked files differ or untracked project files appear, investigate before building. Keep local edits intact. Use a separate clean checkout for measurements.

## Web on a Raspberry Pi or AMD64

Use the Flutter and Dart SDKs, Git, Docker with Buildx and an available loopback port 8765. The probe requires the default Docker context with `DOCKER_HOST` unset. Keep an existing service running on a separate host. Build dependencies may need network access.

Build the Flutter client from this same checkout before running the probe. The Dart packaging step reads this directory to create the asset manifest.

```sh
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --no-pub --no-web-resources-cdn --release)
```

On the physical Pi run

```sh
dart run tools/containers/container_acceptance.dart pi-arm64 --mode hardware --isolated
```

On an AMD64 host run

```sh
dart run tools/containers/container_acceptance.dart web-amd64 --mode hardware --isolated
```

Use `--mode vm` on an AMD64 VM. For a diagnostic ARM64 run through emulation use `pi-arm64 --mode emulated --isolated`. The native Pi path checks the local model as well as host and Docker architectures. The operator remains responsible for reporting the correct mode.

1. The probe builds a temporary image, creates its own volume and initializes a disposable administrator through a private pipe with networking disabled. Only the running dashboard binds to `127.0.0.1:8765`.
2. On both starts it compares the served version.json byte for byte with the prepared manifest before login. It checks version, commit, asset hashes and public status. A different build of the same revision fails this check. An unexpected existing board stops the write test.
3. It checks the administrator identity, cookie and session ID, creates a card with a Unicode checklist and verifies the revision 2 response. An edit based on revision 1 must return HTTP 409 with the stale error. It signs out and checks the old session receives HTTP 401.
4. It recreates the container on the same volume, logs in again and verifies the entire saved card including its ID, checklist, revision and ordered events. It repeats the logout check and removes the probe resources. If cleanup fails, identify the exact resources from the run before removing anything.

The migration workflow also sends the prepared Flutter manifest with the saved ARM64 image to an ARM Linux runner. After the anonymous smoke check, the compiled checker compares the manifest commit with the workflow revision, pins the loaded image ID and repeats the private bootstrap, login, conflict and restart checks on a disposable volume. This job does not produce Raspberry Pi hardware evidence.

The [n8n and Pi guide](../../infrastructure/pi/README.md) covers the separate workflow import, volume and recovery checks. A container report alone does not verify n8n.

### Cross-architecture recovery on Linux

On an AMD64 Linux host, use a clean checkout with its Flutter web build already prepared. Put Git and the installed Flutter SDK on PATH. Set `QEMU_AARCH64` to the QEMU user-mode executable, `ARM64_SYSROOT` to the matching Linux sysroot and `ARM64_DARTCLIRUNTIME` to the ARM64 launcher from the same Dart SDK version as the build. Use trusted local files and absolute paths.

```sh
dart run tools/dart_distribution.dart prepare-container amd64
dart run tools/dart_distribution.dart prepare-container arm64
dart run tools/checks/check_linux_transfer.dart "$PWD" "$QEMU_AARCH64" "$ARM64_SYSROOT" "$ARM64_DARTCLIRUNTIME"
```

The check stages the engines in a temporary directory, validates both runtimes and alternates five authenticated starts on one disposable profile. AMD64 selects a personal startup view and creates a manual backup. ARM64 updates its search and sorting, adds a comment and creates a card. AMD64 must reject stale revisions of both the view and the card. The probe compares all tasks, events, milestones and personal views after restart, rollback and undo. This check produces no device report and does not run Docker.

Append `--web` with engines that support `serve --ephemeral`. Each staged
binary then binds an operating-system-selected port on IPv4 loopback.
The probe checks the prepared Flutter manifest and asset checksums, requires
anonymous snapshot requests to be denied, then signs in and reads the
same restored board through HTTP.

## Windows in a fresh user profile

Prepare the trusted [Windows installer](windows.md) for the same commit, with Git and Flutter on PATH and the Flutter test dependencies cached. Start the Dart observer from the repository root **before installing**.

```powershell
dart run tools/windows/windows_acceptance.dart --mode hardware
```

Use `--mode vm` for a Windows VM. The observer stops if it finds an existing installation of the selected variant.

1. When prompted, install to the default directory. Leave automatic application launch disabled. Press Enter in the terminal once setup completes.
2. The observer checks registration, version, engine and commit. It uses a temporary board and a local Git fixture for a Flutter test. The fixture uses the `demonested` sample key without accessing a remote project.
3. It saves a card, comment and backup, then adds a second card. The restarted process must require a fresh login. The observer checks both cards, their identities, revisions and comment history as well as the exact Flutter run ID. A stale comment must return 409 without changing the saved state.
4. The observer first tests rejection of a wrong backup digest. The valid isolated rehearsal must recover one card and one comment while both active cards stay intact. A third process must require another login and return the same state. The observer removes its temporary profile. The installation remains available for visual inspection.

Record installation, update failure, rollback, profile selection, uninstall and reinstall separately. The observer cannot certify those additional lifecycle steps or a full system reboot.

### Local protocol check without an installation

On a Linux x64 development host with a trusted AMD64 build from `dart run tools/dart_distribution.dart prepare-container amd64`, run the shared desktop protocol separately.

```sh
FACTORY_DESKTOP_PROBE_BUILD="$PWD/.factory/server-amd64" dart test -j1 tools/test/windows/windows_acceptance_test.dart
```

The test stages the executable, configuration and desktop metadata in a fresh temporary directory. It exercises the seven post-install steps with an offline Flutter fixture, without creating an acceptance report. Use the same checkout as the build. The local test cannot validate the Windows runner, installer, registry or native user profile.

## Import and evaluate reports

Both Dart observers write to `.factory/dart-platform/`. Preserve previous files before rerunning a target with the same mode and commit. A failed prerequisite can stop the run before any report exists. Once measurement starts, later steps after a failure are marked skipped.

As an administrator, use **Projects → Acceptance → Import report** for each JSON file. Web and desktop profiles store their own results in `platform-acceptance.sqlite3`, separately from the board backup. Import into each relevant profile and recheck after an update.

For `softwarefactory.platform.v1`, use a UTC timestamp with whole seconds, such as `2026-12-24T11:30:00Z`. The Dart observers already write this form. New imports reject fractional timestamps to keep reports readable by older versions. The Dart reader retains previously stored fractions and compares them chronologically. If two reports for the same commit, target and mode have identical timestamps, the most recently inserted distinct report wins. Reimporting an exact duplicate does not move it to the front.

Only use reports with traceable provenance. They are unsigned. The dashboard compares the installed commit and the latest record per target, mode and commit. A missing commit, a failed step, an emulation or a VM used as a Pi keeps the corresponding target open. Keep the candidate artifacts, results and any rollback observations together for independent review.
