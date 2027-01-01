# Software Factory · Web dashboard

The web dashboard is written in Dart with [Jaspr](https://jaspr.site/) and renders plain HTML and CSS in the browser. The [Windows app](../factory_windows/README.md) has its own Flutter UI and talks to the same server. A change that both should show has to be made in both. See the [English](../../docs/manual.md#english) and [German](../../docs/manual.md#deutsch) guides for setup.

Resolve dependencies at the repository root with Flutter 3.50.4 and Dart 3.14.4.

```sh
flutter pub get --enforce-lockfile
cd apps/factory_dashboard
dart analyze
dart test
```

From the repository root, `dart run tools/web/build_dashboard.dart` compiles the dashboard to `apps/factory_dashboard/build/dart-web`. It needs no Flutter tool, only Dart. The Flutter SDK is still required for `pub get`, because the workspace contains the Windows app.

| Folder | Content |
| --- | --- |
| `lib/ui` | Buttons, fields, layout, dialogs and navigation. The names follow Flutter, the output is semantic HTML |
| `lib/platform` | Everything that needs the browser, with a replacement for tests on the Dart VM |
| `web/styles.css` | All colors, spacing and breakpoints |
| `test/support.dart` | Runs components on the Dart VM with a controlled clock |

## Language and appearance

Use **DE** or **EN** next to the sun or moon on the login, setup, status and dashboard views. English and the light palette are the defaults. The controls update the open page. The browser keeps the choice in local storage. Clearing board data is unnecessary when changing the language.

Use [context.tr](lib/appearance/translations.dart) for UI text. Pass runtime values as arguments to numbered slots such as `{0}`. Keep identifiers, API fields, user content and command strings unchanged. Use `context.colors` for adaptive colors. The [appearance tests of the Windows app](../factory_windows/test/dashboard/appearance/appearance_test.dart) also generate the light English and dark German examples at 320, 390 and 1440 pixels. Run them in `apps/factory_windows`.

```sh
mkdir -p build/languages
FACTORY_LANGUAGE_PREVIEWS="$PWD/build/languages" flutter test --no-pub test/dashboard/appearance/appearance_test.dart
```

The same test writes `board-` previews at each width and `runs-` and `analysis-` previews at 1440 pixels. For example, `runs-de-dark-1440.png` shows the two failed checks. The [README gallery](../../docs/manual.md#wireframes-and-ui-mockups) pairs the 1440-pixel captures with SVG wireframes and shows the overview and task filters at 390 pixels. Copy only those gallery PNGs into [docs/wireframes](../../docs/wireframes) after reviewing the fixtures.

[English light](../../docs/screenshots/dashboard-en-light.png) · [Deutsch dunkel](../../docs/screenshots/dashboard-de-dark.png)

## Design

The design is based on [AI Hero](https://www.aihero.dev/). Geist and Geist Mono are locally integrated as variable fonts. Both are from [Google Fonts](https://github.com/google/fonts/tree/main/ofl/geist) and are under the [SIL Open Font License](web/fonts/OFL.txt). The web client loads them without a third-party font service. The self-drawn stack shows up to three test results, the latest one above. Gray stands for missing data.

[Desktop Preview](../../docs/previews/dashboard-1280.png) · [Mobile Preview](../../docs/previews/dashboard-390.png)

The figures show test data and come from the Windows app, which looks almost the same. For own recordings in `apps/factory_windows`:

```bash
mkdir -p build/previews
FACTORY_PREVIEWS="$PWD/build/previews" flutter test test/dashboard/quality/preview_test.dart
```

## Run analysis

Under **Runs**, search by project or shortened commit SHA and select a result filter. Comparison to previous coverage remains limited to the same project. The status filter does not affect the comparison. Missing measurements are omitted. The overview comes from the latest 100 valid reports.

[Example with two failed runs](../../docs/previews/history.png)

## Updating and communications

The visible tab refreshes every 15 seconds by default. Use the bell to select 5, 15 or 30 seconds or pause updates. The manual update button remains available. In the event of a connection error, the waiting time is extended to a maximum of two minutes.

The [activity example](../../docs/previews/activity.png) uses test data. The first snapshot is silent. The latest 50 changes stay in this tab. Choose **Only problems** to hide successful runs and tasks. A reload clears activity and resets the interval. No operating system notification permission is required.

## Task board

![Tasks with test data](../../docs/previews/board.png)

Open a card by its title. Markdown previews support headings, lists, bold and inline code. Use the checklist, inspect the card history, add subtasks or archive and restore the card. Drag cards between columns or select a status on smaller screens. Search covers titles, descriptions, labels, categories and workers. Unfinished active tasks with a due date before the local calendar day are overdue. Worker assignment is for planning. It never starts a job.

## GitHub

![Project view with simulated GitHub data](../../docs/previews/github.png)

Authenticate the host's GitHub CLI. Set `FACTORY_GITHUB=softwarefactory` before starting the server. Separate additional registered keys with commas. The account also needs project access. Choose a project and search up to 20 pull requests, issues or commits per category by title, number or SHA. An arrow opens the original entry on GitHub. Results are cached for 60 seconds. A failed refresh identifies the last successful retrieval. Other dashboard updates do not fetch GitHub data.

## Analysis

![Analysis with synthetic test data](../../docs/previews/analytics.png)

Select a project or **All**. The UTC ranges cover 14 days, 12 weeks starting on Mondays or 12 months including the current period. Tap a bar to see six status values. Duration averages fully measured runs. A dash indicates missing data. Compare projects and workers. CSV and JSON exports include the entire filtered result and both comparison lists, regardless of which bar is selected.

## Accounts

![Sign-in](../../docs/previews/login.png)

Initialize the first administrator in the same profile as the server. Open **My account** to manage your display name, password and sessions. Changing the password ends your sessions. Administrators can [manage users](../../docs/previews/accounts.png), inspect session start and expiry in UTC and review the last 100 audit events. New accounts default to viewers without project access. Saving account changes ends the affected sessions. Protect local shell and file access separately.

## Knowledge

![Knowledge search with test data](../../docs/previews/knowledge.png)

Administrators [switch the search on](../../docs/projects/project-overview.md#search-project-sources) for connected projects on this page. For a fixed server setup, [build a local index](../../docs/manual.md#knowledge-and-integrations) and enable `FACTORY_KNOWLEDGE=softwarefactory` on the server. Check which source excerpts project users can read. Hybrid search includes related terms. Literal search compares words directly. Follow links to the indexed revision or export results as unverified JSON context. Indexes from the terminal have to be rebuilt there after HEAD changes.

## Pilot acceptance

![Pilot view](../../docs/previews/pilots.png)

**Projects → Pilots** reads the latest campaign from the local database. Use `factory campaign refresh PATH` with the same profile for a new GitHub snapshot. Refresh after one hour. Users need access to all participating projects. Operators and administrators can record a decision with a reason, return a revision or stop the process. Reload on conflict. These decisions do not write to GitHub.

[Operations handbook](../../docs/handbook.md)

## Transport

The web transport uses same-origin API requests, HTTP-only cookies, session headers, ETags and a checked download path. See the [server trial](../../docs/architecture/pure-dart-progress.md) for the subset available on Shelf.

## Protected task links

Open `/tasks/42` on the same origin as the Shelf dashboard. After sign-in the app looks up the positive numeric ID in the account's visible projects. Reload resolves the task again. Leaving the editor clears the task path. Signing out discards private navigation state, so revisiting a link requires a new session.

For a local regression run, build the assets and run the test from the browser package.

```sh
cd ../..
dart run tools/web/build_dashboard.dart
cd packages/factory_browser
FACTORY_TASK_CHROMIUM=/absolute/path/to/chromium \
FACTORY_PREVIOUS_WEB=/absolute/path/to/earlier/web-build \
FACTORY_INTERACTION_BUDGET_MS=6000 \
dart run test:test -r expanded test/task_entry_test.dart
```

The test seeds a temporary board, serves it on loopback, and uses isolated Chromium contexts. The 390 px run interrupts the first login POST and retries manually. The 1360 px run exercises a normal login.

The optional previous build adds a 980 px session. The test signs in with the previous client, upgrades, saves a training card and rolls back just the static assets. The previous board must display the new title. After upgrading again, the deep link must open the same revision with one successful login and one write across all transitions. The test compares the received JavaScript bytes with both builds and checks `no-store`. The API and database stay online throughout. Request interception disables the HTTP cache and blocks service workers. Warm caches and database rollback need separate checks.

The optional budget adds two cold profiles at 390 px. The test times navigation until the username field actually has focus, injects a delay of one budget interval into the initial snapshot, then repeats without the delay. Only the delayed profile should exceed the budget. This is a local regression control, not a production latency target.

### Compare keyboard navigation across engines

Repeat the browser command above with each pair below. Keep `FACTORY_PREVIOUS_WEB` set and omit the timing budget during parallel comparisons. Firefox and WebKit require their Playwright-compatible builds.

| Engine selector | Executable variable |
| --- | --- |
| `FACTORY_TASK_ENGINE=chromium` (default) | `FACTORY_TASK_CHROMIUM` |
| `FACTORY_TASK_ENGINE=firefox` | `FACTORY_TASK_FIREFOX` |
| `FACTORY_TASK_ENGINE=webkit` | `FACTORY_TASK_WEBKIT` |

A missing executable variable skips the opt-in test. Check the printed engine and version. Once the username has focus, each run must reach Password with Tab, return to Username with Shift+Tab and reach Password again with Tab after entering the username. The test checks the actual focused input at each step. A click submits the form. All three profiles also verify the script hash after reload.
