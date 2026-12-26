# Pure Dart migration evidence

## Compatibility baseline (#1459)

[Git tree](pure-dart-inventory.json) and [entry points, imports, routes, test suites and SQL](contracts/surface.json) refer to commit `43bbea68f689c084c4547a7fd8ae6d959c6d1c49`. The latter includes the CommonJS layer editor test missed by the extension filter. At the pinned revision its implementation was inline in `docs/tools/layers.html`. The React entry point is `apps/web/src/main.tsx`. See `apps/web/package-lock.json` for the npm dependency closure.

The inventory uses tracked paths, Python AST imports, modules containing `__main__`, static SQL declarations, manifest dependencies and test definitions. Local modules appear alongside optional dependencies such as Pillow, Playwright and pywin32. A declaration may be a partial statement constructed at runtime. Definition counts exclude generated cases and do not establish execution. Review the workflow steps, Docker command and Windows installer hooks separately when replacing the entry points.

## Replaying the contracts

- [Quality](contracts/quality.json) records JSON and exit status from `python3 -m scripts.quality` with the listed arguments at the repository root. Replace the interpreter path marked `<python>` and the Git revision when comparing another checkout. Plans never launch an SDK.
- [HTTP](contracts/http.json) captures requests against an ephemeral loopback dashboard with an empty state directory and no enabled tools. Null request bodies indicate GET. After request four, bootstrap the synthetic administrator from the last login. Use JSON and the exact loopback origin unless explicitly omitted. Error pages are compared by status. No cookie is recorded.
- [SQLite](contracts/board.json) contains the live store's schema, a synthetic scrypt test vector for that administrator and one task. Compare upgrades on copies and check preservation of unrelated tables and rollback on failure. Never import fixture accounts into an operator profile.

Keep native Flutter runners, platform project files, installers, third-party SDKs, manifests, deployment configuration and generated Flutter output separate from first-party application logic. The eight Flutter reference packages remain independent test subjects with their own SDK requirements. The desktop transport is private JSON over pipes and must never implicitly start an HTTP listener.

See the [migration gates](pure-dart-migration.md) and session record. The legacy services and tests remain required until their replacements pass.

## Quality runner (#1461, #1465)

After locked resolution, run `dart run packages/factory_cli/bin/factory.dart plan --local examples/adaptive_form`. A project key uses the registered repository and checks every fetch and push URL. Use `--local` for explicitly selected Flutter packages. A real `run` requires a clean trusted Git root. Keep reports outside the checkout. The tests in `packages/factory_quality` compare both JSON and exit status, exercise temporary repositories and run cancellation against a live subprocess.

Use `factory doctor` and `factory run softwarefactory` for the Dart workspace. The CLI now selects Dart for these commands and for the dashboard. Use `--reference` to compare with Python. Do not remove Python from an installed system.

Direct library calls follow the CLI default. For a registered `warp-factory` profile, `inspectCheckout`, `identifyCheckout`, `profilePlan`, `QualityEngine.check`, `simulateOrder`, `readOrderFile` and `Dashboard.open` select the Dart workspace. Pass `dartFactory: false` for reference comparisons. Existing Flutter and Dart project profiles keep their own commands. A Dart self-check cannot authorize a release. See the regression record.

### Compare the two quality runners

From `packages/factory_quality`, run `FACTORY_COMPARE_QUALITY=1 dart run test:test -r expanded` on a Linux host with the Flutter SDK, Git, the cached Flutter test dependencies and the Python reference environment. The normal suite compares frozen JSON and exit values, including package previews. The historical adaptive form expected only Flutter. Its current manifest explicitly adds `material_ui`.

For a Linux host with cached dependencies and no package index access, use the same SDK for both commands. Run from `packages/factory_quality` with the real Flutter binary on PATH.

```sh
FACTORY_COMPARE_QUALITY=1 \
FACTORY_COMPARE_OFFLINE_FLUTTER="$(command -v flutter)" \
dart test -r expanded test/live_reference_test.dart
```

This opt-in compiles a private Dart launcher for the two test processes. It sends dependency resolution to the local cache, preserves fatal analysis diagnostics and coverage collection, and refuses unrecognized Flutter invocations. It leaves the production CLI and shell environment unchanged. A missing cached dependency still fails the run.

The opt-in test creates one temporary Git checkout and separate report storage. Both CLIs run real formatting, analysis and coverage on the same revision. A zero threshold must pass. A 100 percent threshold must fail because the negative branch is uncovered. An untracked file must block execution. The comparison checks the full JSON after validating and removing only the variable step durations. The test removes the checkout and report directory.

The default quality plan runs Dart and Flutter. Keep the explicit reference switch available for compatibility checks while the wider migration remains open.

## Shelf and Drift (#1462)

Run from the root with a disposable profile. Use the existing production launchers for workflows outside this subset.

```bash
export FACTORY_STATE="$PWD/.factory/dart-trial"
dart run packages/factory_server/bin/factory_server.dart access init-admin tester
dart run packages/factory_server/bin/factory_server.dart serve --port 8766
```

The service reads the registered catalog, worker descriptions, CLI history and board. It supports login, account management, private board views, tasks, dependencies, milestone tokens, health, service status, backup creation and inventory. The private desktop mode processes JSON lines without binding a socket. Native SQLite is packaged with `dart build cli`. Serve only a trusted build directory. Use a separate profile while testing and stop other writers before importing a copy.

Version-zero profiles receive a migration backup before transactional changes. Newer, foreign and incomplete databases are rejected. Backups exclude sessions and pairing records. See Recovery below for rehearsal and desktop import. The operations contract, source repairs, providers and desktop workflows still need full end-to-end coverage. Do not switch production traffic to this server.

## Trial distributions (#1466)

Build only from a trusted checkout. The trial uses the subset above. A Linux build needs Docker Buildx, Flutter 3.50.4 and the matching Dart 3.14.4 launcher. From the root run the following commands.

```bash
flutter pub get --enforce-lockfile
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --no-pub --no-web-resources-cdn --release)
dart run tools/dart_distribution.dart container amd64
dart run tools/check_distribution.dart container amd64
```

For ARM64 substitute `arm64`. The build can run on x64. The runtime check needs a compatible host, a free loopback port 8765 and an isolated Docker daemon. CI transfers the image and compiled check to a native ARM runner. The check drops capabilities, sets a read-only root and uses a disposable profile for UID 10001. A persistent volume needs owner-only write access for that UID. Keep the port local. No production proxy, agents or provider credentials are included.

For Windows x64 install Flutter, Visual Studio with Desktop development with C++ and Inno Setup 6. Resolve the workspace and run `dart run tools/dart_distribution.dart windows`. Output under `.factory/dart-windows` includes the ZIP, installer and SHA256SUMS.txt. The hosted runner checks installation, reinstallation, shortcut, engine handshake and removal. The separate app ID and profile protect the default install. Clear FACTORY_STATE to avoid overriding the profile. Do not select a live database or distribute these builds as releases.

## GitHub and routing (#1463)

The operator's `github KEY` command and Shelf's POST /api/github share a read-only GraphQL query. On the server, enable only the intended project keys via FACTORY_GITHUB (comma-separated). Queries use a token file from FACTORY_GITHUB_TOKEN_FILE or the authenticated local gh CLI. The trial image has no gh CLI. A fresh preview with a matching ID, number and title and an explicit confirmation is required to create a local task. Role and project are checked again after the network request. No remote issue is changed.

The operator's `sync` checks the routing skill, factory allowlist and both triggers. Review the diff before using `sync --write`. The explicit `setup-labels KEY` command creates missing GitHub labels. Automated tests use a fake label client. No agent is launched by these commands.

## Analytics (#1465)

[Analytics fixture](contracts/analytics.json) records five report and usage pairs, a fixed UTC instant, the Python daily report and CSV at the baseline revision. The core suite reconstructs the files, checks the entire JSON structure and compares CSV including CRLF. Other cases cover daily, Monday and monthly boundaries, malformed evidence, currencies, scope and more than 100 reports. Use `factory analytics --unit week --format csv` or the authenticated POST /api/analytics endpoint. Unmeasured duration, cost or utilization remains null.

## Local board commands and knowledge (#1461, #1465)

The compiled operator dispatches `tasks`, `access` and the note commands `knowledge audit|sync|search|context` to the shared Dart engine. Set FACTORY_DART_BINARY to the absolute path of the factory_server binary from `dart build cli` in packages/factory_server. With no override the operator runs the workspace Dart source. Keep FACTORY_ROOT set when working outside the repository. Commands with direct local access to SQLite are separate from the desktop and HTTP interfaces. Local changes are audited as @local. Search uses the SQLite FTS5 index in memory with verified, source-bound notes. The checkout indexer and its hybrid and literal searches run in Dart.

The [task fixture](contracts/tasks.json) contains 25 sequential calls to the baseline task CLI against one fresh board. Run them in order. Only event creation timestamps are omitted. The replay compares exit codes, dependencies, revision conflicts, milestone digests and complete returned cards.

## Local orders and approvals (#1463)

POST /api/overview handles orderPreview, orderExport, orderRead, approvals and decide. It resolves a local checkout, verifies origin and commit, then rechecks the account in the board write transaction. Mandatory answers, review threads, predecessor completion, author identity and evidence constrain decisions. Reading or simulating an order runs no project command. Use `factory order read FILE --board` to check a local version and `factory order plan FILE` for the worker and test sequence. [Three recorded simulations](contracts/orders.json) cover factory, app and package profiles. An approval does not start agents, publish artifacts or change GitHub.

## Recovery (#1462)

An administrator can send probeBackup with the inventory file name and SHA-256 to POST /api/overview. The service copies only fixed data columns into a fresh trial database, compares the rows, validates foreign keys, accounts, views, task dependencies, milestones, issue links and signed-off order versions, then deletes the trial. A missing sidecar is accepted for legacy backups when the supplied hash matches.

Only the desktop pipe supports storage restore and import. Both require administrator access and explicit confirmation. An online copy captures committed WAL changes for an external database. A before-restore snapshot precedes the transaction that replaces the board. Active check leases block replacement. Sessions, failure counters and operational credentials are cleared. Sign in with an account from the restored database. Automatic desktop backups retain seven daily copies by default. FACTORY_DAILY_BUDGET_BYTES selects a byte budget that protects the newest confirmed daily copy and leaves manual and safety copies untouched.

Administrators connect web worktrees under Projects → Checkouts. The server stores them in web-checkouts.json in the profile. An operator-selected FACTORY_WEB_CHECKOUTS JSON file replaces that list and blocks changes from the browser. Only desktop mode consults the profile's checkouts.json and the local CLI registration.

The Flutter release output lives in `apps/factory_dashboard/build/dart-web`. Always pass `--output=build/dart-web` when building the trial. Vite still owns `apps/factory_dashboard/build/web`. Building either target must leave the other target intact. The Dart container acceptance test checks for the Flutter bootstrap, compiled application and absence of the legacy JavaScript entry point.

## Local Flutter checks (#1461, #1463)

POST /api/checks uses an administrator session and a registered Flutter checkout. Web execution additionally requires FACTORY_WEB_TOOLS=1. Use only trusted worktrees. Flutter tests can run project code. The built-in analyze, test, coverage and outdated modes use fixed arguments. Targeted reruns verify the diagnostic file and pass an anchored, escaped test name directly. The server checks Git origin, manifest and directory, serializes runs, filters child environments, and retains 50 results per project. Logs are bounded and redacted. This slice includes reruns and task creation. Automated source changes and editor integrations remain separate.

Run `dart run tools/check_flutter_engine.dart PATH_TO_FACTORY_SERVER` after building the server to exercise a disposable Flutter test over the desktop transport. It creates a new local repo and does not contact a project remote.

## CLI (#1463, #1465)

The desktop pipe and POST /api/overview share the session-bound project terminal. Set FACTORY_CLI to an absolute executable and optionally pin FACTORY_CLI_SHA256. The host chooses trusted projects separately for tools (FACTORY_CLI_TRUSTED) and generators (FACTORY_CLI_WRITE) using comma-separated project keys. Only enable trusted executables and checkouts. A generated preview uses a temporary folder. Explicit confirmation rechecks the checkout and configuration and publishes new Dart files with exclusive hard links. Filesystems without hard-link support reject the operation. Only outcome metadata goes into the persistent receipt.

Use `factory_server cli-contract demoexpenses "cli check --dry-run" --exit-code 64` to inspect arguments, effect and the diagnostic without executing a tool.

## Monitoring and benchmarks (#1463)

POST /api/monitor is administrator-only. The server reads the original web-monitor.sqlite3 and windows-monitor.sqlite3 profile databases separately. Timed and commit-triggered Flutter checks use the manual runner, its environment policy and the same 50-entry project history. Only a configured host runs opted-in schedules. The monitor polls every 30 seconds. A conditional update claims a due slot once across processes. Disabling a plan prevents subsequent steps. A benchmark requires a clean checkout pinned to one branch and commit for the entire series. Quota, duration and pass-rate warnings remain available after disabling the schedule.

## Committed sources (#1461, #1462)

Use `factory knowledge index KEY` to build a v1 index for a registered checkout and `factory knowledge status KEY` to compare its origin and commit. The operator also supports find and bundle. Only committed blobs from selected paths enter the index. Generated files, symbolic links, private key blocks and likely credential paths are excluded. Review a project's contents before sharing. Only projects named in FACTORY_KNOWLEDGE and visible to the signed-in user can supply hits to POST /api/knowledge. Sessions and scope are checked again after ranking.

[Search fixture](contracts/retrieval.json) contains the v1 Python index for the synthetic checkout from test_retrieval.py and twelve expected rankings. Its creation time is normalized. The Dart test substitutes the local fixture's HEAD and compares returned paths, lines, scores, text and generated links.

## Release drafts (#1463)

The operator's release prepare command requires a clean registered checkout, a strict ancestor and the complete ordered test plan with successful exit codes for the current HEAD. Flutter coverage counters must agree with the reported threshold. Draft exports must be new directories outside the project. The [release replay](contracts/release.json) compares the full legacy draft, including a build number and a comment after the version. Preparation never publishes a package.

## Campaigns and pilot decisions (#1463)

The operator plans dependency order, prepares an isolated Git worktree with a handoff specification and checks PR status. Only the local refresh and evidence commands fetch pilot details from GitHub. They verify the issue, specification and reviewed head. POST /api/pilots lists saved observations and stores scoped, revision-bound decisions. Approval does not merge a PR. The release proof requires the current manifest, approved specifications and reports, independent reviews and merges in dependency order. Observations expire after an hour.

The [pilot fixture](contracts/pilot.json) records the two-project Python flow using a fixed synthetic clock, mocked GitHub responses and synthetic successful reports. It tests decision bindings and ordering. It is not release evidence.

## Candidate verification (#1463)

The operator's release verify command checks the existing candidate format offline. It verifies the exact member set, hashes and head, requires the existing Vite resource list, rejects links and unsafe archive paths, and checks decompressed size and CRC without extracting files. Pass --template with a new path outside the candidate to record pending checks. --require-ready returns 2 until all five checks pass, including the current campaign proof. Trial Flutter images have their own acceptance checks. Their files do not satisfy the existing candidate format.

## Operator evidence (#1461)

The Dart operator runs matrix, nodes, stable, proof, environment and reproduce via the shared server package. Reproduction starts in preview mode. Only the exact recorded commit, tree or whitespace check may run. Candidate reports keep hardware, local, simulated and hosted evidence separate. Existing artifact manifests require Python version metadata. Environment capture probes the installed interpreter for its version when available.

## Local operations and paired nodes (#1463)

The Dart service accepts operations through POST /api/overview. Queue entries bind a task revision, order hash, approved head and both decisions. The queue checks the budget before execution and settles actual use. Process restart leaves interrupted work for review. Timeline updates use the existing cursor.

The operator's node profile, pair, heartbeat, claim, run, upload and stopped commands speak the existing POST /api/node protocol on loopback. Keep the token, receipt, project links and SQLite outbox in private state. Confirm the fingerprint independently and explicitly verify capabilities before assigning work. The runner checks out a private local clone and only performs the three fixed Git checks. It retries unacknowledged events. A missing result after start requires manual reconciliation. No public listener or remote command channel is needed.

## Evidence and comparisons (#1463)

The shared operations endpoint supports repeat plans, environment comparison, reproduction packages, stable decisions, test series, PR quality, GitHub Actions observations, campaign dependency views and the dated pilot record. A retry reuses only the successful prefix on the identical profile. Changes to the order, budget or environment invalidate the preview. Series imports reject conflicting run IDs in one transaction. PR quality and approval views use the same test groups. A recorded manual decision does not publish a release.

GitHub reads are restricted to enabled projects on the web. The service checks administrator access before contacting GitHub and again before storage. Reads select a single run attempt or PR, validate repository and head ownership, and discard sensitive annotations. Campaign views filter predecessors and task links by project access. The shipped historical observations are distinct from live acceptance evidence.

## Platform evidence (#1462)

Administrator requests to POST /api/overview with acceptance or importAcceptance read and validate the existing web and platform schemas. Separate state files hold web and desktop summaries. The platform SQLite store keeps all reports and uses the latest observation per revision, platform and mode. The test matrix separates local results, GitHub jobs and platform evidence. A Pi always requires hardware. The trial builder records a revision only from a clean Git checkout.

[Report replay](contracts/acceptance.json) uses the Python test samples with a repeated import and a later failure. These synthetic reports cannot establish release readiness.

## Pub security advisories (#1463)

Administrators can request a security refresh or inspect cached findings. The service downloads the fixed OSV Pub archive and compares registered checkout lockfiles locally. It skips nonpublic package sources, distinguishes direct from transitive dependencies and exposes warnings to administrators. The ZIP cache expires after a day. Missing feeds, unsupported ranges and unreadable manifests fail closed for security upgrades. The [fixture](contracts/security.json) contains synthetic public package metadata and an advisory ZIP from the legacy tests.

## Reviewed package updates (#1463)

The package catalog reads direct dependencies, current versions and matching outdated reports. Only an administrator with local tools enabled can request a preview. The engine copies tracked files from a clean registered checkout into a new temporary directory, upgrades one named dependency, analyzes it and runs the tests. A candidate lasts 15 minutes. Only its session may confirm. The engine checks the original branch, commit and lockfile again and uses offline synchronization after replacement. Security updates require a fresh advisory index before rehearsal and again before replacement.

The optional Linux regression requires cached vm_service 15.3.0 and 15.4.0. In packages/factory_server run FACTORY_PUB_FIXTURE=1 dart test test/dependencies_test.dart.

## Project overview and setup (#1462)

The status, refresh and quality requests show role-scoped Flutter projects and reports. The quality view excludes targeted reruns and omits scores when the evidence is stale, incomplete, dirty or split across revisions. GitHub counts use independent totals for configured repositories. A failed refresh marks existing values stale. Desktop enrollment uses the local GitHub CLI or Windows Credential Manager. Live provider acceptance is pending. The administrator setup check tests the profile and board, SDK paths, bounded cache inventory and available integrations without starting an external command or returning local paths.

## Release builds and publication controls (#1463)

The release service plans from a clean linked checkout and its highest merged stable tag. Version edits and builds require a current plan fingerprint. Builds copy tracked sources to a disposable directory, check dependencies, analyze, run tests with fresh coverage and package the selected platform. The desktop and web dashboards use the same release actions. A scoped administrator can retrieve a recorded artifact only while its project is linked and its digest matches. Proofs contain lock hashes and package versions.

Publication is a separate confirmed action. The service revalidates the session, checkout and file before writing. It checks GitHub ownership, repository identity, push rights, commit and tag availability. It verifies the returned draft and uploaded digest before creating a new tag, then verifies that tag before publishing. Failed or uncertain attempts may leave a draft or tag for manual review. No automatic retry or tag overwrite is allowed. Live GitHub publication has not been exercised.

## Project analysis (#1463)

The Shelf operations handler supplies reports0 through reports9. The shared factory_reports package owns phases 101 through 200, their titles, input names and evaluation rules. It receives a project-scoped snapshot from the server. Each card exposes the factory.analysis.v1 export and keeps the 40-item preview. Missing inputs and incomplete checks are explicit. Source tree reports use the approved checkout and pinned Git objects. They do not execute project code. The order contract in factory_core is used both when writing an order and when verifying stored evidence.

Run dart test in extensions/factory_reports for the captured examples. The orders suite in packages/factory_server covers permissions, storage, Git and exports.

## Worker handoffs (#1463)

Pages 71–75 support versioned source selection, per-role UTF-8 limits, mandatory question resolution, handoff history and routing comparison. Use the operator for offline checks.

- `factory sources FILE CHECKOUT` checks the repository and recomputes source ranges from the selected commit.
- `factory handoff FILE` checks evidence and independent actors through review. It exits with code 2 on an incomplete or invalid transfer.
- `factory routing EXPECTED ACTUAL` lists changed reference cases and identifies removed review steps.

## Device tests (#1463)

Page 76 stores pseudonymous equipment records scoped to the current project. Refresh device and machine status within five minutes and reserve equipment before requesting a combination on page 77. An offline or unauthorized profile needs fresh status and administrator confirmation after cleanup. The operator reads the local Flutter device index with `factory device profile INDEX compact --authorized`. Only share the resulting JSON, never serial numbers or the local alias key.

The dashboard exports a request for a selected test. The local operator explicitly chooses an isolated device with `factory device run REQUEST CHECKOUT --approved-isolated-test-device DEVICE`. The command runs Flutter project code on the selected device. Use only a trusted checkout. It must be clean, at the approved commit and contain the tracked test. Import the JSON result with the same account. Stop local execution before recording a cancellation.

## Flutter visual checks and performance (#1463)

Page 78 accepts ordered lossless PNG parts from `factory golden PNG COMMIT WIDGET RENDERER FONT`. The operator emits one JSON object per line. Each baseline confirmation is bound to the current image, previous baseline and commit. Page 79 records automatic layout findings, keyboard checks and screen reader observations separately for all 16 profiles. Repeated task creation is idempotent.

Page 80 compares like-for-like profiles and omits the warmup from summary statistics. On an approved isolated Android device, `factory android-sample COMPONENT COMMIT MODE ALIAS SCENARIO --approved-test-device DEVICE --samples 5` stops and restarts the selected application on every sample. Pass a local alias for reporting. Missing readings leave that metric open.

## Package and API inspection (#1463)

Page 81 discovers package relations among visible verified checkouts. Local paths and remote dependency locations are omitted. Use `factory package-links EXPORT --project KEY` to filter an exported report. Repeat the flag to include more projects.

Page 82 compares the public entry point and local exports at two revisions. Run `factory api-diff CHECKOUT LIBRARY FROM TO` with a library under lib and two full commit IDs. Check the notes for ambiguous exports and unsupported declarations. The schema 2 inventory is a conservative source scan.

## Consumer and SDK trials (#1463)

Pages 83–85 import evidence and plan changes in dependent applications. Both local commands run project code. Use only trusted checkouts and SDKs.

- `factory consumer-trial PLAN CONSUMER PROVIDER --trusted` runs offline package resolution and tests for the original dependency and then for a local path override. Each run uses fresh independent Git clones. Original manifests, lock files and overrides are checked again on exit.
- `factory sdk-matrix CHECKOUT SDK SDK --versions MIN REF TARGET --trusted` checks the installed versions and runs resolution, analysis and tests on two temporary copies. Use `--preflight` for versions alone and `--parallel` only with separate installations. Select a member with `--directory` or add a Flutter web build with `--web`.

### Comparing members of one workspace

Use the repository root as the checkout. The operator creates a fresh worktree and a separate Pub cache for each SDK. Workspace members use the lock of the owning workspace. A standalone Flutter example uses its own lock. A failed resolution has no package inventory. The report identifies the directory so that importing two members at the same commit retains both comparisons in the shared web and desktop panel.

```sh
factory sdk-matrix "$PWD" "$REF/bin/flutter" "$NEXT/bin/flutter" --versions 3.47.0 3.50.3 3.50.4 --trusted --directory examples/widget_gallery --web --preflight
factory sdk-matrix "$PWD" "$REF/bin/flutter" "$NEXT/bin/flutter" --versions 3.47.0 3.50.3 3.50.4 --trusted --directory examples/widget_gallery --web
factory sdk-matrix "$PWD" "$REF/bin/dart" "$NEXT/bin/dart" --versions 3.13.0 3.14.3 3.14.4 --trusted --directory packages/factory_core
```

Set `REF` and `NEXT` to separately installed SDK roots. Prepopulate the local package cache. Run with `--trusted` only after reviewing the code. The minimum, reference and candidate versions are positional. A missing SDK stops the run before project execution. Import the JSON in **84 · SDK-Matrix** on the linked project at the same commit. Check the directory, first different or failed step, and dependency changes. Repeat after changing HEAD.

At 1c15d95, the [Flutter gallery](contracts/sdk-gallery-2026-12-24.json) passed resolution, analysis, tests and a web build with both SDKs. The [Dart package](contracts/sdk-core-2026-12-24.json) passed resolution, analysis and tests on both. Both runs retained the same dependency versions and lock digest within each pair. The gallery minimum is the chosen comparison policy. The core minimum follows the root workspace constraint. There was no global channel change.

A migration preview needs the current consumer and provider commits, a passing candidate for every consumer, API changes, an acyclic order and rollback information. Confirmation creates local tasks once. It does not publish packages.

### Shared checkout API migration (#701)

Two applications depend on `factory_core` in the Pub workspace. The operator CLI uses `identifyDartCheckout` for registration and analysis. The Shelf server uses the same API before indexing a checkout or staging campaign work. The previous API remains available for reference evidence. Both paths still check the checkout root and every Git origin. The scoped Dart inventory rejects linked test roots, including dangling links.

| Application | Before at `1c15d95` | With the shared API |
| --- | --- | --- |
| Operator CLI | Registration counted 82 Python test files. Analysis counted 188 Dart test files for the same checkout. | Both commands reported 188 Dart test files and the same HEAD. |
| Shelf | The index accepted a linked test root. The new negative test failed before the change. | Indexing refused the link without writing output. Removing it allowed the verified rebuild. |

Reproduce on a trusted checkout with a disposable `FACTORY_STATE`. Run `factory projects add softwarefactory CHECKOUT` and `factory analyze softwarefactory` and compare the `head` and `tests` fields. From `packages/factory_server`, run `dart test test/retrieval_test.dart test/campaign_test.dart`. The clients share the server result and error handling. Native Windows symlink creation requires a suitable host.

For rollback, revert the consumer and provider change as one unit and resolve the previous lock offline. No database or package publication is involved. A separate clone of `1c15d95` reproduced both prior CLI counts and passed the original 12 server tests. The candidate passed the expanded 13 server tests and 50 core tests. Keep independent review for the separate breaking-change campaign under #141.

## Review responsibility (#1463)

Pages 86–90 use enabled accounts assigned to the project. Assignment considers the longest matching area and current delegation. A required unresolved thread blocks the order decision. Only documentation and recommendations accept temporary exceptions, which need independent confirmation. The dashboard rechecks permissions on each read. Use `factory waiver FILE` to check the expiry date of an export. It cannot grant an exception.

## Service history (#1463)

Administrators use page 91 to define availability targets over completed UTC days and page 92 to manage incidents. Internal notes, draft text and public messages stay separate. Publishing requires the current revision and an explicit confirmation. Closing an incident creates a follow-up task. The local status database stores one sample per minute and component with a rolling 90-day history.

## Storage, profile transfer and recovery (#1463)

Page 93 requires an administrator to preview evidence cleanup. Confirmation expires after five minutes. It rechecks active jobs, live references, links, age and file identity. Page 94 and `factory profile-transfer BOARD NEW_DIRECTORY [--status DATABASE]` rehearse recovery into a new directory. Check the exported data before moving it. This excludes accounts, sessions, checkout links, private views, approvals and job queues. Keep the original databases and a verified backup. Page 95 and `factory recovery-drill` use disposable profiles to exercise interrupted work, unacknowledged results, API unavailability and a full SQLite database.

## Project onboarding (#1463)

Page 96 discovers packages at the approved commit and saves the administrator's confirmed test profile. Run `factory onboard CHECKOUT OWNER/NAME` to scan from the command line. Supply `--key KEY --scope DESCRIPTION` and, for multiple packages, `--manifest PATH` for the registry preview. Supply its token with `--confirm SHA` to apply the addition. Only use `--trusted-test` on reviewed code. It runs offline resolution and tests in a detached copy with the caller's OS permissions.

## Flutter and package pilots (#1463)

Page 97 binds the current app order to device coverage, golden images, performance measurements, accessibility records, worker handoffs and an independent reviewer. Observations can describe incomplete trials. Page 98 requires two distinct consumers, comparable SDK runs, an API change and a migration plan. Each checkout needs an independent review of its latest work order at its current revision. A stale record cannot approve a changed project.

## Operator handover and phase review (#1463)

Page 99 links the pinned handbook, filters troubleshooting steps by platform and flags dated instructions. Two different accounts document the current result for each of the seven handover steps. On page 100 an administrator can load the phase 61–99 evidence file and document a decision. Run `factory acceptance COMMIT FILE` for the same read-only report. Exit 1 signals unresolved evidence. The report checks submitted claims and leaves publication, GitHub issues and production data untouched.

## PR reconciliation and rehearsal review (#1463)

Only administrators with project read access can request a PR snapshot. The server checks the repository and takes two matching snapshots around the check-run query. It reports duplicate, incomplete or pending results without granting merge permission. Project portfolio counts follow the caller's scope. Rehearsal decisions need a second account, the exact bundle checksum and the current checkout. Viewers see only whether a package is current.

The queue and ten related panels link to the corresponding steps in the pinned operations handbook.

## Issue evidence and review history (#1463)

The eight acceptance pages retain 539 criteria sets and five versions per phase. The evidence page for phases 208–500 retains ten versions per phase and assigns a review priority to each open item. Accounts must be distinct. The combined phase overview includes 819 entries, reports only status and issue metadata and never infers verification from issue closure. Phase 208–220 evidence remains separate from that overview. Laboratory examples cannot create a review.

## Candidate decisions (#1463)

Use `factory release-review INPUT --commit SHA` to validate a candidate report offline. The dashboard decision checks the recorded criteria, guide blobs, current roles, risk ownership, comparable costs, rehearsal checksum and actual platform reports. Explicit scope needs a justification and coverage across the nine stages. Changes after endorsement can invalidate the assessment. Release, stop and rework are recorded locally without triggering any publication.

## Local acceptance trials (#1463)

Run `factory trial PHASE --example` and supply a populated copy through `factory trial PHASE --input FILE`. The 46 installed tests cover phases 541–1000. The CLI validates nested fields, duplicate keys, numeric types and the 256 KiB limit. Exit 1 indicates failed checks. Inputs and results stay local and never create a review.

## Pinned reference checks (#1463)

The `factory reference` commands support local manifest inspection, four-project plan review, a checksum-verified pub mirror, preflight capture and cross-host checking. Run `reference sources DIR --offline` to validate an existing archive. A new capture requires a fresh output path and never starts a build. The report retains the legacy `python` key as null and includes the actual `dart` version. The bundled plan has unassigned owners. Source and SDK gaps must remain visible.

## Project template previews (#1463)

The starters page reads up to 64 template folders for a project. It checks paths, sizes, links, licenses, version syntax and platform lists. Operators store designs per account and template digest. The identifier check examines visible projects and literal Android and iOS declarations. File previews compare the rendered bytes to a confirmed checkout. Neither preview runs code supplied by a template.

## Large checkout indexing (#1461)

Use `factory knowledge index softwarefactory --compact --partitioned` in the Dart trial profile. Version 2 trains source and Markdown separately, then ranks normalized matches from both groups under one result limit. Each group enforces 4,000,000 bytes, 1,000 files and 5,000 sections. Both are published in one private file only after revalidating the origin and commit. Source filtering and the single-file limit are unchanged.

The default command still reads and writes version 1. A version 2 index is for Dart clients only. Keep the legacy state separate. Ranking can differ between a partitioned model and a single model because word frequencies and contexts are computed per group.

## Flutter starter generation (#1463)

Configure FACTORY_FLUTTER_SDK and FACTORY_STARTER_ROOT with absolute, trusted paths and optionally pin FACTORY_FLUTTER_REVISION. An administrator can preview a saved plan, inspect file hashes, compare reproducible and machine-local outputs, discard the stage or transfer it once into a new package directory. The preview is bound to the project and admin session for 30 minutes. Use a private output root. No tool or target path can be supplied by a form.

## Architecture, navigation and design evaluations (#1463)

Run `factory lab PHASE` with phases 221–250 for the published sample, add `--example` for the raw input or pass a JSON file for a local calculation. In Operations only an operator or administrator can evaluate data. Samples are temporary. Saving rechecks the digest of the submitted fields and project and retains ten distinct results per phase. Source declarations and Android XML are parsed locally. No checkout or network access is required.

## Committed Flutter package scan (#1463)

Choose Testing the Flutter project and supply a pubspec.yaml inside a linked checkout. The reports use only pinned regular blobs, without executing the checkout or dereferencing external API documents. Bounds are 200 selected files, 262144 bytes per file and 4000000 bytes per package. A non-Dart change, skipped file or empty impact set selects every test conservatively. Inspect source locations, platform declarations, import cycles, API resolution, ARB gaps, version inventory and export warnings.

## Accessibility and translation checks (#1463)

Phases 251–270 in `factory lab` and the dashboard inspect semantics, focus, contrast and reader evidence, plus ARB literals, placeholders, plurals, locale formats and returned translations. Golden comparison and focus inspection use the same RGBA difference bounds. The timezone database is bundled for UTC, Berlin and New York. Screen reader reports still need observations from actual devices.

## Storage, offline and API exercises (#1463)

`factory schema-snapshot DATABASE` reads the SQLite user version and table and index definitions under a read-only transaction. Keep this output local if the schema contains sensitive literals. Phases 271–300 compare schema evidence, exercise real in-memory SQLite data, simulate delivery and offline conflict policies and inspect local API compatibility. Deterministic legacy seeds apply only to synthetic datasets and network simulations.

## Test selection, image diagnostics and performance (#1463)

Phases 301–330 in `factory lab` and the dashboard derive test selection from changed files, coverage and complete historical comparisons. They also prepare reproducible dates, randomized order, exclusive resource scheduling, shards, bounded image redaction, geometry and timing comparisons, and performance budgets with profile checks. Manual approval records remain tied to the exact image identity.

## Mobile, web and desktop inventory (#1463)

Phases 331–360 compare Android, Apple, web and desktop observations. The command `factory platform android ROOT` inventories Gradle configuration. Use `factory platform xcode` on macOS, `factory platform xcarchive ROOT` for local XML and binary property lists or `factory platform bundle BUNDLETOOL.jar APP.aab --trusted` only with a trusted validation tool. These tool invocations are confined to the CLI. Dashboard forms only evaluate their supplied evidence.

## Channels, packages, documentation and supply chain evidence (#1463)

Phases 361–400 check typed platform messages, permission and stream lifecycles, workspace paths, resolution records, documentation quality, package contents, redaction, component manifests, provenance and signed evidence. Verification uses Ed25519 in the Dart cryptography library and an independently supplied trust map. A local lab result grants no publication authority.

## Signed offline delivery (#1463)

`factory tool-digest FILE VERSION SOURCE` hashes a local tool. `factory deliver ROOT MANIFEST SIGNATURE KEYRING IDENTITY COMMIT NEW_ZIP` verifies raw signed bytes with an independent Ed25519 keyring, then enforces expiry, exact commit and signer, grouping, source containment, filename and collision rules and per-file digests. It verifies ZIP members before an exclusive move on the destination filesystem. No upload is performed. Keep the source, trust store and staging parent under local operator control.

## Product acceptance, agent boundaries and isolation (#1463)

Phases 401–430 in `factory lab` and Operations check product goals, acceptance gaps, fixture approvals, source budgets, agent privileges, reviewer identity, resource limits, allowed mounts, cache identity, overlaps and independent rebuilds. The Gherkin proposal deliberately preserves the legacy unready draft until its project fixture is bound. This draft grants no acceptance.

## PR reconciliation, staged rollout and store review (#1463)

Phases 431–460 compare PR bases and revisions, order dependent PRs, detect rollout stops and filter private screenshots. `factory stage-draft bundle ROOT PLAN NEW_ZIP` takes a JSON object with approved path-to-digest entries under `approved`, `expires` and `instructions`. `factory stage-draft store ROOT PLAN NEW_ZIP` takes an array of store, locale, relative path, digest and approval tuples. Both create unsigned review archives locally and check every staged member. Only `deliver` accepts a separately signed manifest.

## Operational lab, portfolio, restoration and phase 500 (#1463)

Phases 461–500 complete the 280 input-only lab evaluations for the CLI and both dashboard transports. They include scrubbed incident analysis, project capacity, recovery selection, stale receipts and a phase board that blocks approval of incomplete evidence. `factory restore-copy SQLITE NEW_DIRECTORY` creates a **private full copy** with SQLite backup and integrity checks including committed WAL data. This copy contains the original sensitive records. Keep it private and use profile-transfer for filtered moves. `factory process-drill` verifies detection of an incomplete write using two processes.

## Interrupted sync and revision conflicts (#1463)

Run `factory sync-drill` to exercise a private Shelf loopback service, two offline clients and a restored profile. The exercise loses a response after commit, retries the same token from the backup and keeps the conflicting edit in its local queue. It never uses the operator's database or account.

## Trusted local SDK trials (#1463)

`factory lab-run REPO COMMIT SDK [--target checks|web|wasm|linux|windows|macos|ios|apk] [--package DIR] [--integration DEVICE] [--timeout SECONDS] [--patch FILE ...] --trusted` checks a detached commit in a separate object store. The SDK argument names the Flutter launcher. Outputs contain SDK metadata, step status, log digests, lockfile and target artifact hashes. Patches are applied only in the copy. `factory package-probe ROOT SDK minimum|generate|docs|snippets|dry|example --trusted` uses a local Dart or Flutter launcher on a copy including untracked sources. It reports changed paths and bounded, masked logs. Both commands can execute project code with the caller's rights. Use trusted inputs and test devices only. Neither command is exposed to dashboard users.

## Local browser regression probe (#1463)

`dart run packages/factory_browser/bin/probe.dart BUILD NEW_REPORT --ready SELECTOR [--browser chromium|firefox|webkit] [--baseline PRIOR_REPORT] [--executable BROWSER]` drives trusted local builds with the native Dart Playwright port. Configure an installed browser executable or run `dart run playwright install firefox webkit` from `packages/factory_browser`. No Node or Python driver is needed. The report includes focus traversal, overflow, errors, request sizes, fingerprints and exclusive pixel bounds. A regression returns 1. Invalid references and setup errors return 2. Keep the reports separate from the served tree.

## Operations response contract (#1465)

The fixture in `packages/factory_server/test/fixtures/operations.json` records the ordered Python desktop sections and the canonical SHA-256 of each default card list. It uses `tests/test_phase52.py` Fixture.setUp with the admin account, one task, no queued jobs and a single empty test commit. Both Git dates are 2026-03-01T00:00:00+00:00. The fixture uses no external account or real project data.

For each page, decode valid JSON exports before comparing cards. Normalize the measured free bytes in p93, recorded times in p93, reports and phase summaries, and the host-specific environment profile. First check the host OS, tool fields, environment checksum and every corresponding display line. Preserve all remaining values, list order, form defaults, action bindings and text. This covers the initial response. Mutating actions and populated histories have their own tests. The Dart regression also checks operator and viewer navigation restrictions.

## Additive Flutter features and reversible patches (#1463)

Use `factory feature-kit ROOT TERM [--profile feature|module] [--apply]` to preview or add the Riverpod repository, page, widget test, GoRouter suggestion and localization keys. A source, translation or proposal conflict blocks the batch. `factory feature-patch ROOT TERM ISSUE NEW_DIRECTORY [--edits FILE]` prepares an issue-bound patch from HEAD, applies it to a second independent clone and verifies the tree and clean rollback before publishing externally to the supplied directory. The optional JSON maps generated Dart files to replacement text. Review patches before use.

## First-use training and recovery (#1463)

`factory first-run NEW_DIRECTORY [--project KEY]` publishes an isolated two-card training board without credentials. Select an available project. Existing targets are refused. The local desktop pipe and the rehearsal share a single-session dispatcher. Only this private desktop adapter advertises local tools on the initial authentication challenge.

## First use in the web dashboard (#1464)

Web administrators can open the same introductory card and Setup view as desktop users. The web check lists server results and separate browser checks for the session, file reads and downloads. It rejects a Windows report on web, and a server report on desktop. Diagnostic downloads include identifiers, status codes, host and timestamp only. Local database replacement, checkout and provider controls remain desktop-only. Web administrators can use the separate backup rehearsal panel.

After building Flutter into `apps/factory_dashboard/build/dart-web`, run `dart run packages/factory_browser/bin/fresh_profile.dart` at the workspace root with FACTORY_CHROMIUM set to an installed executable. The check creates a throwaway board and loopback Shelf server, signs in from fresh contexts at widths 1360 and 390, and opens the equipment check. Its credential stays inside the test process and the local loopback connection.

## Portable trial evidence (#1463)

After the Flutter web build, run `dart run packages/factory_browser/bin/rehearsal.dart run --commit COMMIT --sdk FLUTTER_SDK --out NEW_ZIP` from the workspace. Use an installed Chromium via FACTORY_CHROMIUM. Package resolution is offline by default. `--online` enables Flutter pub access. The trial creates temporary profiles, checks restore and runner state after restart, opens both browser widths and tests a generated Notes app before and after the archive feature. Two consumers migrate a local path dependency. Verify the archive using `dart run packages/factory_browser/bin/rehearsal.dart verify --commit COMMIT --out ZIP --sha256 EXPECTED` with an independently received digest. The archive is evidence for review and grants no release permission.

## Desktop check history before linking (#1462)

The checks status endpoint reads a registered project’s local history before a checkout is linked. This exception is restricted to desktop administrators. Mutations, editor requests and web access retain their existing checkout controls.

## Fresh Flutter profile input (#1464)

The browser smoke test waits for Flutter’s focused input, inserts one complete value per field and checks delivery before submitting. Failure diagnostics include viewport and response status codes for three allowlisted API paths. No field contents, response bodies or credentials are logged.

## Windows build orchestration (#1466)

The three PowerShell entry points forward to a dependency-free Dart bootstrap and shared build tools. Both package variants check the window owner, visibility and database creation using an isolated profile. Trial installation tests cover reinstall, persistent credentials and tasks, logout and preservation of the database on uninstall. The compatibility build still stages the Python engine. Publication validates the expected tag, revision, RC version, release notes and both artifact hashes before invoking GitHub CLI.

## Platform measurement schema (#1466)

Both the measurement tools and the acceptance dashboard now share the versioned schema and ordered steps in factory_core. Timings use a monotonic clock. An exception marks the current step failed, the remaining steps skipped and the raw exception stays out of the report. CI compiles the CLI into the ignored build directory to preserve revision checks.

## Windows installation measurements (#1466)

The Dart installer probe checks registry identity, release version, CLI bridge, real Flutter execution, backup integrity, restart, sign-in and retained history. Hosted setup requires a fresh GitHub-hosted Windows runner. The separate interactive observer leaves installation and removal to the operator.

## Dart container persistence and public assets (#1466)

From a clean checkout, build the release Flutter dashboard in `build/dart-web` and run `dart run tools/container_acceptance.dart web-amd64 --mode vm` on a local default Linux Docker context. The command rebuilds the Dart image, prepares a disposable volume via a private offline pipe, verifies anonymous and authenticated responses, then removes and recreates the container. Every listed asset is checked against the revision-bound version manifest. Use `pi-arm64 --mode hardware` only on a Raspberry Pi with a native ARM64 daemon. Emulation is recorded separately. Reports go to `.factory/dart-platform`.

## Offline publication workflow regression (#1465)

The two Windows publication regressions moved from Python to Dart. The Linux test reads the hosted command from the workflow, runs it in a sparse temporary checkout with a local argument recorder in place of GitHub CLI, and verifies that a corrupt installer, foreign repository or pull request ref never reaches publication. Both migration and quality CI execute the tools tests.

## Browser backup trials and acceptance imports (#1464)

Flutter web now exposes the existing backup and acceptance panels to administrators. The chooser reads one local JSON file up to 32 KiB using a byte buffer, rejects malformed UTF-8 before transport, and keeps the replacement confirmation for web reports. Browsers without file support retain read-only report access. Native file selection and the shared design remain in place.

## Release source inventory (#1467)

Run `dart run tools/migration_audit.dart` to list remaining language groups and runtime review locations. `--json` prints the tracked file paths. `--require-dart-only` exits nonzero while any candidate remains. This conservative audit includes supported external project types and technical labels, so inspect individual matches. Keep parity testing and platform acceptance separate.

## Portable argument recorder (#1465)

The offline publisher test compiles a private Dart recorder into its temporary directory. It records an argv array and treats spaces in each argument as data. It has no provider dependencies.

## Changing test inventories and loaded runners (#1465)

The plan contract compares the live count of top-level Python test modules with the checkout before comparing the captured baseline. Operation tests supply the node client's existing load option to request a free slot deterministically. Production overload detection remains enabled.

## Same browser contracts on Shelf (#1465)

Build the retained client with npm ci and npm run build under apps/web. From the repository root run `dart run packages/factory_browser/bin/compatibility.dart chromium` with no operator environment. The harness binds a private Shelf port, creates scoped profiles and an empty Git repository, and supplies two offline issue previews. Web acceptance runs the same Playwright cases against both backends. Scheduled worker completion is polled through the existing status button.

## Dart browser launchers (#1465)

`npm run test:all` starts the three reference suites through the SDK-only `tools/reference_browsers.dart`. The retained rehearsal delegates the browser step to `packages/factory_browser/bin/legacy_profile.dart` with the locally generated credential on stdin. Prepare the Pub workspace and select Chromium with FACTORY_CHROMIUM when needed. Trial verification checks the digest of the new source in both implementations.

## Versioned Flutter web rehearsals (#1463)

`factory web-rehearsal BUILD --base /demo/` serves an in-memory build on IPv4 loopback. Missing extensionless HTML navigations fall back to the shell only inside the mount. WebVersions checks every SHA-256 entry before switching, retains one rollback point and answers conditional GETs. Use trusted builds only.

## Paired Flutter web builds (#1463)

`factory web-pair ROOT NEW_DIRECTORY FLUTTER --base /demo/ --profile --trusted` builds JavaScript and WebAssembly from two independent checkouts at the same commit, resolves packages offline, checks each entry point and verifies the written assets before exposing either target. Omit `--profile` for release. Pass the executable path for FLUTTER. Builds run with your privileges and require a trusted project and SDK.

## Three-engine update journeys (#1463)

Use `dart run packages/factory_browser/bin/journey.dart BEFORE AFTER PLAN.json` with trusted web builds. Each engine starts two independent contexts. Only the ephemeral server may receive HTTP requests, WebSockets and service workers are blocked. The runner reports missing browsers, compares nonempty focus sequences and checks storage isolation, deep reload, optional offline notice and retained storage after a verified update.

## Flutter web acceptance (#1465)

The [default v2 report](local-acceptance.md#importable-flutter-report) measures the compiled Flutter application and Dart containers. It records the actual Flutter and Dart SDKs. The importer validates the v1 and v2 tool sets separately and continues to reject incomplete or stale results. A v2 browser result covers transport, public status, offline GitHub issue import, planning and task entry. The 30 named React reference cases remain available as a separate comparison.

## Local v1 web acceptance in Dart (#1463)

`dart run tools/web_acceptance.dart --react [--out NEW_FILE] [--skip-browsers] [--skip-docker]` checks the checkout at both ends, collects tool versions and runs the seven v1 checks. HTTP and browser checks use the reference client on Shelf. Container checks build the separate reference image without pushing or exposing ports. Reports are verified before atomic publication. Codes 0, 1 and 2 mean passed, failed and incomplete respectively. Use the independent platform workflow for Flutter distribution evidence.

## Administrator web terminal (#1464)

Flutter web exposes the existing CLI dialog in the header for administrators. Capabilities come from the server. Changing projects or reloading clears previous output, command suggestions and readiness before the response arrives. The server continues to check role, session, repository, executable and allowed action. The disabled web session explains server configuration.

## Public status and accessible history (#1464)

Direct /status and /#/status visits create only the public status route. Keep the existing Flutter theme and status summaries. The 7, 30 and 90 day options recompute weighted availability in UTC. Arrow keys, Home and End select dates. Component and open-only filters retain unresolved incidents from earlier periods.

## Analyzer comparison on local exports (#1461)

`factory analyzer-diff BASE.json HEAD.json` matches repeated diagnostics individually, resolves file paths against the supplied workspace and orders changed lines first. Source positions count UTF-16 code units. The JSON report omits source text and diagnostic messages. Malformed exports return exit code 2.

## Approved Android device observation (#1463)

Run `factory device adb-profile --approved-test-device SERIAL --screen compact` on the ADB host. Only the chosen serial is addressed. A successful connection check precedes the two property reads. The existing private device key stabilizes the alias. Emulators omit performance testing.

## Translation, direction and locale audit (#1463)

`factory arb-review FILE` checks Flutter package templates, fallbacks, plural forms and placeholder declarations and usage. Optional direction samples produce Unicode scalar offsets and icon findings. Amounts use decimal half-up rounding and the lab keeps its ties-to-even rule.

## Synchronize Flutter browser editors (#1464)

The isolated browser test requires three consecutive reads of each focused login value. It can restore a value cleared on initial focus at most twice and fails on unexpected content. The login request is submitted once. Diagnostics identify the field only.

## Hosted compatibility report (#1466)

The Dart web acceptance report workflow runs the seven v1 checks in a single Ubuntu job on changes to the report runner or its harness. The JSON artifact identifies the actual checkout. The two reference containers exercise the retained stack. The ARM image uses QEMU. Native Dart packaging has a separate workflow.

## Journey approvals, cross-platform comparisons and isolated test data (#1463)

Run `factory journey-criteria FILE`, `factory journey-parity FILE` or `factory route-replay FILE` on local JSON. The approval digest binds the full step including examples. Only current results count. The Dart `exerciseJourneys` API starts up to eight loopback endpoints with independent bearer keys, exact hosts and counters. Logout removes private paths from every tab.

## Flutter theme, accessibility and performance review (#1463)

`factory theme-tokens FILE` generates the existing Dart theme and CSS, computes the revision, checks contrast in both modes and follows token consumers. `factory semantics-review FILE` replaces node ids with indices and omits labels and field values. `factory frame-budgets FILE` compares cold and warm runs by device, scenario, refresh rate and revision.

## OpenAPI compatibility and verified Dart client generation (#1463)

`factory api-compatibility FILE` compares schema field types, nullability, required fields and enum removals by consumer, marks unresolved references and checks duplicate operations. `factory generate-dart-client SPEC TRUSTED_JAR NEW_DIR --version VERSION --sha SHA256 [--baseline DIR]` runs a pinned local Java generator twice. The output must match and contain a Dart library. It is installed only in a new directory. Use a trusted tool and specification.

## Operational evidence, GitHub review status and worker plans (#1463)

The local commands `component-status`, `error-groups`, `github-review-state`, `integration-waves` and `worker-scope` accept a JSON file. They calculate monitored coverage and approved public messages, anonymized error signatures, head-specific checks, non-overlapping work and role limits. Worker sources are never executable. Review output does not approve any action.

## Committed project intake and scoped worker files (#1463)

`factory intake ROOT` inventories committed package owners, entry points and build files, compares an optional second checkout and can emit a single final-newline patch. `workspace-review ROOT PLAN` reports local checkout protections and routes conflicts to the narrowest owner. `worker-bundle ROOT PLAN NEW_DIR --approved SHA256` installs approved binary-safe Git blobs outside the checkout with size and time limits. Keystores are excluded alongside the original secret paths.

## Flutter test selection, golden regions and rollout reviews (#1463)

Use `flutter-selection`, `library-map`, `suite-stability`, `layout-session`, `device-reservations`, `golden-regions` or `staged-distribution` with one JSON file. The commands evaluate recorded evidence only. Keep full-suite fallback for uncertain test selection, explicit device cleanup, independent golden approval, timed rollout stops and verification of the previous schema reader.

## Compiled report command contracts (#1465)

`dart run tools/check_review_commands.dart CLI SERVER` runs all captured API, journey, design, operations and test-review reports through compiled binaries from a temporary directory. Python is configured to a nonexistent path for this check. CI exercises the same command after compilation on Linux, Windows and macOS.

## Isolated candidate combinations, binary golden patches and editor positions (#1461)

`factory candidate-clones ROOT BASE HEAD...` combines local commits in temporary clones with their remotes removed. Only add `--test` for trusted Flutter code. `golden-patch ROOT NEW_PATCH PNG...` exports selected tracked golden files to a new external patch. `open-diagnostic ROOT REPORT` checks the current revision, clean checkout, tracked source and UTF-16 position before printing it. Opening a supported editor requires `--editor`.

## Locked Flutter toolchains and isolated parallel builds (#1461)

Use `factory toolchain --sdk ORIGIN=ABS_PATH --lock FILE --cache DIR A B` on two trusted checkouts. Add `--host-origins FILE` to restrict the approved origins by platform. The first call creates the lock and prints distinct Pub cache paths. Prepare the caches, then add `--build` for offline dependency resolution and parallel web builds. The lock binds host, SDK metadata, revision, FVM requirements, manifests and any host policy.

## Incremental Flutter checks (#1461)

`factory dev-cycle ROOT [--debounce-ms MS]` tracks edits and import dependencies across packages. Use `--run ABSOLUTE_FLUTTER_SDK` only on trusted prepared projects. A changed revision cancels the running process, discards stale results and schedules a new plan. See [the watcher guide](dev-cycle.md) for selection limits.

## Variant gates and debug builds (#1463)

`factory variant-gate ROOT PLAN [--previous PLAN]` checks both app identities, endpoints, static Gradle declarations, Xcode schemes and icons. `factory variant-build ROOT PLAN ROLE TARGET` produces a sanitized argument list after validation. An explicit `--run FLUTTER_SDK` launches the debug build on a trusted checkout. See [variants](variants.md) and [build behavior](variant-build.md).

## Isolated Flutter and Dart test trials (#1461)

Use a trusted checkout and stable Flutter SDK with its bundled Dart. [Mutation checks](mutation-check.md) compare test events with the process status. [Repeated runs](repeat-flutter.md) require a constant lock and use a second seed. [Package workers](monorepo-workers.md) share the phase 495 dependency planner and isolate reference and minimum dependency trials. Each operation runs committed code in separate clones with the caller's permissions.

## Local test history and synchronization journal (#1462)

`factory test-run-history DATABASE RECORD [--minimum N]` records and queries full-suite streaks scoped by revision and environment. `factory offline-journal DATABASE EVENT` replays synthetic conflicts, decisions and acknowledgements with account isolation. Both preserve the existing independent SQLite tables, use immediate transactions for writes and reject linked database files. Keep these plain-text records in dedicated local test profiles.

## Runner receipts and worker checkpoints (#1463)

[RunnerJournal](runner-receipts.md) leases eligible jobs fairly across projects and reconciles artifact receipts under a transaction. [WorkerCheckpoints](worker-checkpoint.md) preserves the revision and owner across restarts, shares the phase 416 and 419 review rules and records a digest on handover. Use from a trusted local coordinator with an independent SQLite profile. Authentication remains the host's responsibility.

## Backup drift and declarative readers (#1462)

`factory profile-drill BACKUP SHA256 [--live BOARD]` upgrades a hash-checked copy using Drift and compares selected rows in four tables. Active WAL is supported for the optional comparison board. The sealed backup must have no outstanding writes. `factory sqlite-reader DATABASE PLAN` rehearses allowlisted schema steps in memory. `factory order-sizes BOARD` reports coarse latest-document byte ranges only for groups of five or more.

## Pinned Git history and planning exports (#1463)

`factory git-pages ROOT [--cursor MARK] [--limit N]` reports timestamp, commit and parents for up to 200 commits starting at one immutable head. `factory phase-queue ISSUES` reconciles a local GitHub CLI export with the installed acceptance and lab sections without writing to GitHub. `factory portfolio-plan SNAPSHOT ROLE PLATFORM` models an extra lane. Role choice is a trusted offline preview, not access control.

## Paired automation and pilot costs (#1463)

`factory automation-costs EXPORT` validates timestamp offsets, scope, retries, costs and finding reviews. `factory patch-cost FOLDER OBSERVATIONS` binds costs to the patch digest, base and issue, keeps unknowns separate and checks feedback and target evidence. No command issues a release. Use decimal strings for explicit precision.

## Journal paths under platform temporary directories (#1462)

Normalize only the OS temporary root before validating journal paths. Reject linked journal directories on initial creation as well as reopen. Keep direct file and SQLite sidecar checks.

## Approved package archive cache (#1463)

`factory archive-cache CACHE ENTRY [--allow-host HOST]` defaults to local verification. On a miss, the operator must allow the exact HTTPS host. The server rejects redirects and path traversal and verifies the SHA-256 digest before creating the final hard link. The existing pinned reference mirror shares the bounded download code.

## Apple evidence and isolated mobile tests (#1463)

`factory apple-evidence failures TREE MAPPING` maps only failed cases. On macOS `apple-evidence resolve ROOT` checks SwiftPM and CocoaPods locks in a temporary clone. `apple-probe ROOT RUNTIME DEVICE` checks the inventory. Only `--test PATH` creates a simulator. `emulator-test ROOT --avd NAME --snapshot NAME --test PATH` starts a read-only Android AVD on an unused port. Use trusted projects, prepared stable SDK tools and disposable device profiles only.

## Cross-host Flutter reports (#1461)

Use `factory flutter-host LABEL PACKAGE... --out NEW.json [--baseline FIRST.json]` for standalone trusted projects. The runner fingerprints clean temporary copies, checks the prepared SDK on PATH, resolves offline by default and runs analysis and tests. A failed stage stops that package. See [the host procedure](flutter-host.md).

## Local Flutter test sessions (#1461)

`factory local-test-run PACKAGE OUTPUT [--seconds N] [--cpu-seconds N --memory-mib N]` records separate raw streams and a final result outside the trusted checkout. A new process group owns each test run. The optional Linux budgets require both limits. See [process limits](linux-budget.md).

## Offline Flutter container (#1461)

`factory flutter-container PACKAGE IMAGE@sha256:DIGEST` prints the Docker argument list. `--run` verifies the daemon limits, uses read-only mounts, UID 1000, no network, no pull, no capabilities, no new privileges and limited tmpfs. The [Dart worker](flutter-container.md) replaces the inline shell pipeline.

## Template upgrades and rollback (#1463)

`factory template-history record PROJECT BASE` verifies generated bytes before creating origin metadata. `template-trial BASE PROJECT NEXT [--test]` checks disposable copies. `template-history export PROJECT BASE NEXT... --out NEW_DIR` verifies and publishes updated and rollback trees together. Both comparison commands support per-file `--interactive` decisions. See [the upgrade procedure](template-trial.md).

## Crash traces and synthetic reproducers (#1463)

`factory crash-rehearsal symbolize TRACE SYMBOLS MANIFEST BUILD` verifies the symbols and emits only frame indices and Dart source locations. `crash-rehearsal reproduce NEW_DIRECTORY SDK type|index INPUT` builds a disposable type-only sample without copying keys or values. See [crash rehearsal](crash-rehearsal.md).

## Endurance and lost acknowledgements (#1463)

`factory soak NEW_LOG [--cycles N] [--mib N] [--ms N]` kills a disposable writer inside its second transaction and recovers the queue twice. The SQLite outbox synchronizes with an IPv4 loopback server that drops every third acknowledgement. `--read` supports Python and Dart logs. Use the [memory measurement notes](runner-endurance.md) to distinguish process RSS and legacy traced allocations.

## Historical issue reconciliation (#1463)

`factory verify-closeout EXPORT [--register CSV]` compares a read-only GitHub issue export with the historical register. It reports missing numbers, phase, state and reason mismatches and unexpected open phases. It cannot change issue state or authorize a release.

## Desktop engine crash and profile switch (#1465)

The dashboard storage panel suite now runs its real restart scenario with `FACTORY_DART_BINARY`. Set `FACTORY_ENGINE_TEST=1` to exercise the retained reference adapter alongside it. Both engines use fresh state directories.

## Dart workspace self-check (#1461)

`factory doctor` checks the current workspace, Git, the prepared Flutter SDK and the actual SQLite provider with an in-memory FTS5 query. `factory plan softwarefactory` previews a separate quality plan. `factory run softwarefactory` checks locked resolution, routing, knowledge, analyzer, infrastructure tests, the shared Dart packages, the server and the Flutter dashboard with a temporary compiled engine. Checkout processes start without operator overrides or credential variables. Reference release evidence is still required.

## Trusted CLI smoke test (#1463)

Run `factory cli-smoke ABSOLUTE_EXECUTABLE` with a trusted compiled project CLI. A disposable authenticated desktop board owns a new Git checkout. The command checks version, info, a dry run, a generation preview, the absence of the target before confirmation and the actual model after approval. No existing profile or project is used.

## Roadmap verification from the Dart workspace (#1465)

Use `dart run tools/verify_roadmap.dart` to verify sections 71–100 and groups 101–200. The board and order tests include temporary checkouts, permissions and persistence. The report suite compares serialized output with Python examples and a fixed empty project. Both suites must complete successfully.

## Cached report snapshots and session boundaries (#1462)

The Shelf dashboard caches immutable summaries per report directory. File identities, modification times and directory membership invalidate the cache. Unsupported metadata lookup falls back to fresh reads. Each response still filters by the active account and recalculates its private ETag. Report contents exclude arbitrary command arguments and private file names.

## Dart Compose and local health checks (#1466)

The root `compose.dart.yaml` selects the local `factory-migration` image using `FACTORY_ARCH`. It keeps a dedicated volume, mounts reports read-only and binds loopback. `factory_server health` checks the local API with no redirects, proxy or profile access. Container startup only prompts for the first administrator on a terminal. See [the Compose trial instructions](../infrastructure/README.md#dart-compose) for initialization and rollback.

## Unattended startup with a fresh Docker volume (#1466)

The server probes support for terminal echo before prompting. An empty detached board prints the setup command. It accepts no implicit password. The distribution smoke test keeps the stopped container until startup diagnostics are collected.

## Optional report mount and a fresh Compose board (#1466)

A protected host report directory can be unreadable by container UID 10001. In that case the dashboard returns no run summaries and retries on refresh. The operator continues to report directory errors. Preserve the existing host permissions and grant access only to selected reports.

## Dart checks for saved Factory orders (#1461)

Use `factory order plan FILE --board` to display the workspace checks for the verified stored version. The Dart server selects this plan on desktop and web for Factory projects. The CLI now defaults to the same plan. Use `--reference` for the previous plan. Documentation-only scopes retain the writing route. Safety assessment, human review and conflict detection remain part of the simulation.

## Test files in the selected Factory plan (#1461)

The `tests` field in a plan counts discovered test files. In Dart mode this covers the tools, five shared packages and the Flutter dashboard. A file can contain many tests and their results are recorded by the runner. Reference plans keep counting the original Python files.

## Dart Playwright against the reference web client (#1465)

After building `apps/web`, run `dart run packages/factory_browser/bin/contracts.dart chromium`, then repeat with `firefox` and `webkit`. The Dart test runner starts a disposable loopback board and records named test events in an isolated directory. The inventory rejects missing, skipped, retried and unexpected cases. The native Flutter client has its own acceptance suite.

## Work order regression suite (#1465)

Run `dart test test/orders_test.dart` from `packages/factory_server`. The fifteen named cases from the original work-order suite exercise local Git checkouts, routing, simultaneous approvals, independent pilot decisions and disposable backup restoration. The SDK lookup in a simulation can be controlled in unit tests. Network and CLI requests use the production lookup.

## Compiled Flutter process regression (#1465)

Run `dart run tools/check_flutter_engine.dart PATH_TO_SERVER --full` from the repository root with a local Flutter SDK and a warm Pub cache. The test creates a disposable Flutter checkout, uses only the packaged private pipe and verifies the exit and history of every run. The native CI matrix requests full coverage.

## First manual Flutter check before a Git commit (#1462)

A local desktop project on its initial branch can run a manual check after the registered fetch and push targets, package identity and checkout links are verified. The revision is rechecked against Git status. Orders, benchmarks, releases, automatic jobs and retry evidence still require an actual commit.

## Scheduled real Flutter checks and missing SDK recovery (#1465)

Run `dart run tools/check_flutter_schedule.dart PATH_TO_SERVER` from a locked workspace with Flutter and its offline dependencies. The Dart monitor checks a nested application before its due time, then receives the same due time twice. The packaged engine reopens the profile with Flutter removed from the child PATH.

## Project overview and verified web worktrees (#1462)

The web overview can display a verified checkout before its first commit. Manual checks and opening the project still require an administrator, explicitly enabled host tools, a fixed checkout and matching fetch and push destinations. A web request cannot set any of those host options. Tests replace external processes and editor launchers at dashboard construction.

## Close the Flutter login autofill context (#1464)

The login fields share one autofill group. A successful response finalizes the credentials before opening the board. Leaving the form cancels any unfinished context. The release browser check inspects the presence of dormant password fields after authentication and sign-out without collecting their contents.

## Replay Dart browser cases on the reference backend (#1465)

Pass `--reference` before the engine name to `packages/factory_browser/bin/contracts.dart` to compare with the Python test board. The fixture binds loopback and signals readiness through a child pipe. Closing stdin shuts down the server and releases the temporary profile. The default uses the Dart board on a private ephemeral port.

## Canonical overview fixtures on Windows (#1465)

Construct checkout and diagnostic paths with the host's path separator, including the path sent back by the test client. The server still checks the exact verified directory before executing a check, scheduling a job or opening an editor.

## Dart browser test cutover (#1465)

Resolve the locked workspace and install the Dart Playwright browsers as described in apps/web/README.md. The npm compatibility entry points and the v1 acceptance report now call the Dart test driver. The isolated reference fixture still uses Python. The three TypeScript suites, their configuration and the npm Playwright dependency have been retired. The migration audit counts 677 legacy sources including tests and 36 files with potential runtime references.

## Offline layer editor in Dart Playwright (#1465)

Run `dart run packages/factory_browser/bin/check_layer_editor.dart` to load the generated page with its own CSP. Chromium receives the local HTML through request interception. The test checks the UI → Daten rule, rules.json, reset, reimport and rejection of malformed and oversized files. The browser workflow runs it on Linux.

## Mobile checklist and archived task recovery (#1464)

Toggle and removal are distinct accessible controls in the task editor. The Chromium training profile now performs a complete task round trip with touch input on a 390 pixel board. It reads the resulting snapshots, verifies the same task ID across six revisions, checks the event types and restores the original description and completed checklist.

## Release client export checks (#1465)

The browser check downloads the actual CSV and JSON files from Analysis and compares them with the authenticated response. The narrow setup panel rechecks the server and exports the diagnostic schema. Only the time, server identifier and recognized check codes and states may be present alongside the schema.

## Offline Windows package preflight (#1466)

Use `dart run tools/windows_bundle.dart BUNDLE INVENTORY.json` with GNU objdump as described in [the preflight guide](windows-bundle-audit.md). The reader checks PE architecture without executing the package, filters images to clean standard accounts with independently approved digests, and rechecks the inspected executable for changes. The test command replaces scripts.windows_bundle.

## Windows installer and private engine probes (#1466)

Use the [Windows commands](windows.md#measuring-installation) for both builds. Dart now owns the standalone engine, installed profile and hosted setup checks. Keep installer runs on clean hosted Windows machines. The legacy package still embeds its Python engine.

## Roadmap runner cutover (#1465)

The Dart runner is now the sole roadmap command. Continue to run the independent recovery drill and full suite. Historical inventories and dated reports retain the exact commands used for their original measurements.

## Report commands and worker inputs (#1467)

The [operator reference](../packages/factory_cli/README.md#offline-reports) lists the 19 Dart commands. Their dispatch table is shared with the regression suite. The staged worker command needs its own plan approval and a new directory outside the source checkout.

## Diagnostic, planning and storage command cutover (#1467)

The [operator migration table](../packages/factory_cli/README.md#diagnostics-storage-and-planning) covers the 12 retired commands. Only the device profile command needs an approved local ADB target. The reader and profile rehearsals retain independent copies and verify hashes.

## Journal interoperability and recovery (#1467)

Use `factory test-run-history DATABASE RECORD [--minimum N]` and `factory offline-journal DATABASE EVENT` for the two local CLI tools. The server package exposes `RunnerJournal` and `WorkerCheckpoints` for job delivery and handover. Keep their SQLite files separate from the board. Profile transfer now uses the same atomic no-replace operation as the worker bundle.

## APK identity and evidence (#1463)

Use [the Android artifact guide](android-artifact.md) for APKs and app bundles. The trusted local APK inspector uses the same four digest keys as phase 340 and recomputes the digest after running the Android SDK analyzer. The bundle command accepts a trusted local JAR. Neither check installs an app.

## Development tool cutover (#1467)

See the [development tool migration table](../packages/factory_cli/README.md#development-tools) for each former command. Retain the SDK path for isolated Flutter execution and keep signed-off baselines for host comparisons. Test plans and evidence files remain separate from deployment authority.

## Desktop package and session evidence (#1463)

Run the [bundle inspector](desktop-bundle.md) for Linux ELF files and macOS entitlements. Use the [session comparison](desktop-session.md) to record cancellation checks and other observations without sharing local filenames. Entries are parsed as data. The command never launches the program named by Exec.

## Task navigation regression (#1465)

The tools suite checks 50 roadmap blocks with 500 distinct task labels, acceptance text and the main roadmap link. README navigation must use task language and link only to existing local paths.

## Mobile task lanes after a popup (#1465)

The fresh-profile Flutter probe waits for the move menu to close and the original state control to disappear. It searches for the new state and comment controls together, scrolling in small increments. Archive filtering and restoration also check the control before tapping. Each board edit is submitted once.

## Verified local evidence handoff (#1463)

Use `factory evidence-handoff SOURCE PLAN NEW_DIR [--cache DIR]` with an approved plan. The CLI shares phase 427 inventory checks with the lab. Only eligible, non-referenced evidence travels. Copies and manifests are private on POSIX and published together using a no-replacement rename. See [the plan format](evidence-handoff.md).

## Desktop restart and HTTP consistency probe (#1463)

Run `dart run tools/engine_loop.dart --cycles 5` with optional `--server PATH` or `--engine PATH` as described in [desktop restarts](engine-loop.md). The shared desktop probe also drives Windows acceptance. Only a disposable profile sees the generated administrator credential. The last process verifies the backup name, hash and task count. A new Shelf listener compares ID, title, state and revision over HTTP. CI exercises three compiled starts per host.

## Fixture and rehearsal cutover (#1467)

Use `dart run tools/module_rules.dart`, `factory variant-gate`, `factory crash-rehearsal`, `factory cli-smoke` and `factory soak` for their documented commands. The server journey fixture provides isolated per-account endpoints. CLI HTTP integration exercises the configured checkout and executable, including output filtering when a caller sends alternative paths.

## Lab regression inputs and expected results (#1465)

From `extensions/factory_reports`, run `dart test test/lab_edges_test.dart test/lab_test.dart`. Filter with `-n` and the former Python test name. The edge fixtures pair each original invocation with the full returned JSON or a required rejection. The phase examples and independently varied inputs retain their original reference hashes. Physical checks for delivery, archived versions, staged changes and database recovery stay in the server suite.

## Loopback route and change-feed fixtures (#1463)

`factory api-fixture ROUTES_JSON` serves synthetic [contract responses](api-contract-lab.md). `factory sync-fixture [--port PORT]` provides an isolated [event feed](sync-fixture.md) with idempotent retries and stable pagination. The synthetic server has no login. Keep private data out of both fixtures. A JSON null deletes a value. Zero remains an integer.

## Project intake and template pilot checks (#1463)

A matching `CODEOWNERS` pattern with no owners clears earlier assignments. `factory intake ROOT --compare OTHER` checks committed contents. `--patch PATH` emits a final-newline change without overwriting dirty files. Use `factory template-trial BASE PROJECT NEXT --interactive` to preview either conflict decision. The feature and module generators can be rerun after committing their proposed changes.

## Fixed-commit package checks (#1463)

Use `factory package-check ROOT VERSION doc|snippets|generate|publish-preview --trusted` on a clean repository. It checks out the selected commit in a detached clone, verifies the exact Dart version and uses offline dependency resolution. The README and warning extractors are shared with phases 383 and 389. The [package guide](package-probes.md) also covers the existing working-tree probe.

## Offline board recovery (#1462)

[Offline recovery](board-backups.md) now uses `factory restore-board --profile DIR --file NAME --sha256 HASH`. It rejects missing and foreign profiles before opening the destination for writing. The default rehearsal runs on a separate board. `--confirm-restore` rechecks the digest inside a write transaction and creates a safety copy before replacing rows. Stop all board clients before using the command.

## Board commands, dependencies, personal views and milestones (#1465)

`factory tasks` uses the shared board service. CLI commands, the private desktop pipe and the loopback API enforce the same graph rules. The new server suites cover opposite links, stale revisions, archived prerequisites, backup cycles, simultaneous closes and the privacy of saved views across restarts and revocation.

## Flutter sprint completion and private startup views (#1465)

Run `dart run packages/factory_browser/bin/fresh_profile.dart` with a local-renderer Flutter release. On a disposable Shelf board the 390px task edits run before the desktop sprint check. The latter rejects a reversed date range, selects leap day, assigns a training card, saves and pins the view, cancels the close dialog, then transfers the card to the next sprint. It checks the closed view before and after a reload, deletes the view and verifies the destination board and overview.

## Paired Flutter web build cutover (#1463)

Use the [paired build command](web-pair.md) only on a trusted checkout. Both builds run offline dependency resolution in their own clones. Each manifest describes that build's bytes. Service worker identifiers and Wasm debug names can vary across isolated build directories.

## Acceptance panel contract tests for phases 571–1000 (#1465)

The development, architecture, delivery, operations and quality panels must export the original ordered case definitions. The tests bind those definitions to five independent reference digests, replay every example, reject empty input, check issue mapping and reject unexpected releases. Each ten-phase block retains its original failing input and exact failed checks.

## Flutter account changes and viewer authorization (#1465)

The Chromium fresh-profile run pins an administrator-only view, rejects one profile save via a controlled HTTP 400, then verifies a successful edit against Shelf. It creates a viewer through the real form with a random password and checks account switching, project scope and hidden controls. Using that viewer session, both an in-scope and an out-of-scope milestone mutation must return 403. The account list must exclude administrative audit and user data.

## Compose ZIP for both Linux architectures (#1466)

After building an image from a clean checkout, run `dart run tools/docker_bundle.dart amd64` or `arm64`. See the [transfer instructions](../infrastructure/README.md#dart-compose-zip). The server revision and Flutter manifest must match, the two shared libraries must use the requested ELF architecture, and existing archives cannot be overwritten. Both Compose filenames support the first-account prompt. The separate `--reference` mode packages the tracked legacy service with a verified browser build until the runtime gate passes.

## Dart acceptance reports for both services (#1463)

`dart run tools/web_acceptance.dart --reference --out .factory/acceptance/python-backend.json` runs the v1 HTTP and browser checks on an isolated Python fixture. Use `--react` for the same client with Shelf. Keep the two outputs separate because v1 has no backend field. Both modes use the same Docker checks for the reference image. See [local acceptance](local-acceptance.md) for preparation, skip semantics and platform limits.

## Flutter candidate formatting gate (#1464)

The local candidate checks the CLI and dashboard with `dart format --output=none --set-exit-if-changed`. Use the locked workspace and Flutter 3.50.4 for repeatable results. The dashboard changes in this step come from the SDK formatter and removal of one redundant test import.

## Loopback preview path and shutdown parity (#1463)

The `web-rehearsal` command rejects parent directory segments before Dart URI normalization. A bounded request-line check applies only to the loopback preview. Dart's HTTP implementation still parses headers and Shelf handles requests. A conditional GET that hits the ETag omits body and representation headers. Ctrl+C keeps the operator alive until the temporary server closes.

## Inventory and workspace on main (#1459, #1460)

The baseline and shared core are integrated through #1468. Compare `git ls-tree -lr 43bbea68f689c084c4547a7fd8ae6d959c6d1c49` with the original inventory and the additional CommonJS entry in `contracts/surface.json`. To check the integrated workspace, use `flutter pub get --enforce-lockfile --offline` with populated caches, `dart pub workspace list`, `dart analyze packages/factory_core`, then `dart test -r expanded` from `packages/factory_core`. Runtime retirement remains gated separately under #1467.

## Portable SDK rehearsal and archived v1 verification (#1463)

See [general rehearsal](generalprobe.md) for running and independently checking a trial package. The Dart command exercises the private desktop adapter, two fresh browser profiles, interrupted reservations, local Flutter generation, and both consumers of a migrated library. The verifier binds the active Flutter browser helpers and retains exact LF and CRLF fingerprints of the retired 579bddb tools. It rejects changed replacements, tampered entries and a changed reference list.

## Outbound runner and recovery of pending receipts (#1463)

`factory node` now owns the client path. Continue using the same private state directory for pairing, verified claims, isolated Git checks and receipt reconciliation. [Interruption handling](phase-70.md) explains how to upload outstanding receipts. The reference controller and its outbox library remain in use by the legacy service and endurance panel. The recovery page rejects premature retry requests before casting untrusted fields.

## Local Flutter candidate (#1463)

Run `dart run tools/candidate.dart --out ../candidate` on a clean trusted checkout with the pinned Flutter SDK. The v2 builder compiles a CLI and temporary server, exercises the operator and Flutter tests, and builds Flutter web with local renderer assets in a private directory. The CLI smoke test uses offline resolution. Populate the cache first. Add `--offline` for the initial package resolution as well.

The final directory must be new and outside the checkout. The verifier checks the version, commit, asset hashes and outer checksums. The ZIP excludes source maps. A candidate is local evidence only. Keep the reference regression gate and platform approvals before publishing.

## Local v1 candidate (#1463)

On a trusted, clean checkout run `flutter pub get --enforce-lockfile`, install the reference service dependencies from `requirements-dev.txt` and provide Git, Python, Flutter, Node.js and npm on PATH. `dart run tools/candidate.dart --reference --out ../reference-candidate` runs the existing reference tests, checks CLI and dashboard formatting and analysis, compiles the CLI and a temporary Dart service, exercises the operator and Flutter tests, then builds the v1 frontend. `--offline` uses local Pub and npm caches. The output must be a new directory outside the checkout. The verified set contains the CLI, web ZIP, release notes, manifest and checksums. The temporary server is excluded from that contract. No tag or GitHub release is created. Keep separate evidence for native platform approval.

## Release evidence regression tests (#1465)

The Dart server suite exercises the artifact inventory, stable acceptance duties, CI failure and observation handling, lock metadata redaction and replay of a failed Git check. Legacy v1 proof checks remain enforced.

## Campaign dependencies and pilot observations (#1463)

Campaign evaluations bind an approval to its project's status, head, report and ordered predecessor tokens. Evaluation only reads permitted checkouts. A missing pilot observation results in a deferred card without an export or pull request link. Successors remain blocked.

## Local queue recovery and costs (#1465)

The Dart suite covers duplicate launches, approval changes, cancellation during a restart, idempotent recovery and cursor replay. It checks final settlement per currency, duplicate closure, missing costs, comparable stability results, PR findings and retry confirmation. The shared phase 52 Python fixture remains available to other suites.

## Dart-only package proofs (#1463)

The builder emits factory.artifact.v2 when no Python version is collected. The verifier binds the running Dart version, bundled SDK, Flutter version, package locks, report digests and binary to the commit. The v1 verifier still requires a Python version. See [Release Manager](release-manager.md).

## Lab input and HTTP contract parity (#1465)

The shared reports suite checks every phase from 221 through 500 for deterministic results, normalized input hashes and invalid envelopes. The server replays the original 80 example results over a real authenticated loopback connection using tests/baseline_221.jsonl. Existing checks also exercise history limits, stale approvals and viewer restrictions.

## Flutter task dependencies and concurrent edits (#1465)

The disposable browser check exercises a prerequisite, a blocked successor, disabled archiving, completion, reopening and removal of the dependency. A second Flutter tab edits the same card. The stale editor must receive HTTP 409 and display the winning revision. The check then verifies the activity entry and marks notifications read.
