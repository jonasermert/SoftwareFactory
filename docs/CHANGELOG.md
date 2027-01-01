# Change course

## Unreleased

- The web dashboard is now written with [Jaspr](https://jaspr.site/) instead of Flutter web. It renders normal HTML, so text can be selected, searched and read by screen readers without an extra step. Functions, addresses and the server stay the same, and the layout is nearly identical. Build it with `dart run tools/web/build_dashboard.dart`.
- The Windows app keeps its Flutter UI, which moved to `apps/factory_windows`. Changes to the UI now have to be made in both apps.

- In a checkout, use `docker compose -f compose/compose.yaml` for the default stack. See the [Docker guide](../infrastructure/README.md) for preparation and optional services. Existing Docker ZIP commands still work.

- [Agent runs](automation/agent-runs.md#use-a-local-model) can use a local model, for example with Ollama. Such a run needs no API key, costs nothing and sends nothing to Anthropic. It only suits small orders. The guide shows what a test with real models achieved. Rebuild the agent image when you update.
- An agent run no longer hangs after Claude Code gives up on a slow answer. This also affected runs with an Anthropic key.

## 2.1.0 · Docker

- [2.1.0 for Docker](releases/2.1.0.md) contains the changes below. The notes list what has not been tested with real services.
- The Docker packages now contain the n8n example for issue drafts, its guide and `compose.ollama.yaml`.
- **Breaking** · The earlier Python and React version is removed. `--reference`, `-Reference`, `compose.reference.yaml` and the `.pyz` file no longer exist. Boards and backups from that version can still be [taken over](architecture/pure-dart-migration.md#take-over-an-old-board). To run the old version itself, use the source of 2.0.0.
- `factory release prepare softwarefactory` now stops with an error. It only accepted reports of the Python checks, and a self-check of the factory cannot approve its own release. Releases of other projects work as before.
- Let a [local AI model draft work from new GitHub issues](automation/n8n-local-model.md). The n8n example runs with Ollama on your own computer, needs no API key and leaves every decision to you.
- Administrators can [connect their own Anthropic API key](automation/agent-runs.md#connect-your-own-key) in their profile and choose for every agent run whether it or the key of the server pays. The key is stored encrypted and never shown again. `ANTHROPIC_API_KEY` in `.env` is now optional. Rebuild the agent image when you update. This was tested with a simulated Anthropic API.
- The [README](../README.md) explains in English and German what the factory does, what has been tested, where AI is used and how to run n8n day to day.

## 2.0.0 · Docker

- [2.0.0 for Docker](releases/2.0.0.md) is the first stable release. It adds the changes below to the features of 2.0.0-rc.15. The notes list what has not been tested with real services.

- **Knowledge** always shows short guides in English and German. They need no project, index or server setting, and one search field covers the guides and the project sources.

- Search the code and documents of projects you [connected in the dashboard](projects/project-overview.md#search-project-sources), also in Docker. Administrators switch the search on under **Knowledge**. The index is built there and again after a new commit, without the command line. `FACTORY_KNOWLEDGE` still works and keeps those projects under the control of the operator.

- The [system status](status.md) uses green, yellow and red. Yellow means that some checks failed, red that all of them failed.

- The container check no longer fails at random because of a generated image name. The new [roadmap](ROADMAP.md) shows only what is planned next.

- The image workflow can publish a version tag when it is started on a release tag. No image has been published for 2.0.0. Use the Docker packages of the release.

- The Raspberry Pi tools now also set private file permissions when they run on macOS. The browser checks, the Windows packaging check and the ARM64 image build run in GitHub Actions again.

## 2.0.0-rc.12 to 2.0.0-rc.15 · Pure Dart migration

- Watch the updated sign-in video in [English](videos/github-login-en.mp4) or [German](videos/github-login-de.mp4). It starts the published Docker image and no longer asks you to create a GitHub App.

- Run the published image for AMD64 and ARM64 with [compose.ghcr.yaml](../compose/compose.ghcr.yaml), without building it. The workflow now recognizes image IDs from newer Docker versions.

- [2.0.0-rc.15 for Docker](releases/2.0.0-rc.15.md) includes the GitHub App for signing in. You no longer create your own app or set a client ID. `FACTORY_GITHUB_CLIENT_ID` still selects another app.

- [2.0.0-rc.14 for Docker](releases/2.0.0-rc.14.md) updates the time zone data. The build uses newer GitHub Actions, and the React reference builds with Node 26. The Dart image is updated by hand together with Flutter.

- [2.0.0-rc.13 for Docker](releases/2.0.0-rc.13.md) is the first release in this repository.

- Let Claude Code carry out a work order with [agent runs](automation/agent-runs.md). The agent works in a closed container without access to the board, your keys or the internet. It is off by default, needs your own Anthropic API key and stops at a cost limit. The result is a branch that you check.

- Manage projects of GitHub organizations whose repositories you can write to. The [sign-in guide](projects/github-login.md) explains what the organization has to allow.

- Start with the new [overview of all guides](README.md). The everyday guides are rewritten and no longer describe removed Python steps.

- Find everyday areas in Operations faster. Experiments and evidence about the factory itself appear after **Show experiments and evidence** is turned on. The search still finds every area.

- Correct the label of the close button in the repair dialog and two messages of the command line.

- Test the start of the Windows app without a Windows computer, and check for dependency updates with Dependabot.

- Run Flutter checks in Docker with the optional `compose.flutter.yaml`. Flutter runs in [its own container](projects/project-overview.md#flutter-checks-in-docker) that sees the projects but not the board, keys or sign-ins. The dashboard image stays small.

- Connect n8n in the dashboard under **Projects → Automation**. Create a [separate key for every project](automation/n8n.md#connect-a-project), replace or revoke it, and check the public address for [n8n Cloud](automation/n8n-cloud.md). The page shows the last call and rejected keys. The environment variables still work and take precedence.

- **Breaking** · The terminal is now the [project terminal](projects/project-terminal.md) and works with any compiled Dart CLI that supports its commands. Set `FACTORY_CLI`, `FACTORY_CLI_SHA256`, `FACTORY_CLI_WRITE` and `FACTORY_CLI_TRUSTED`. The previous variable names are no longer read. Documents and images only show sample projects.

- Connect and clone projects [in Docker](projects/project-overview.md#projects-in-docker). The image now contains Git and keeps projects in the new `projects` volume. It still has no Flutter, so the setup guide skips the checks there. Folders of another user account are explained instead of being called unreadable.

- A [setup guide](projects/setup-check.md#setup-guide) on the start page leads administrators from the sign-in through the first project and the first check to the first order. It explains the result, continues after an interruption and can be hidden.

- [Clone a project](projects/project-overview.md#clone-a-project) from GitHub under **Projects → Checkouts**. The factory downloads it into a folder of your choice, checks it and connects it. Private projects use the GitHub sign-in without storing the token.

- Connect project folders in the web dashboard under **Projects → Checkouts**. Administrators choose a folder on the server and the factory recognizes their projects, without a JSON file or environment variable. Operators can still [fix the folders](projects/project-overview.md#fix-the-folders-on-the-server) with `FACTORY_WEB_CHECKOUTS`. If you already run the server with `FACTORY_WEB_TOOLS=1` but without that file, administrators can now run checks in every folder they connect.

- License Software Factory under the [Apache License 2.0](../LICENSE). Docker images, archives and Windows packages now include the license and the [third-party notices](THIRD_PARTY_NOTICES.md).

- Add guides for [contributing](CONTRIBUTING.md) and [reporting vulnerabilities](SECURITY.md) in English and German. Restore the "MIT License" heading in the [Warp notice](THIRD_PARTY_NOTICES.md), which a translation had changed.

- Prepare [2.0.0-rc.12 for Docker](releases/2.0.0-rc.12.md) with GitHub sign-in and without personal projects.

- Include a Flutter check in the quality view right after it was recorded. It could be missing for up to one second.

- Rehearse installation, update, rotation, background, process loss, permission withdrawal and two variants on a disposable Android emulator with [`factory android-rehearsal`](platforms/android-rehearsal.md). A new [sample app](../examples/device_cards/README.md) provides synthetic data, Demo and Live variants and a macOS sandbox check.

- Sign in [with GitHub](projects/github-login.md) instead of a username and password on the web, in the Windows app and in the React client. Everyone manages the Flutter projects of their own account. The fixed repository owner is gone. Link existing password accounts once with `access link-github`.
- Ship no personal projects. The bundled catalog now holds the factory and invented samples of `sample_apps`. Everyone sees the Flutter projects of their own GitHub account. The Python reference accepts any GitHub account, the default administrator is `admin`, and server folders in `FACTORY_WEB_CHECKOUTS` work with personal projects. If you use Warp or fixed CLI targets, [enter your own repositories](starters/flutter-projects.md#the-bundled-catalog).
- Watch the GitHub sign-in guide as a video in [English](videos/github-login-en.mp4) or [German](videos/github-login-de.mp4). The README now covers the client ID, roles and common sign-in problems.
- Play both sign-in videos directly in the README. The video files shrink from 8 MB to 2 MB.

- Verify the selected filename and checksum before showing a successful Flutter backup trial. Announce failed trials and allow a retry after the snapshot is sealed.

- Rehearse a surviving [daily board backup](projects/board-backups.md#daily-retention) before desktop cleanup. A valid checksum alone cannot detect invalid milestone dates.

- Keep the last usable daily backup when a newer file has pending SQLite changes. Apply the same [snapshot checks](projects/board-backups.md) to listing, rehearsal and retention.

- Follow dependencies of bundled Windows DLLs in the [offline inspection](platforms/windows-bundle-audit.md). Report missing runtimes and block incompatible or ambiguous local libraries.

- Keep a failed platform retry visible when earlier Dart builds stored fractional times. Validate the stored timestamp against the report and require whole UTC seconds on new v1 imports.

- Link reference fixtures and observed Dart results by source line and test ID. Check each generated variant and require both browser runs.

- Exercise [engine upgrades and rollback](platforms/windows.md#upgrade-and-return-to-the-previous-engine) with two separate packages and a detached backup. Include CLI tests in the Dart quality plan.

- Withhold the phase 101 export when a stored task has an invalid priority. Keep independent reports available and distinguish a completed backlog from an empty source.

- Preview local Flutter projects without requiring a registry. Reject empty, oversized and non-file GitHub token paths during setup checks.
- Restrict portable profile data to the permitted tables and operation kinds, including verification against caller-supplied records.
- Add a [method-level test index](contracts/test-cases.tsv) and regressions for task guidance, pilot decisions, package cancellation, repair limits, session expiry, localization and legacy issue-link restores.

- Clear package update actions and announce a retry when a security report is incomplete. Keep the last preview closed until a fresh valid report is available.
- Check the reviewed Compose inputs for both server distributions and the optional n8n overlay when creating portable ZIPs.

- Keep terminal cancellation available during a status poll. Only send the queued request if the same job is still running. Expose status and command output to browser accessibility tools.

- Announce rejected account changes as alerts and exercise scoped viewer creation in Chromium, Firefox and WebKit. Verify saved project access after logout and a fresh login.
- Reject device results from released reservations, even when the owner and revision match a later reservation.
- Check revision conflicts and session invalidation during container and desktop restart rehearsals. See the [Dart platform guide](platforms/platform-acceptance.md).

- Localize the four public incident stages in the Flutter status view. Preserve operator messages and keep the component filter within the available width on narrow screens.
- Keep keyboard focus on status history in Firefox when Home or End changes the selected day. Tab then reaches the date selector.
- Ignore impossible calendar dates, invalid clock values and malformed steps when sorting local run reports. Keep valid UTC offsets and full operator history.
- Match historical rounding in coverage, pilot, utilization and duration reports. Keep coverage gates based on exact line counts, even when the displayed value rounds up to the threshold.
- Give the status date control its own accessible name and announce daily measurements separately. Check keyboard navigation and combined incident filters in the compiled web application.
- Detect a standalone Dart SDK on runners without Flutter. Show Python in environment comparisons only when a stored profile contains it.
- Use Dart for Factory library calls, embedded dashboards and saved order plans by default. Keep the explicit reference mode and the existing release evidence checks.

- Keep public methods and functions visible after multiline named parameters in package API reports. Reject stale consumer results and require SDK evidence for the selected workspace member.
- Restore the `origin` status when scheduled Flutter checks detect an untrusted Git destination. The monitor blocks the run without exposing the URL.

- Announce sign-in failures and conflicting edits in the shared Flutter dashboard. Check the visible web alert after the editor closes.
- Exercise sprint rollover, verified JSON downloads, replacement of acceptance evidence and release confirmation in the [compiled web client](architecture/pure-dart-migration.md#compiled-dashboard-checks).
- Compare desktop tasks with real React mutations, test detached database recovery across cold starts and select the Dart installation by default in the Windows observer. Keep the compatibility observer available with `--reference`.
- Check release review output, confidential fields and exit codes against the reference command.

- Ignore delayed responses after sign-out and verify that stale edits cannot overwrite newer revisions. Check viewer restrictions in the compiled dashboard app on Chromium, Firefox and WebKit.
- Dispatch identical fixtures to local runners with `journey-run` and check reviewed positive and negative examples with `journey-demo`. Pin transferred visual references with `--baseline-sha256`.
- Check previous Windows variant identities before reusing product names and data folders. The runtime example refuses to adopt existing unmarked data.

- Run first-party quality and browser checks with Dart, including Flutter widgets in Chromium and release journeys against Shelf on three engines. Run server suites in bounded groups to release temporary kernels. Reference comparisons remain opt-in.

- Install SoftwareFactory and n8n on Linux ARM64 with the [Pi launcher](../infrastructure/pi/README.md). Back up existing volumes before adoption, resume interrupted imports and test the connection before starting the editor. GitHub reads and Flutter execution are separate opt-in configurations.

- Build the default registry images and Windows release assets with Dart and Flutter. Validate image revisions, platforms and archive digests before publication. Keep the existing reference profile separate.
- Run Flutter and Shelf by default in v2 web acceptance reports. Preserve v1 imports and explicit reference runs. Verify Linux profile transfers and restore across AMD64 and ARM64.
- Exclude occupied devices from matrix previews and reject actions for obsolete targets. Test n8n workflow persistence on an isolated Compose project.

- Compare isolated Flutter and Dart SDK installations using resolved workspace locks. The CLI and Shelf now use the same checkout inspection and reject linked test roots.
- Exercise the Flutter dashboard transport, status page and task entry in three browser engines. The desktop self-check now verifies the compiled engine against temporary profiles before starting Flutter tests.

- Verified Shelf permissions and response contracts across all reference GET and POST routes. Keep Flutter job evidence bound to the selected branch and prevent overlapping foreman assignments.
- Fixed offline notes starter generation, stale desktop profile starts and the administrator automation menu. Load the packaged Geist fonts on the Windows host.
- Prepare Linux server bundles without a running Docker daemon. The default Compose deployment builds Dart and uses a separate volume. Use `compose.reference.yaml` and the original project name to reopen a reference board.
- Preserve terminal key masking across oversized lines and keep the last verified daily backup if newer copies are damaged.

- Switch between German and English beside the light/dark control on the Flutter dashboard, sign-in, setup and status views. Preferences stay local to the browser or Windows user and preserve the active screen and form values.
- Added matching English and German guides, dashboard captures, setup commands, architecture diagrams, verification steps and troubleshooting to the [README](../README.md).

- The CLI, local dashboard, portable launcher and local Windows builders now select Dart by default. Use `--reference` or PowerShell `-Reference` for compatibility runs. Existing production profiles require separate migration checks.
- Added offline workspace plans and Flutter web candidates with per-asset verification. New build proofs identify the running Dart VM even when Python is installed. Verification still accepts legacy v1 proofs.
- Switched the default Warp worker to the Flutter runner. Extended Dart checks for all 17 stages, manual approvals, repair limits, project origins, skill metadata and knowledge scope.
- Ported desktop replay, starter, project overview, terminal receipt and update deferral regressions.

- Added eight optional n8n workflows, project-scoped Dart triggers, a local notification inbox and the shared Flutter Automation panel. Existing approval and release decisions remain manual.
- Dart Compose ZIPs now include the n8n overlay, setup guide and reviewed templates. Checkout subprocesses drop n8n environment variables.

- Added v2 package proofs for Dart-only release builds. The verifier still checks existing v1 proofs with their original host requirements.

- Moved local candidate packaging, SDK rehearsals and worker receipt uploads to Dart. Existing v1 trial evidence and pending SQLite receipts remain readable. Hardened the preview server against normalized parent paths.

- Moved the v1 web acceptance command to Dart. Use `--reference` for the Python fixture and a separate output file for the Shelf run.
- Added Dart Compose archives for Linux AMD64 and ARM64, with a prebuilt Flutter client, revision checks and platform-specific server libraries. The reference ZIP now includes tracked extension and acceptance modules.
- Added offline board recovery with a checksum-bound preview, explicit confirmation and a safety copy. Added concurrency checks for task dependencies and milestones, and exercised sprint transfers and closed views in the Flutter browser.
- Ported loopback fixtures, committed package checks and paired Flutter JS and Wasm builds. Added contract tests for 430 acceptance examples and 43 failing inputs.

- Switched the roadmap, Windows installer probes and PE preflight to Dart. Added direct checks for 19 report commands and verified that worker staging publishes only approved Git blobs. Removed the corresponding Python tools and ported test files.
- Ported the 30 reference web contracts to Dart Playwright with isolated sessions and an event log check for missing or skipped cases. The same Dart cases exercise the Python and Shelf fixtures. Removed the TypeScript suites and npm Playwright driver after all three browser engines passed on both fixtures.
- Closed the Flutter login autofill context after authentication and discarded abandoned forms. Added checks for retained password fields after sign-in and sign-out.
- Restored manual checks for verified projects before their initial commit and added native Flutter scheduling, cancellation, rollback and history tests.
- Enabled Dart quality plans for saved Factory orders in the native dashboard and via `factory order plan FILE --board --dart-engine`. Existing order versions and approvals are preserved.
- Added a separate Dart Compose profile, interactive container account setup and an in-process Dart health command for the read-only dashboard image.
- Added `doctor --dart-engine` and an opt-in Factory quality plan with locked dependencies, routing and knowledge checks, Dart suites and a temporary native desktop engine.
- Ported host comparisons, isolated Flutter sessions, offline container tests, template upgrades and rollback copies, crash diagnostics, runner endurance and issue reconciliation. Rehearsals use disposable data and leave release decisions to reviewers.
- Added pinned HTTP, SQLite and CLI compatibility fixtures, a shared Pub workspace and a three-platform CI matrix. Python remains required for legacy commands.
- The Dart operator now plans and executes SDK checks for registered projects and local Flutter packages. It validates fresh LCOV data and checks HEAD, the index and untracked files before accepting a run.
- Introduced the opt-in Shelf and Drift service with role-scoped tasks, milestones, migration backups, recovery rehearsal, operations and paired Git checks. Linked Flutter web and private desktop transports share the existing widgets.
- Added local Pub advisory comparison, lockfile rehearsals, quality summaries, versioned orders, monitor schedules, campaign decisions and release build verification. GitHub publication requires explicit administrator approval.
- Added a native portable trial, isolated profiles, confirmed administrator rename and a relocation check. The default portable archive retains the Python engine and now includes its imported modules.
- Added a separate Windows trial installer and Linux container images. No production cutover or new stable release.
- Added Dart evaluators for 280 lab tools, 100 report phases and 46 trial phases. Added isolated starter builds, feature patch verification, offline rehearsal archives and contract checks for 103 operations sections.
- Added first-run checks, backup trials and bounded acceptance imports to Flutter web. Added fresh Chromium profiles and browser testing with the Dart Playwright client.
- Moved Windows packaging, installer measurement and prerelease validation into Dart. Added Docker volume recreation, versioned Flutter asset hashes and a shared platform evidence schema.
- Added an inventory of remaining legacy sources, runtime references and native launchers. Python and the current web build remain available pending parity and platform verification.

## Project completion · 20. December 2026

- The Final PR series Complements, among others, Flutter testing, offline synchronization, test data, restart and separation of user profiles.
- [Bench and pending work](closeout/2026-12-20.md) are documented. There is no new binary release or stable release.

## Not yet published · Phases 52–70

- [Operations](operations.md) in React and Flutter with queue, timeline, budget limits and traceable repetitions.
- Reports for test stability, PR comparisons, campaigns, artifacts and test environments. GitHub jobs without started steps are shown separately.
- Test computers receive project-related one-time codes and temporary reservations. A local SQLite database buffers unconfirmed events.
- [Pilot acceptance](history/phases/phase-59.md) and [Stable decision](history/phases/phase-60.md) Deferred. No version change.

## Not yet published · Phase 51

- The [Approval center](projects/approvals.md) shows under tasks all accessible orders with specification, changes, proof and decision-making process.
- Admins and operators can share, return for revision or stop third-party versions with reasons. The review release requires a test proof.
- The safeguard shall contain the decisions. Older backups remain legible.

## Not yet published · Phase 50

- The [Test run](projects/order-plan.md) shows for each saved version the planned workers, their tasks and the intended examinations. Web and Windows point to conflicts and missing SDKs.
- `factory order plan FILE [--board]` Deliver the plan as JSON. The simulation does not start workers and does not give approval.

## Not yet published · Phase 49

- [Factory orders](projects/work-orders.md) Create from tasks in Web and Windows, check, export as JSON and compare with previous versions.
- The CLI reads order files with `factory order read`. With `--board` In addition, it checks the stored version. Board backups contain the order versions.

## Not yet published · Phase 48

- [Personal Board Views](projects/board-views.md) in Web and Windows with filters, sorting and optional start view. The results take current releases into account.
- README diagrams, Word Cloud and project structure adapted to the web colors. [Mermaid sources and guidance](diagrams/sources.md) remain available.

## Not yet published · Phase 47

- [Sprint planning](projects/milestones.md) Complemented with project releases, milestones, backlog and final preview in Web, Windows and CLI.
- Board and overview show progress, overdue and blocked cards, and separately counted archived tasks. The Board backup includes the planning.

## Not yet published · Phase 46

- [Conditions](automation/task-dependencies.md) Complemented for tasks in Web, Windows and CLI. Blocked cards can be filtered and show open predecessors.
- Moving, Archiving and Restoring Consider Dependencies. Old cards remain usable without follow-up care.

## Not yet published · Phase 45

- [GitHub-Issues](projects/issue-links.md) Preview in Web and Windows as local tasks. Repeated imports open the existing card.
- Source, last retrieval and outdated data are displayed on the map. Board backups contain the links.

## Not yet published · Phase 44

- [Platform audits](platforms/platform-acceptance.md) Added for persistent Docker volumes and fresh Windows profiles.
- Web and desktop show imported evidence per commit, architecture and environment. Emulated runs leave hardware acceptance open.

## Not yet published · Phase 43

- [Board backups](projects/board-backups.md) with SHA-256, Schema and isolated import sample in web and Windows.
- Offline recovery with explicit confirmation, reversion and log-off of all sessions.

## Not yet published · Phase 42

- [Establishment check](projects/setup-check.md) for admins in web and Windows with targeted notes and JSON export.
- If Git or Flutter is missing, the course and update remain available in the check dialog.

## Not yet published · Phase 41

- [Local web acceptance](delivery/local-acceptance.md) with separate results for Build, HTTP, Chromium, Firefox, WebKit, AMD64 and ARM64.
- Admins can import reports into React and Flutter Desktop. Another commit is marked as obsolete.

## Not yet published · Phase 40

- In the web version, daily values can be checked by keyboard or date selection and incidents can be filtered by component and time period.
- A change to the Changelog resets the confirmation and all three check marks of release sharing.
- Own tests for three browser engines and for Docker on AMD64 and ARM64 supplemented.

## Not yet published · Phase 39

- [Web-Dashboard](https://github.com/jonasermert/SoftwareFactory/blob/42d815adb8c065e38e26012fee9ec00cd3e6c0fb/apps/web/README.md) and public status page to React, TypeScript and Tailwind CSS.
- The local build is needed Node.js 24 and npm. The Docker image compiles the surface in a separate build stage. Desktop and local data are preserved.

## 2.0.0-rc.10 · Docker Compose

- One-command start with multi-stage Flutter build and persistent data volume.
- Docker ZIP with prebuilt interface, portable start file, favicon and account renaming.

[Docker instructions](../infrastructure/README.md) · [Release Notes](releases/2.0.0-rc.10.md)

## 2.0.0-rc.9 · Phase 20

- Pilot overview of projects, role-based decisions and local audit records.
- `factory campaign refresh` and `factory campaign evidence` For the coupled regression tests.
- The release check requires a current proof from the local state for a successful campaign.

[Pilot protocol](pilots/phase-20.md) · [Release Candidate](releases/2.0.0-rc.9.md)

## 2.0.0-rc.8 · Phase 19

- Local indexing of selected documentation and source texts with committed references.
- Hybrid search with word contexts, word search and JSON source packages via dashboard and CLI.
- Separate release of `FACTORY_KNOWLEDGE` and locked with deviating head. The previous note search remains available.

[Installation and acceptance](releases/2.0.0-rc.8.md)

## 2.0.0-rc.7 · Phase 18

- The Dashboard API now requires a login. Create the first account once with `factory access init-admin admin`.
- Four roles, project releases, profile and password change, session revocation and local audit log.
- CLI and direct database access require a trusted host.

[Upgrade and Return](releases/2.0.0-rc.7.md)

## 2.0.0-rc.6 · Phase 17

- Interactive time series, status details and average maturities for days, weeks and months.
- Project and worker comparison with separate measurement data for costs and utilization.
- JSON and CSV export via dashboard and `factory analytics`.

[Instructions for acceptance](releases/2.0.0-rc.6.md)

## 2.0.0-rc.5 · Phase 16

- GitHub View for pull requests, reviews, issues and commits with search and direct links.
- One-time JSON retrieval via `factory github KEY`. The dashboard requires the explicit activation via `FACTORY_GITHUB`.
- Separate cache per project with timestamping and outdated data.

[Instructions for acceptance](releases/2.0.0-rc.5.md)

## 2.0.0-rc.4 · Phase 15

- Tasks can be prioritized, filtered, moved and archived.
- Cards get deadlines, categories, labels, worker, markdown preview, checklists, subtasks and comments.
- `factory tasks` and Dashboard share a SQLite database of revisions and history.
- Secure the database before automatic migration. [Upgrade and Return](releases/2.0.0-rc.4.md)

## 2.0.0-rc.3 · Phase 14

- Conditional HTTP queries and a local cache for unchanged reports.
- Adjustable update, pauses and reconnection in the dashboard.
- Bell with up to 50 local messages, problem filters and jump to the project.
- Writing conflicts load the current card without re-attempting to write.

[Instructions for acceptance](releases/2.0.0-rc.3.md)

## 2.0.0-rc.2 · Phase 13

- CLI and Dashboard Read Test Reports Chronologically and Use Common Validation Rules.
- The Run View provides project, status and commit filters, exit codes, duration and coverage comparisons.
- New package check with archive control, checksums and separate manual acceptance list.
- The CLI provides `logs --follow` now summarized data with reference to the original file.

[Instructions for change and acceptance](releases/2.0.0-rc.2.md)

## 2.0.0-rc.1 · 18. December 2026

- Release reports with conflicting coverage, incorrect interpreter or invalid exit codes are rejected.
- Dashboard reports are normalized in UTC. Defective entries do not block the rest of the view.
- Bright Flutter layout with local mind fonts, adaptive navigation and drawn test status.
- Common version number for CLI and dashboard as well as local package construction with manifest and checksums.

[Removal and change of direction](releases/2.0.0-rc.1.md)

## Phases 10 until 12

- Adaptive Flutter Web Dashboard Complemented with Project Filters, Maps, Worker Directory and Testing.
- Prepared local API, persistent tasks, compose profile and manual Mac buildscript.
- Cross-project planning with dependency graph, separate git worktrees and read PR exam integrated.
- Dart CLI adds dashboard and campaigns. README and acceptance plan updated.

## Phases 7 until 9

- Drafts for Release Notes, README, Changelog, PR text and package version bound to the verified commit.
- Project knowledge supplemented with local full text search, source verification and versioned warp skill.
- Dart CLI integrated for local project paths, exams, history reports and GitHub read access.
- German and English instructions, diagrams, schedule and reproducible CLI test updated.

## Phases 4 until 6

- Specialised consulting, documentation, QA, security testing, diagnosis and release assessment complemented.
- Additional Flutter Suites, LCOV testing and optional minimum value introduced.
- Opt-in format correction with test limit and retest integrated.
- Merged missing previous project files and revised all flowcharts.

## Phases 1 until 3

- Local contract tests and checked settings for execution restored.
- Project registry with Git target check and synchronized filters for both warp events.
- 14 Flutter and dart skills added, plus two specialized implementation workers.
- Local audit plans with preview, cancellation, time limit and JSON report introduced.
- DemoButton and DemoExpenses included as separate pilot profiles.
- Bilingual entry, test protocol and [Strengthening plan](ROADMAP.md) Complete.

## Starting point

Single factory for GitHub issues with approval of specification and independent review.
