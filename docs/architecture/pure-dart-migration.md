# Pure Dart migration

Software Factory started as a Python service with a React client. Both were rebuilt in Dart and Flutter. Release 2.0.0 is the last one that contains the old version. Afterwards it was removed. The [evidence record](pure-dart-progress.md) keeps the details, and the [last commit with both versions](https://github.com/jonasermert/SoftwareFactory/tree/42d815adb8c065e38e26012fee9ec00cd3e6c0fb) keeps the code.

## What still reads old data

The old programs are gone, but the data they wrote can still be read:

- boards and backups in the format of the Python version
- acceptance reports of the Python and React version (v1)
- release candidates and artifact records in the v1 format
- saved search indexes and endurance logs

## Take over an old board

The board is a single SQLite file with the name `board.sqlite3`. The Dart server opens a board of the Python version directly and adds missing tables. Always work on a copy and keep the original file.

1. Stop the old service. Do not copy the database while the service is running.
2. Create a new, private folder and copy `board.sqlite3` into it. Without Docker the old file is usually in `.factory` in the checkout or in `~/.softwarefactory`. In Docker it is in the volume `board` of the old Compose project. If a file with the same name and the ending `-wal` exists, copy it as well.
3. Accounts of the old version have a password. [Link an administrator](../projects/github-login.md) to a GitHub account in the terminal before the first start, with `FACTORY_STATE` set to the new folder:

   ```sh
   export FACTORY_STATE=/path/to/new/folder
   dart run packages/factory_server/bin/factory_server.dart access link-github LOCAL_NAME GITHUB_USER
   ```

4. Start the dashboard with `sh start.sh --state /path/to/new/folder` and check the tasks, comments and accounts.

For the Docker volume `dart-board` or an existing profile, use [restore a board offline](../projects/board-backups.md#restore-a-board-offline) or the import in the Windows app.

There is no way back into the old version with a board that the Dart version has changed. To run the old version again, use the source of 2.0.0 and your original file.

## Last comparison

The last comparison ran on 30 December 2026 on Linux with commit `42d815a`, before the removal:

| Comparison | Result |
| --- | --- |
| Python test suite | 358 tests, passed, 12 of them skipped |
| Quality checks, Python against Dart | passed |
| 30 browser cases of the React client in Chromium, against the Python server and against the Dart server | all passed on both |
| HTTP answers for all roles, Python against Dart | **failed** · The Dart server returns additional fields that the Python server never had. The comparison stopped at the first difference. |
| Taking over a board that the Python code had created | A small board with one account and one task opened in the Dart server. Signing in and reading the task worked. |

The following was not tested before the removal:

- an upgrade and a way back with real user data on each platform
- a physical Raspberry Pi
- Windows on a real computer. The Windows checks ran only on GitHub's own computers.
- the 30 browser cases in Firefox and WebKit during this last comparison
- all 30 browser cases with the Flutter dashboard. Its own checks cover many of them, but not every single one.

The [test review index](../contracts/test-traceability.md) and the [method index](../contracts/test-cases.tsv) show which Dart test took over which old test.

## Check for other languages

`dart tools/checks/migration_audit.dart` lists tracked source files in other languages and calls to outside programs. The [review](../contracts/runtime-review.md) explains the remaining matches. The check is a heuristic and does not replace a review of the code.

## Compiled dashboard checks

From the repository root, resolve the locked SDK packages and build the Flutter dashboard in its own output directory. With the three local Playwright engines installed, run the last command directly.

```sh
flutter pub get --enforce-lockfile
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --no-pub --no-web-resources-cdn --release)
(cd packages/factory_browser && dart run playwright install --with-deps chromium firefox webkit)
dart run packages/factory_browser/bin/contracts.dart --flutter
```

Append `chromium`, `firefox` or `webkit` to select one engine. The corresponding `FACTORY_PROBE_CHROMIUM`, `FACTORY_PROBE_FIREFOX` or `FACTORY_PROBE_WEBKIT` can point to an absolute executable path. The runner requires each named case below to pass. Missing, skipped and duplicate cases fail the run.

| Check | What the browser verifies |
| --- | --- |
| HTTP transport | Session binding, conditional snapshots and concurrent requests |
| Public status | At 320 px, check keyboard dates, missing measurements, independent component selections, combined filters, public links and offline language changes with published messages |
| GitHub issue preview | Cancel an import, open the one confirmed local card and verify read-only access from a separate account |
| Live terminal | Run a local inspection fixture, verify redacted output, cancel its job and switch to a separate checkout |
| Scoped reports | Filter and reset the run history, compare coverage across two saved runs and match the scoped CSV and JSON downloads to the response |
| Touch and desktop boards | Create and complete a checklist item on a narrow board, read it after archiving, restore the card, check prerequisites and resolve a two-tab edit conflict |
| Personal views | Reload a closed sprint, switch to a scoped viewer and verify saving, renaming and deleting a default view |
| Task entry | Login refusal, alert after a conflict, editor reload, rejected profile alerts, scoped viewer creation, logout and restricted controls after signing back in |
| Planning and delivery | Check terminal polling, cancellation and output isolation using intercepted jobs. Cancel and close a sprint, check the exported order against the stored version, reject invalid evidence, keep emulated Pi reports pending across reloads, verify diagnostic exports, rehearse a backup, require fresh advisories for a preview, dismiss it without applying, check malformed data feedback and confirm a simulated release |

The planning and delivery flow uses a temporary Git repository, Shelf and a disposable database. The deployment checks use the Flutter file picker, the downloaded JSON and the actual SQLite snapshot. The terminal, package advisory and release actions use intercepted responses. No command, lockfile update, live release, tag or remote build is requested by those simulations. See desktop comparison, cold starts, release review and accessibility checks.

The desktop and browser verification record links the changes and results. All four named checks passed separately in Chromium, Firefox and WebKit on Linux.
