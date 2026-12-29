# Software Factory · Strengthening plan 2027

[Transfer of operations](docs/handbook.md) · [Acceptance 61–99](docs/acceptance-100.md)

## Phases 501–1000 · From pilot project to continuous operation

| Stage | Target |
|---|---|
| 501–600 | Project uptake and daily development |
| 601–700 | Flutter architecture and user experience |
| 701–800 | Automated quality and equipment |
| 801–900 | Order management and supply chain |
| 901–1000 | Operation, restart and overall removal |

The first task is to compare the open partial implementations with the reference projects. The planning does not require a general release of the previous phases.

## Phases 208–500 · Expansion of the Flutter Software Factory

The first stage makes the operational readiness of the project terminal visible, protects sensitive expenses and couples orders to the session. This is followed by templates, architecture, tests, platforms, package maintenance, worker and delivery. The last ten phases examine the overall process of approved reference projects. Planning does not set publication dates.

### Flutter-Starter · Phases 215–220

[Isolated creation](docs/starter-build.md) · [Riverpod, local storage and testing](docs/notes-starter.md) · [Confirmed takeover](docs/starter-publish.md) · [Origin and repeatability](docs/starter-provenance.md)

The local process sample checks the flow and file stock with a test program. For the acceptance of the generated app, Flutter analysis, tests and execution on a target device are separately pending.

[Operations 221–500 With functions and open sampling](docs/lab-coverage.md)

## Phases 201–207 · Flutter projects in the terminal

In the Software Factory, you choose a linked Flutter or Dart project. The factory starts the project CLI in the associated package folder. The browser uses the dashboard host, the Windows app uses the local desktop process. On both systems, the command selection remains the same.

| Phase | Result | Check |
|---|---|---|
| 201 | Roadmap for Flutter Development with project CLI | Check all links and dependencies. |
| 202 | Integrating CLI Process for Web and Windows | Success case, error, shell input, third-party session, deviating Git target and cancellation test. |
| 203 | Install project terminal in the React webapp | Supplement web test for change, input, output and termination. |
| 204 | Install project terminal in the Windows app | Widget Test with Controlled Desktop Transportation Supplement. |
| 205 | Create Flutter Code from Confirmed CLI Preview | Preview, check outdated confirmation, repetition, unauthorized names and protected files. |
| 206 | Connecting workspace, dependencies and Flutter checks in the terminal | Arguments, project release and testing boundaries between analysis and execution. |
| 207 | Terminal and private project CLI take off together | Provide local process and transport tests with a test program, as well as a separate acceptance option for the real CLI. Identify missing SDKs. |

### Workflow

1. Check with `cli info` Packet identity. `cli build list` Shows possible build goals.
2. Check for a monorepo with `cli workspace list --format json` the packet boundaries and with `cli workspace check --changed --dry-run` the circumference. [Pub Workspaces](https://dart.dev/tools/pub/workspaces) Share the dependency resolution. Changes to the common lockfile therefore deserve an check across packet boundaries.
3. Create a preview with `cli generate feature login --dry-run`. Check the planned files against the [Flutter architectural recommendations](https://docs.flutter.dev/app-architecture/recommendations). Disconnect UI and data access, check the interfaces and add tests for the respective feature.
4. Make changes only after confirmation. Guidance `cli check` only in trusted working copies from. Then check the git diff.

### Integration

Phase 202 Provides joint transport. Thereafter, it may be possible 203 until 206 Independently integrated. 207 checks the connected stand. Terminal expenditures are volatile. A successful local exam does not give approval and does not publish an app.

## Existing development plan

Version numbers are targets. The phases 52–70 Complementary to the [Operations](docs/operations.md). [2.0.0](docs/releases/2.0.0.md) is the first stable release and covers Docker. Pilot acceptance, native Windows acceptance and tests on a physical Raspberry Pi are still open. The schedule begins with the acceptance of the already developed profiles. It does not contain publication dates.

| Phase | Target | Result and acceptance criterion | Revision |
|---|---|---|---|
| 1 · v0.2 | Fundament | Validate settings, restore tests and set abort, budget and handover. Invalid boundaries must fail. | Locally tested |
| 2 · v0.3 | Multiple repositories | Register three goals, synchronize both triggers, block unknown projects and incorrect fetch and push goals. | Locally tested |
| 3 · v0.4 | Flutter and Dart | 14 Skills, own runner, analysis, tests and two pilot profiles. Both pilots still need a real warp run. | Profiles checked, acceptance open |
| 4 · v0.5 | Specialist roles | Use ten additional workers depending on the job. Lead Markdown without SDK build through the release process. | Blueprint checked locally, Warp acceptance open |
| 5 · v0.6 | Quality | Assign mandatory evidence, select gold, accessibility and integration tests, evaluate LCOV. | Locally tested, equipment testing open |
| 6 · v0.7 | Error correction | Limit local format correction and re-examine technical errors via diagnosis and builder. | Format flow simulated, warp run open |
| 7 · v0.8 | Release preparation | Version proposal, Markdown fragments, auditable manifest patch and PR draft. Publication remains separate. | Locally tested |
| 8 · v0.9 | Project knowledge | Sources with SHA-256 Check, search project-related and generate the skill for warp. | Locally tested, Warp removal open |
| 9 · v1.0 | Dart CLI | Locally service project paths, test plans, progression, knowledge search and release preparation. | Development status compiled and tested |
| 10 · v1.1 | Flutter-Dashboard | Overview, project filters, tasks, workers and test runs. Live costs and releases remain external. | Web build and widget tests passed |
| 11 · v1.2 | Self-hosting | Local API, SQLite, Compose Profile, Manual Mac Build. Check operation on own hardware. | API tested locally, Pi and Mac open |
| 12 · v2.0 | Several projects | Contract, Worktrees, Dependencies, Review and Report Review per PR. | Local campaign tested, GitHub live sample open |
| 13 · 2.0.0-rc.2 | Diagnosis and acceptance | Common process, detailed analysis and evidence linked to the package. | Locally tested, external decreases open |
| 14 · 2.0.0-rc.3 | Updating and communications | Show new runs and cards, pause queries, reconnect when errors occur, and handle write conflicts without repetition. | Locally tested, browser acceptance open |
| 15 · 2.0.0-rc.4 | Task board | Migration, priorities, deadlines, comments, archive and CLI with joint version review. | Locally tested, equipment acceptance open |
| 16 · 2.0.0-rc.5 | GitHub in the Dashboard | Compare PR, Review, Head-SHA, Issues and Commits with GitHub. | Locally checked with test data, live comparison open |
| 17 · 2.0.0-rc.6 | Analysis | Time series, project and worker comparison, costs and load with measurement coverage. | Locally tested, external measurements open |
| 18 · 2.0.0-rc.7 | Application and rights | Roles, project-related clearances, session revocation and audit log. | Locally tested, browser and device acceptance open |
| 19 · 2.0.0-rc.8 | Project knowledge | Local context vectors, sources on the Git commit, project-related search and JSON for agents. | Locally tested, pilot acceptance open |
| 20 · 2.0.0-rc.9 | Coupled pilot acceptance | Issue, Spec, Review and Run Report per Commit with comprehensible decision and order. | Two Draft PRs open, acceptance pending |
| 21 | Windows-Desktop | Shared Flutter dashboard and local engine in portable package. | Surface and engine tested locally, Windows build open |
| 22 | Windows windows | Info area, foreground mode and optional autostart. | Flutter dialogue tested with simulated Win32 channel, native acceptance open |
| 23 | Data and restart | SQLite backups, import, migration, profile change, diagnosis and limited restarts. | Flutter and Engine tested under Linux, Windows acceptance open |
| 24 | GitHub-Sync | Find your own Flutter projects, assign renamed repositories and save the history per profile. | GitHub responses simulated, Windows and Live acceptance open |
| 25 | Windows Release | Setup EXE, portable ZIP and SHA-256 from GitHub Releases. | Packaging Prepared, Windows Build and Release Open |
| 26 | [Version and Updates](docs/windows.md#version-and-updates) | View the installed version locally and compare full Windows releases. | Dialogue and comparison tested locally. Windows installation and live query open. |
| 27 | [Local checkouts](docs/windows.md#local-checkouts) | Check your own Flutter checkouts, assign them and open them in the editor. | Local Git and Flutter tests passed. Windows Folder Selection and EditorStart Open. |
| 28 | [Flutter tests](docs/windows.md#flutter-tests) | Analysis, tests, live output, cancellation and progression after commit. | Tested under Linux with real Flutter SDK and temporary project. Windows acceptance open. |
| 29 | [Project overview](docs/project-overview.md) | Filter analyses, tests, working copies, PRs and issues by action. | Web API, Flutter Surfaces and Portable WebStart Checked Locally. Native Windows and GitHub Live Test Open. |
| 30 | [Project monitoring](docs/monitoring.md) | Schedules per project, local commit detection, error messages, quality statistics and package overview. | Tested under Linux and in Flutter Widget tests. Native Windows Acceptance Open. |
| 31 | [Flutter error diagnosis](docs/diagnostics.md) | Classify errors, open source points, compare last success, create tasks and repeat individual tests. | Tested on Linux with Flutter, Web API and Widget Tests. Native Windows and Editor Acceptance Open. |
| 32 | [Repair assistant and Flutter Bench](docs/repair-bench.md) | Check source code and git diff, confirm individual changes, recheck and reset. Compare official agent results. | Checked locally with Git and Flutter. Native Windows Acceptance Open. |
| 33 | [Factory Bench](docs/factory-bench.md) | Repeat analysis or tests, compare success rates and runtimes, detect declines and export metrics. | Flutter series tested on Linux, Widget tests and Web build. Browser and Windows acceptance open. |
| 34 | [Benchmark-Center](docs/benchmark-center.md) | Plan series, set minimum quota and maturity limit, check alerts and long-term trends. | Web API, Desktop Adapter, Widget Testing and Web Build Tested on Linux. Native Windows and browser acceptance open. |
| 35 | [Quality Dashboard](docs/quality-dashboard.md) | Compare Flutter projects through analysis, testing and line coverage. Examining heat map and technical debt. | LCOV measurement, web API, desktop adapter, widget testing and web build tested under Linux. Native Windows and browser acceptance open. |
| 36 | [Dependency Manager](docs/dependency-manager.md) and [System status](docs/status.md) | Compare package statuses, test updates before takeover and evaluate the component history over 90 Check days. | Offline upgrade, local status API, Flutter testing and web build tested on Linux. Native Windows and browser acceptance open. |
| 37 | [Security Center](docs/security-center.md) | Compare Pub Dependencies with OSV, Check CVEs and Risk Levels, and Take Controlled Security Updates. | OSV Live Match, Web API, Flutter Testing and Web Build Tested on Linux. Native Windows and browser acceptance open. |
| 38 | [Release Manager](docs/release-manager.md) | Schedule version and changelog, create builds with checksum and publish them to GitHub after manual sharing. | Real Flutter Web build and release process tested under Linux. GitHub writes were simulated. Windows, Android and browser acceptance open. |
| 39 | [React web version](apps/web/README.md) | Switch Dashboard and Public Status Page to React, TypeScript and Tailwind CSS. The desktop app still uses Flutter. | Production Build and Chromium Testing Tested on Linux. Docker and other browser acceptances open. |
| 40 | [Web acceptance](apps/web/README.md#tests) | Make status history accessible, reset shares after changes and check browsers and containers separately. | 36 Pass browser checks on Linux. Docker take-off see [Workflow](.github/workflows/web-acceptance.yml). |
| 41 | [Local acceptance](docs/local-acceptance.md) | Web build, HTTP, three browsers and both Docker targets locally check. Import report to web and Windows. | Local browser and HTTP run. Real Docker and native Windows acceptance open. |
| 42 | [Establishment check](docs/setup-check.md) | Check server, browser and Windows host separately. Export cleaned report and re-check after corrections. | API, three browsers and Flutter tested under Linux. Native Windows file dialog open. |
| 43 | [Board backups](docs/board-backups.md) | SHA-256 and check scheme, sample recovery in isolation and play back offline if necessary. | Test profile, three browsers and Flutter tested under Linux. Native Windows Acceptance Open. |
| 44 | [Platform acceptance](docs/platform-acceptance.md) | Sign-in, status and board after container change, as well as Windows installation, local test and recovery sample measurement. | Examiner and report import tested locally. Raspberry Pi, AMD64-Docker and Windows Open. |
| 45 | [GitHub Issues and Tasks](docs/issue-links.md) | Confirm preview and open the same card after re-importing or renaming. | Simulated GitHub responses, three browsers and Flutter tested on Linux. |
| 46 | [Conditions and blockades](docs/task-dependencies.md) | Link dependencies in the project, reject circles and recalculate blocks when reopened. | CLI, three browsers and Flutter tested under Linux. |
| 47 | [Milestones and sprint planning](docs/milestones.md) | Plan goals and timeframes, evaluate progress and preview open maps. | CLI, three browsers and Flutter tested under Linux. |
| 48 | [Personal views](docs/board-views.md) | Secure filters and sorting per account and check the project shares when opened. | Change of account, revocation of rights, restart, narrow and wide views checked. |
| 49 | [Factory orders](docs/work-orders.md) | Derive an order from the map, check input and checkout and compare versions. | Export and CLI, three browsers and Flutter tested under Linux. |
| 50 | [Test run](docs/order-plan.md) | Compare workers and audits of a job composition in advance. | Four reference jobs and plan comparison checked via CLI, HTTP and desktop engine. Native Windows Acceptance Open. |
| 51 | [Approval center](docs/approvals.md) | Examine specifications and reviews across projects and make reasoned decisions. | Two accounts, modified version, git-stand, parallel decisions and restore checked. Native Windows Acceptance Open. |
| 52 | [Queue](docs/phase-52.md) | Sequencing, starting and cancelling approved git tests. | Double start, revoked release and restart checked locally. |
| 53 | [Timeline](docs/phase-53.md) | Handovers, time intervals, gaps and reports by run ID. | Delayed and duplicate events checked. |
| 54 | [Budgets](docs/phase-54.md) | Control time and cost limits per project and currency. | Reservation and one-time booking checked. |
| 55 | [Test stability](docs/phase-55.md) | Group comparable results and prepare a local task. | SDK change, cancellation and changing results tested. |
| 56 | [PR quality](docs/phase-56.md) | Compare findings and coverage between base and head. | Missing data and modified SHA checked. |
| 57 | [Campaigns](docs/phase-57.md) | Show predecessors, target industries and next test task. | Branching, missing access and cycles checked. |
| 58 | [Artifacts](docs/phase-58.md) | Bind inventory and reports to a file and check them offline. | Manipulation and deviant commit checked. |
| 59 | [Pilot protocol](docs/phase-59.md) | Check DemoButton and DemoExpenses in the order provided. | Deferred. Both PRs contain only the specification. |
| 60 | [Stable decision](docs/phase-60.md) | Assign acceptances to a candidate and name open duties. | Technically deferred. Personal decision and hardware missing. |
| 61 | [GitHub Actions](docs/phase-61.md) | Distinguishing failures before the first step from test errors. | Two real runs evaluated. Cause unknown. |
| 62 | [Test matrix](docs/phase-62.md) | Compare Local, Hosted and Native Evidence Per Commit. | Separate origin and missing ARM64 checked. |
| 63 | [Repeat](docs/phase-63.md) | Select missing steps before re-check. | Changed status and double confirmation checked. |
| 64 | [Test environments](docs/phase-64.md) | Compare tools, architecture and lock files. | Profile change and adjusted export checked. |
| 65 | [Reproduction](docs/phase-65.md) | Re-adjust an error on the original and corrected status. | Local git test with void space defects passed. |
| 66 | [Testing machines](docs/phase-66.md) | Register projects, platforms and capacities. | Simulated Pi, Windows and Mac profiles. |
| 67 | [Compounds](docs/phase-67.md) | Accept one-time code, confirm fingerprint and revoke access. | Local profiles checked. Hardware connection open. |
| 68 | [Allocations](docs/phase-68.md) | Choose a suitable destination and reserve it for a limited period of time. | Competing calls and audited processes. |
| 69 | [Isolated test](docs/phase-69.md) | Check in private clone and transmit a report. | Two commits in parallel and local changes tested. |
| 70 | [Restarting](docs/phase-70.md) | Submit missing confirmations and clarify delayed results. | Connection disconnection and restart checked locally. |

## Desktop expansion

| Phase | Was du danach tun kannst | Acceptance |
|---|---|---|
| 26 · Windows acceptance | The [Update-Dialog](docs/windows.md#version-and-updates) Check with a real release. | On Windows 11 Install, open, update and remove from the Start Menu. Tasks and profiles are maintained. |
| 27 · Windows acceptance of working copies | DemoMeals, DemoBooks and DemoLogs connect to folders and open in IntelliJ or Cursor. | Check Git origin, branch, changes and Flutter subfolders. Report incorrect assignments and leave untapped work untouched. |
| 28 · Windows acceptance of the Flutter tests | Execute, track and cancel analysis and tests after explicit start for a selected project. | Test two separate projects. Error, runtime and commit remain in the course. A termination ends the started processes. |
| 29 · Platform acceptance | Filter failed checks, open pull requests and available local working copies. | Observing rights per project. If GitHub access is missing, show the last status with time stamp. |
| 30 · Platform acceptance | Set up a schedule for a trusted checkout and then deactivate it. | New local commit, failed test, bell and package query check on Windows and the web. |
| 31 · Platform acceptance | Open errors from the process and check them specifically. | Under Windows and on the web, test both editors, confirm map and launch the full suite after the single test. |
| 32 · Platform acceptance | Check, accept and withdraw a proposed line. | Provoke conflict on the web and under Windows, get the foreign change and check both Flutter benchmark links. |
| 33 · Platform acceptance | In Factory Bench, compare two projects and export metrics. | Start a three-series on Windows and in the browser, cancel another one and compare the results with CSV and JSON. |
| 34 · Platform acceptance | Setting up recurring benchmarks and quality limits. | Under Windows and in the browser, check the restart due date, a warning, the trend view and the receipt of the metrics after deactivation. |
| 35 · Platform acceptance | Compare quality across several Flutter projects. | Measure coverage in the Web and Windows, check different commits, filter debt tickets and control project releases as a viewer. |
| 36 · Platform acceptance | Checking Packet Upgrade and System Status. | Check version changes on Windows and browser, reject erroneous updates and open status via both footers. |
| 37 · Platform acceptance | Recognize security messages and verified updates. | In the browser and under Windows, the bell, indirect packages, an offline match and re-check before transfer test. |
| 38 · Platform acceptance | Examine release candidates for Flutter projects. | Load a build in the browser and under Windows, SHA-256 Compare and cancel the release dialog. Build Android and Windows natively. Take the GitHub publication separately in a shared test repository. |
| 39 · Web | Running React dashboard with the existing Python API. | Check browser with admin and reading account, conflicts, downloads, status history and offline display. Then test the Docker image on AMD64 and ARM64. |
| 40 · Browsers and containers | Check status data and release process across browsers. | Select daily values with the keyboard, filter incidents and change log after confirmation. Both Docker architectures with empty profile start and check the login limit. |
| 41 · Local test report | Assess the acceptance status independently of GitHub Actions. | Create report with and without Docker, import it in both surfaces and check for "outdated" after a commit change. |
| 42 · Setup | Detecting missing conditions before first test run. | Check missing SDK on Windows and in the browser, read-only data folder and functional profile. Control export of sensitive content. |
| 43 · Backups | Check the way back before upgrades. | Secure test profile, change tasks, compare sample with older status. Check damage, third-party access, termination, end of session and relapse copy. |
| 44 · Platforms | Collecting proof of the installed commit. | Read the same test card on Pi and AMD64 after container change. Detection of Windows setup, login, local test run, restart and sample on fresh profile. |
| 45 · Issue-Import | An order remains a card. | Cancellation, parallel import, renaming, missing project release, viewer access and checking outdated data. |
| 46 · Dependencies | Recognize open predecessors before the start. | Three-card chain, closing, reopening, archive, project boundaries, circles, competing changes and review read rights. |
| 47 · Sprint planning | Plan delivery destinations with period and maps. | Checking Empty Sprints, Date Boundaries, Cancellation, Transfer, Repeated Closure and Restricted Project Releases. |
| 48 · Personal views | Reuse filters and sorting on next visit. | Check separate accounts, withdrawn shares, completed milestones, restart and reset. |
| 49 · Factory orders | Transferring a specific card revision into an auditable order. | Check mandatory fields, project approval, checkout, blocks and changed map. Compare export via CLI with saved version. |
| 50 · Test run | Check routing and requirements without starting. | Compare Markdown, Flutter, Dart and Security Change. Check the same plan values for the same profile and order. Show missing SDKs and conflicting specifications. |
| 51 · Approval center | Review and specification independently of author. | Reject self-release and missing reasons, recognize outdated version and commit, save parallel decision only once and read previous pilot decisions. |
| 52–58 · Local tests | Track queuing and test certificate clearance. | Use two accounts, double start, check budget, switch checkout and change the exported artifact. |
| 59–60 · Candidate | Check the status of external acceptances. | Pilot, commit, independent reviews and match real-world platform reports. |
| 61–65 · CI | Targeted catching up on missing measurements. | Load a run without a started step, change profile and reproduce an error with explicit action choice. |
| 66–70 · Distributed test | Submit confirmations after a connection loss. | Use two separate profiles, exhaust capacity, lose a confirmation and check the one-time booking. |

For native acceptance, download and check the release on a fresh Windows account. For the GitHub sync with a private project, a fork and a renaming control that the assignment is maintained. Check folder allocation before the first test run and only execute trusted projects.

## Timetable to date

```mermaid
gantt
    title Software Factory 2027 · Target dates
    dateFormat YYYY-MM-DD
    axisFormat %d.%m.
    section Acceptance
    Check foundation :a1, 2027-01-04, 7d
    Check repository boundaries :a2, after a1, 14d
    Test Flutter and Dart :a3, after a2, 14d
    section Development
    Verify role selection :b1, after a3, 14d
    Verify device tests :b2, after b1, 14d
    Test repairs :b3, after b2, 14d
    section Tools
    Review draft releases :c1, after b3, 10d
    Check sources :c2, after c1, 14d
    Test CLI on macOS :c3, after c2, 21d
    section Platform
    Review dashboard :d1, after c3, 28d
    Test Pi and Mac :d2, after d1, 21d
    GitHub pilot :d3, after d2, 28d
    Record package acceptance :d4, after d3, 5d
    Check multiple windows :d5, after d4, 3d
    Check board migration :d6, after d5, 2d
    Reconcile GitHub data :d7, after d6, 2d
    Compare measurements :d8, after d7, 2d
    Test roles and sessions :d9, after d8, 3d
    Verify sources at commit :d10, after d9, 2d
    Review pilot workflow :d11, after d10, 7d
```

## Acceptance order

1. **Factory selbst** · Test changes first in a draft. Synchronization must run without difference after the change.
2. **DemoButton** · [Package pilot](docs/pilots/demobutton.md) Test without publication. Check whether a subsequently edited Spec commit must be released again.
3. **DemoExpenses** · [App-Pilot](docs/pilots/demoexpenses.md) Perform with replacement data. Error states and testing the change to the correct amount.
4. **Pure dart** · Register a separate, shared dart package and test the Linux image. No pure Dart repository has been unlocked yet.
5. **Specialist roles** · Test a Markdown Issue without a Build and a Sensitive Change with Security Review.
6. **Test tests** · A missing test, a too low coverage and an outdated report deliberately trigger. All three must prevent release.
7. **Repairs** · Fix a reproducible error with regression test and stop an unchanged error. Expand release functions only after independent testing.

8. **Draft release** · Use a known base. Check the proposed version and manifest patch. No day and no publication.
9. **Knowledge base** · Change a source in a controlled manner, check the outdated clue and update the skill only after re-evaluation.
10. **CLI** · UndermacOS Repeat the local setup and the smoke test. Compare history with the dashboard.

11. **Dashboard** · Create a map in the browser, change it in two windows and deal with the conflict. Check narrow views and scrolls on the smartphone.
12. **Infrastructure** · Build the container on the Pi, connect it by tunnel, restart and test persistence. Run Apple builds only on Mac with matching target project.
13. **Campaign** · Create two own test PRs, first with outdated SHA and then with current report and review. Check the order before each manual merge again.

## Phase 13 · Removal of RC 2

1. **Reporting history** · Recognize the latest run even after renaming a file. Isolating damaged data.
2. **Dashboard** · Finding failed runs, reading time and exit code and comparing a project comparison despite active filter.
3. **Candidate** · Checking checksums and web artifacts. Reject a manual acceptance for an old commit or other package.

The [Removal of RC 2](docs/releases/2.0.0-rc.2.md) Documents the five external audits. A stable release is carried out separately.

## Phase 14 · Updating and communications

1. **API** · Unchanged data with HTTP 304 beantworten. Differentiate simultaneous runs and renew the cache after exchange or deletion.
2. **Dashboard** · Collect messages in the current tab, filter problems and get the latest status in case of connection errors.
3. **Acceptance** · Test the JavaScript client with the server. The [Multi-window sample](README.md) Repeat on the target device.

## Phase 15 · Task board

1. **Data management** · Open old database with test cards, compare IDs and states. Two changes with the same revision must only deliver one success.
2. **Dashboard** · Draw a map on the desktop, select the status on the smartphone. Search labels, set deadline, save comment and restore the card.
3. **Integration** · Read the same card via CLI, tick off a checkpoint and check the new revision in the browser. [Upgrade and Return](docs/releases/2.0.0-rc.4.md) Sample with one copy.

## Phase 16 · GitHub in the Dashboard

1. **API** · Only read registered, explicitly activated projects. Treat errors and outdated data separately.
2. **Dashboard** · Switch project, filter PRs and issues, find commit through its SHA. Check that a delayed response remains on the previous project.
3. **Live acceptance** · [Set up the GitHub view](README.md), Compare Head-SHA and Review with GitHub. The local test environment had no registered GitHub CLI.

## Phase 17 · Analysis and monitoring

1. **Data** · Evaluate all valid runs in the UTC time window. Count missing times, costs and capacities separately. Compare project and SHA before taking external measurements.
2. **Dashboard** · Select days, weeks and months. Compare results and maturities, check individual periods and test both export formats.
3. **Acceptance** · [Example measurement](README.md) Check with a suitable test report. Then recalculate the load with real, overlap-free measurements. The live is off.

## Phase 18 · Registration and access rights

1. **Server** · Setting up first account locally. Check access to snapshots, maps, GitHub and exports per project. Foreign card IDs must not allow for change.
2. **Dashboard** · Assigning roles and projects. Log in to the second browser profile with a viewer. Check filters, read rights and masking of the write actions.
3. **Acceptance** · Revoke the session, check the retrieval of data and retrace the entry in the audit log. [Roller matrix and device](README.md). Manual equipment acceptance remains open.

## Phase 19 · Repository search and agent context

1. **Index** · Read checked local checkouts via Git, limit versioned sources and calculate word contexts per project.
2. **Dashboard** · Check project shares with a viewer, compare word search and hybrid mode, open the displayed lines on the commit.
3. **Acceptance** · [Source package](README.md) check. Change HEAD, lock old hits and control the new SHA after rebuilding. The acceptance with real pilot projects remains open.

## Phase 20 · Coupled pilot acceptance

1. **Set up** · DemoButton #4 on master and DemoExpenses #5 on main are designed as drafts with their own specification. [Manifest](campaigns/regression-pilot.yaml).
2. **Locally tested** · Two regression tests in isolated working copies. The simulated acceptance chain checks missing releases, changed reports, incorrect order and expired statuses.
3. **Open** · Release specifications one by one, implement tests in the pilot industries, provide full reports and independent reviews. [Acceptance protocol](docs/pilots/phase-20.md).
4. **Before 2.0.0 Stable** · Browser, macOS, Detecting Raspberry Pi, Warp and Pilot Campaign on the Same Release Candidate. Decide about the day and publication separately.

## What to Collect Per Pilot

| Field | Content |
|---|---|
| Identity | Repository, Issue, PR, Released Spec-SHA, Verified Head-SHA |
| Environment | Runner, SDK versions, platform and dependencies |
| Costs | Duration, number of revisions and manual interventions |
| Costs | Measured value with source or explicitly unknown |
| Result | Command, Exit Code, Skipping Steps and Open Questions |
| Decision | Released, revised or cancelled, each with justification |

Check Confidential Content and Raw Protocols Before Sharing. The [Local report](README.md) covers only the technical steps.
