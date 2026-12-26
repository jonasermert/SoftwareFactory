# Pure Dart Migration

The default Dart applications and Compose files are integrated into `main`. Legacy retirement remains open. See [contract evidence](pure-dart-progress.md).

## Target
All first-party application logic in Dart, Flutter for UI, Shelf for HTTP and Drift/SQLite for persistence. The Pub workspace shares project, policy and process code across the operator, engine and clients. Retain native platform glue, external SDKs, Docker and workflow configuration where required.

## Work packages
- #1459 Inventory and compatibility baseline
- #1460 Workspace and shared core
- #1461 Quality engine and CLI
- #1462 Backend and persistence
- #1463 Integrations and automation
- #1464 Flutter clients
- #1465 Test parity
- #1466 Deployment and CI
- #1467 Legacy removal and release

## Baseline observations
At the pinned revision the README required Python 3.12, a virtual environment, requirements-dev.txt, scripts.sync, unittest and scripts.quality. Docker administrator initialization uses scripts.access. Windows bundles a local engine. See the pinned entry points and test inventory in [the original surface snapshot](contracts/surface.json).

## Migration gates
1. Inventory source files, entry points, dependencies, API routes, database schemas and tests at a pinned revision.
2. Capture representative legacy outputs and exit codes, HTTP contracts, authorization failures and database fixtures. Use synthetic data.
3. Implement Dart equivalents alongside legacy code; compare behavior before switching clients. Preserve approval requirements and trusted-worktree restrictions.
4. Test database upgrades on copies, including rollback and backups. Never silently replace existing user data.
5. Run Dart analysis, unit and integration tests, Flutter tests and builds; validate Docker amd64/arm64 and native Windows separately.
6. Remove legacy runtime only after parity and deployment gates pass. Update quickstart, release notes and session logs.

## Release inventory

From the repository root, run `dart run tools/migration_audit.dart --json` to inspect tracked source paths and candidate runtime references. Use `--require-dart-only` for the removal check. It exits with code 1 while any legacy source or candidate remains. Review candidates manually because API keys, supported file extensions and version labels can also match. The check lists path and line numbers without printing source contents. The audit flags script tags, inline event handlers and script URLs in tracked HTML for review. These line-based checks are a heuristic. They cannot establish feature parity or replace a manual review of embedded logic.

On 24 December the audit counts 391 legacy files. They include 286 Python source files, 82 Python test files and 23 TypeScript source or configuration files. The audit also flags [35 files for review](contracts/runtime-review.md), including the React entry point, Compose variants and reference tooling. The HTML audit record explains the earlier change from 33 to 34. The result reader accounts for the additional path. A match does not imply a runtime dependency in the default deployment. The 30 original browser cases are now [Dart tests](../packages/factory_browser/test/reference_contracts_test.dart) and have run against both isolated backends. They still exercise the React client. The separate Flutter release check covers a growing subset of the same journeys. Eight POSIX and PowerShell launchers only prepare the environment or forward to Dart. The inventory recognizes their specific contents and flags additional shell logic. Native runners, installer configuration, Dockerfiles and workflow definitions stay in place.

## Verification

The paired browser checks record the Chromium comparison on both backends and the 358 original test cases. The terminal and account checks cover the compiled Flutter client.

The [test review index](contracts/test-traceability.md) links each Python suite and browser reference case to the Dart suites to inspect. The [method index](contracts/test-cases.tsv) identifies individual Python methods, Dart declarations and additional compiled checks. Run `dart test tools/test/test_traceability_test.dart` after adding or renaming tests. Execution results belong in the individual session records.

The default quality and browser workflows run Dart and Flutter. Keep the optional Python and React comparison available until all removal checks pass.

The [pinned fixtures](contracts) cover selected legacy contracts. The session record separates executed checks from pending platforms.

The deployment verification log covers the cross-architecture trials and browser results. The v2 web report defaults to Flutter and Shelf. Explicit reference runs retain the v1 contract. Only native evidence can complete the Pi check.

The latest Linux checks include Dart library defaults, runner SDK evidence, LCOV records and rounding, run history and Firefox keyboard handling.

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

The desktop and browser verification record links the changes and results. All four named checks passed separately in Chromium, Firefox and WebKit on Linux. Keep the React comparison for the remaining client journeys.

## Architecture during migration

```mermaid
flowchart TD
  CLI[Dart operator] --> Core[Catalog, policy, reports and processes]
  CLI --> Quality[Quality engine]
  Quality --> Core
  Quality --> SDK[Git, Dart and Flutter SDKs]
  Quality --> Workspace[Locked Dart workspace checks]
  Workspace --> Suites[Package, report and Flutter tests]
  Suites --> Desktop
  CLI --> Doctor[In-memory SQLite and FTS5 checks]
  Doctor --> Core
  Workers[Warp workers] -->|Flutter runner| CLI
  CLI -->|dashboard| HTTP
  CLI -.->|--reference| Legacy[Python dashboard and checks]
  Legacy --> React
  Launcher[Portable launcher] --> HTTP
  Launcher --> Browser
  Windows[Windows package] --> Desktop
  Windows --> Stage[Validate ZIP and installer digests]
  Browser[Flutter web] --> HTTP[Shelf on loopback]
  Browser --> Shared[Flutter views and design]
  Desktop --> Shared
  Playwright[Dart browser checks] --> FlutterTests[Flutter release checks]
  FlutterTests --> Status[Public status and keyboard navigation]
  Status --> HTTP
  FlutterTests --> Browser
  FlutterTests --> V2[Web report v2]
  Playwright --> Contracts[30 named reference cases]
  FlutterTests --> Roles[Mobile write, conflict and viewer checks]
  Roles --> HTTP
  Contracts --> React[React reference browser client]
  React --> HTTP
  React --> Reference[Isolated Python test server]
  Reports[Report, lab and trial evaluators] --> Core
  CLI --> Reports
  API --> Reports
  CLI --> Rehearse[Isolated SDK and recovery rehearsals]
  Rehearse --> Proof
  Workspace --> ServerBuild[Linux server and SQLite libraries]
  ServerBuild --> Context[Compose ZIP for one architecture]
  ServerBuild --> Default[Default Dart Compose build]
  FlutterBuild --> Default
  Default --> Docker
  ServerBuild --> Registry[Verify both OCI architectures]
  Registry -->|Approved publication| GHCR[GHCR image index]
  GHCR --> Docker
  Docker --> DartData[Isolated dart-board volume]
  Fallback[Explicit reference Compose] --> Original[Original board volume]
  FlutterBuild[Local Flutter web assets] --> Context
  Context --> Docker[Read-only Linux container]
  Docker --> HTTP
  Windows --> Evidence[Platform measurements]
  Docker --> Evidence
  Evidence --> Import[Admin report import]
  Import --> API
  Desktop[Private desktop pipes] --> API[Session and role checks]
  HTTP --> API
  CLI --> Engine[Server commands]
  Engine --> Board
  API --> Core
  API --> Board[Drift and SQLite v1]
  Board --> Backup[Redacted snapshots]
  API --> Check[Flutter worker and scheduler]
  Check --> SDK
  API --> Review[Orders and approvals]
  Review --> Queue[Budgeted work queue]
  Queue --> Node[Paired node and isolated Git clone]
  Node --> Outbox[SQLite outbox and receipts]
  Rehearse --> Outbox
  Rehearse --> Copies[Template update and rollback copies]
  Rehearse --> Limits[POSIX sessions and offline Docker checks]
  API --> Pub[Pub advisories and upgrade preview]
  API --> Release[Release plan and staged build]
  Release --> Proof[Artifact digest and evidence]
  Proof --> Publish[Explicit GitHub confirmation]
  Legacy --> Existing[Current dashboard and platform workflows]
```

## Release checklist

PR #1468 merged into main through `be83eb3` on 23 December. Follow-up #1648 continues on `feat/pure-dart-migration`. The reference services remain available until the gates below pass. See [the trial guide](pure-dart-progress.md) for commands, contract fixtures and infrastructure requirements.

| Issue | Implementation and integration | Remaining checks |
| --- | --- | --- |
| #1459 | Completed in main at `d7e6236`. Pinned inventory, differential fixtures and live source audit | Review remaining runtime references under #1467 |
| #1460 | Completed in main at `d7e6236`. Pub workspace, shared catalog, policies, logging and process tooling | Recheck consumers under #1465 and #1467 when defaults change |
| #1461 | Dart CLI, planning, Git inspection, coverage, cancellation and reporting. [Live reference comparison](pure-dart-progress.md#compare-the-two-quality-runners) | Keep the opt-in Python reference for comparison until #1467 |
| #1462 | Shelf, Drift, access checks, board, migration and restore | [HTTP route and role comparison](#http-route-and-role-comparison), client replay and database recovery verified on Linux. Production upgrades remain a deployment gate |
| #1463 | GitHub summaries, approvals, jobs, schedules, advisory checks, package and release workflows | Automation, worker routing, scheduled benchmarks and approval boundaries exercised locally. External publication and physical device acceptance remain separate |
| #1464 | Shared Flutter views, web backup and report panels, browser transport and private desktop bridge | Shared engine selection, admin navigation and cancellation of stale profile starts verified on Linux. Task links passed in Chromium, Firefox and WebKit. Native Windows acceptance remains under #1466 |
| #1465 | Case results for all 358 reference methods and 30 paired browser scenarios. The comparison requires every expected generated variant and rejects skips. | [Compiled dashboard checks](#compiled-dashboard-checks) and [platform checks](platform-acceptance.md) have different scopes. Recheck the deployed client and review remaining differences before removing reference code. |
| #1466 | Dart Compose, registry and quality jobs, emulated Docker trials, cross-architecture restore, engine upgrade and rollback and Windows artifact checks | Rehearse production upgrade and rollback on each supported target |
| #1467 | Trial documentation, architecture and test records | Retire first-party legacy logic only after the gates above pass and the changes are integrated |

### Rollback during trials

Stop the Dart service and return to the original launcher and profile. For Docker, use the [explicit reference configuration](../infrastructure/README.md#reference-service-and-rollback) with the original project name. Preserve both profiles. Rehearse restoration with a verified copy before any import. Trial artifacts, synthetic pilot observations and local output alone cannot authorize a production release. The hosted ARM64 runner does not establish Raspberry Pi hardware acceptance.

## HTTP route and role comparison

Build the pinned browser client with `npm ci` and `npm run build` in `apps/web`. From `packages/factory_browser`, with the Python reference environment installed and no operator configuration, run the following command.

```sh
COMPARE_BOARD_ROLES=1 dart run test:test -r expanded test/route_matrix_test.dart
```

The test creates independent temporary boards for the reference service and Shelf. It covers the GET and POST inventory in [surface.json](contracts/surface.json). It compares 161 responses across unauthenticated requests and four roles, including scoped projects, task creation and archive permissions, conditional reads, atomic validation failures, stale edits, ordered changes and comments, invalid session IDs, expired access after logout and password rotation, session visibility, rejected profile changes, backup permissions, static file hashes and response fields. It also restores a real reference export into a separate Dart profile, checks the account and card history and reverses the import using the safety snapshot. The synthetic GitHub reference omits the two branch fields returned by the Dart provider. The test explicitly checks those extra keys. It never uses live provider credentials.

From `packages/factory_server`, run `dart run test:test test/board_test.dart test/restore_test.dart test/restore_copy_test.dart test/offline_recovery_test.dart` for the legacy verifier, committed WAL records, migration on a copy, invalid inputs, recovery and rollback checks. The HTTP comparison uses synthetic data. Keep any production upgrade separate and retain a verified backup.
