# Software Factory · Web

The React dashboard and public status page use TypeScript and Tailwind CSS. The [desktop app](../factory_dashboard/) uses Flutter. During migration this reference client also runs against the Dart Shelf server. The Flutter web build has its own output directory and uses the same Dart UI as the desktop client.

## Common tasks

- **Projects** lets administrators [back up and restore the board](../../docs/board-backups.md) and import [platform reports](../../docs/platform-acceptance.md) for Raspberry Pi, AMD64 Docker and Windows. Keep those results separate from the local web report.
- **GitHub → Issues** lets you [link an issue to a board card](../../docs/issue-links.md). Check its title, number and URL in the preview. Viewers can open linked cards.
- **Tasks** lets you select [prerequisites](../../docs/task-dependencies.md), find blocked cards, manage [milestones](../../docs/milestones.md) and save a [personal view](../../docs/board-views.md).
- **Tasks → Work order** lets you [review and export a draft](../../docs/work-orders.md). Select a saved version to inspect the [test plan](../../docs/order-plan.md). The server uses a checkout listed in `FACTORY_WEB_CHECKOUTS`. Missing SDKs refer to that server.
- **Tasks → [Approval center](../../docs/approvals.md)** lists pending decisions by project and stage. Check the latest server checkout after a conflict. The [operations guide](../../docs/operations.md) covers roles, Git checks, evidence and test hosts.

## Start locally

You need Node.js 24 with npm and the Python environment from the [Project guidance](../../README.md). Execute the commands in the repository root.

```bash
cd apps/web
npm ci
npm run build
cd ../..
python -m scripts.access init-admin admin  # first run only
python -m scripts.dashboard
```

Open it [Dashboard](http://127.0.0.1:8765) or the [System status](http://127.0.0.1:8765/status). The server delivers files and API under the same address and checks the origin for write operations. After changes, repeat the build and reload the page. Vite replaces the content of `apps/factory_dashboard/build/web`. This output path is maintained for the CLI, Docker and ZIP packages.

For [local Flutter tests](../../docs/project-overview.md) The server still needs the Flutter SDK, trusted working copies and explicit tool release. The web interface does not activate these functions itself.

Before the first test run below **Projects → Setup** the [Establishment check](../../docs/setup-check.md) Open. It shows admins separate results for server and browser.

## Web modules

| Area | Entry |
|---|---|
| Session, ETag, Timeout and Downloads | [api.ts](src/api.ts) |
| Overview, activities and project filters | [Dashboard.tsx](src/Dashboard.tsx) |
| Accounts, roles, meetings and audit | [Account.tsx](src/Account.tsx) |
| Board, sub-tasks, revisions and comments | [Tasks.tsx](src/Tasks.tsx) |
| Run reports, GitHub, analysis and knowledge search | [Reports.tsx](src/Reports.tsx) |
| Pilots, quality, packages and safety | [Projects.tsx](src/Projects.tsx) |
| Diagnosis and repair | [Checks.tsx](src/Checks.tsx) |
| Monitoring, benchmarks and timetables | [Monitoring.tsx](src/Monitoring.tsx) |
| Update preview, releases, checksums and release | [Maintenance.tsx](src/Maintenance.tsx) |
| Public Measurements and Incidents | [Status.tsx](src/Status.tsx) |

The status page loads its own module and calls exclusively `GET /api/status` from. The previous path also `/#/status` remains erreichbar. The page runs on the same instance as the API. In the event of a failure, an already open page shows the last known state.

## Tests

For a [local acceptance report](../../docs/local-acceptance.md), run `dart run tools/web_acceptance.dart --react` in the workspace root after locked dependency resolution. Admins can import the report under **Projects → Acceptance**. Use `dart run tools/web_acceptance.dart --reference` for reference measurements against the previous backend.

### Dart browser checks

Resolve the workspace at the repository root with Flutter 3.50.4. The following commands build the React reference client, install the browser engines selected by the locked Dart driver and run the same 30 [named cases](../../docs/contracts/browsers.json) twice. Keep the Python environment active for the first run.

```sh
flutter pub get --enforce-lockfile
cd apps/web
npm ci
npm run build
cd ../../packages/factory_browser
dart run playwright install --with-deps chromium firefox webkit
cd ../..
dart run packages/factory_browser/bin/contracts.dart --reference
dart run packages/factory_browser/bin/contracts.dart
```

Append one engine name to select it. Set `CHROMIUM`, `FIREFOX` or `WEBKIT` to an installed executable for a custom engine. The Python fixture listens on loopback port 18765 by default. Change it with `WEB_TEST_PORT`. It must be free because the test owns its listener. The default Shelf fixture selects a free loopback port and rejects operator settings. Only set `FACTORY_BROWSER` among the `FACTORY_*` environment variables.

Each case opens a fresh context with service workers and external requests blocked. Login, permissions and task changes use real test accounts. The external GitHub provider, selected failures and release responses are simulated. The [status cases](../../packages/factory_browser/test/reference/status.dart) cover weighted totals and incidents on small screens. The [dashboard cases](../../packages/factory_browser/test/reference/dashboard.dart) cover release confirmation, profiles and stale edits. Skips, retries, incomplete event streams and failed fixtures invalidate the result. The separate `fresh_profile.dart` check exercises the compiled Flutter web client.

In `apps/web`, `npm test` runs the Dart suite against the Python fixture with Chromium by default. Set `FACTORY_BROWSER` for one engine or run `npm run test:all` for all three. Use `--grep` for diagnostics only. A filtered run cannot issue the acceptance statistics file.

### Container

The [workflow](../../.github/workflows/web-acceptance.yml) runs AMD64 and ARM64 images with a read-only filesystem and a temporary data directory. The [HTTP test](../../scripts/web_smoke.py) checks React, static files, public status and rejection of anonymous snapshot requests. With the server running on port 8765, run `python -m scripts.web_smoke` from the repository root. The workflow does not publish images.

## Check for profile change when closing

The [Browser test](../../packages/factory_browser/test/reference/dashboard.dart) pauses the automatic update and holds the profile order until the account dialog is closed. After the server response, the header and the reopened dialog must show the saved name. The app reads the server status again. In the case of rejected changes, the header must not accept the draft.

After the web build in the directory `apps/web` with `FACTORY_BROWSER=firefox npm test -- --grep "Admin can create"` check. For Chromium and WebKit change the browser name accordingly. A longer waiting period would mask the problem with active background update.
