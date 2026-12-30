# Software Factory

<!-- ALL-CONTRIBUTORS-BADGE:START - Do not remove or modify this section -->
[![All Contributors](https://img.shields.io/badge/all_contributors-2-orange.svg?style=flat-square)](#contributors-)
<!-- ALL-CONTRIBUTORS-BADGE:END -->

![Software Factory · Word cloud / Wortwolke · Dart, Flutter, n8n, Docker Compose, GitHub, SQLite, Windows, Raspberry Pi](docs/visuals/word-cloud.svg)

## English

**Software Factory** brings a Flutter project’s tasks, test results and reviews into one local dashboard. Use it to answer three questions before handing over a change. What was requested? Which revision was checked? What still needs a person’s decision?

### Table of contents

<details open>
<summary><strong>English · Chapter overview</strong></summary>

1. **Get started**
   - [What it does](#what-it-does)
   - [What has been tested](#what-has-been-tested)
   - [Quick start](#quick-start)
   - [Ready-made Docker package](#ready-made-docker-package)
   - [Sign in with GitHub](#github-sign-in)
   - [Update to a newer version](#update-to-a-newer-version)
   - [Language and theme](#language-and-theme)
   - [Review walkthrough](#review-walkthrough)
   - [Board permissions](#board-permissions)

2. **Work with the dashboard**
   - [Dashboard guide](#dashboard-guide)
     - [Knowledge and source search](#knowledge-and-source-search)
     - [System status](#system-status)
   - [AI in Software Factory](#ai-in-software-factory)
     - [Agent runs with Claude Code](#agent-runs-with-claude-code)
   - [Wireframes and UI mockups](#wireframes-and-ui-mockups)
   - [Project tools](#project-tools)
   - [Board, reports and campaigns](#board-reports-and-campaigns)
     - [Task transitions](#task-transitions)

3. **Install and run Software Factory**
   - [Web and Windows overview](#web-and-windows)
   - [Windows x64](#windows-x64)
   - [Docker Compose](#docker-compose)
     - [Compose networking and ports](#compose-networking-and-ports)
     - [Volumes and backups](#volumes-and-backups)
   - [Operations and data](#operations-and-data)
     - [Session lifetime](#session-lifetime)

4. **Automate checks with n8n**
   - [What n8n does here](#n8n-automation)
     - [Which workflow for which purpose](#which-workflow-for-which-purpose)
     - [What n8n gets to see](#what-n8n-gets-to-see)
     - [n8n Cloud account](#n8n-cloud)
     - [Self-hosted n8n](#self-hosted-n8n)
   - [n8n examples](#n8n-examples)
     - [Chat message](#chat-message)
     - [Morning mail](#morning-mail)
     - [GitHub event](#github-event)
     - [Watchdog](#watchdog)
     - [Issue drafts with a local model](#issue-drafts-with-a-local-model)
   - [All eight workflows](#workflow-catalogue)
     - [Automation stereotypes](#automation-stereotypes)
   - [Test a request and inspect the response](#test-an-automation-request)
     - [Who answers n8n](#who-answers-n8n)
   - [Automated Flutter checks](#automated-flutter-checks)
   - [Local inbox](#local-inbox)
   - [Run n8n day to day](#run-n8n-day-to-day)
     - [When a workflow fails](#when-a-workflow-fails)
   - [Raspberry Pi access](#raspberry-pi-access)
     - [Deployment diagram](#software-on-the-pi)

5. **Understand the architecture**
   - [Architecture overview](#architecture)
   - [All 14 UML diagrams](#uml-diagram-index)
     - [Components and interfaces](#client-interfaces)
     - [Dashboard internals](#dashboard-internals)
     - [Classes and relationships](#board-classes)
     - [Object instances at runtime](#one-running-dashboard)
   - [Concurrent edits](#concurrent-edits)

6. **Use the Dart CLI**
   - [Dart operator CLI](#dart-operator-cli)
   - [Project profiles](#project-profiles)
   - [Build a plan in Dart](#build-a-plan-in-dart)
   - [Implementation notes](#implementation-notes)
     - [Dart package dependencies](#dart-package-dependencies)

7. **Connect tools and review changes**
   - [Knowledge and integrations](#knowledge-and-integrations)
   - [T3 Code](#t3-code)
   - [Connecting Warp](#connecting-warp)
   - [Issue to review](#issue-to-review)
     - [Review decisions](#review-decisions)

8. **Test and troubleshoot**
   - [Checkout quality checks](#checkout-quality-checks)
     - [Parallel SDK checks](#parallel-sdk-checks)
     - [Quality and repair](#quality-and-repair)
     - [Check test coverage with LCOV](#check-coverage-in-dart)
   - [Check the Dart workspace](#check-the-dart-workspace)
   - [Test evidence](#test-evidence)
   - [Frequently asked questions](#faq)
   - [Troubleshooting](#troubleshooting)
     - [Installation](#installation-problems)
     - [Startup](#startup-problems)
     - [Operation](#operating-problems)

9. **Follow the project**
   - [Roadmap](ROADMAP.md)
   - [Changelog](CHANGELOG.md)
   - [Change log](CHANGELOG.md)
   - [Contributors](#contributors-)
   - [License](#license--lizenz)
   - [Project history and attribution](#project-history-and-attribution--herkunft-und-beiträge)

</details>

![English light dashboard with project filters, test history and language switch](docs/screenshots/dashboard-en-light.png)

*Flutter dashboard with sample data. [See the same projects in German and dark mode](#deutsch).*

**From a change to a decision**

```mermaid
flowchart LR
  Dev["Change in your<br/>Flutter project"] --> Task["Task with goal<br/>and checks"]
  Task --> Check["Analysis and tests<br/>for one commit"]
  Check --> Review["Review with<br/>evidence"]
  Review --> Person{"Your decision"}
  Person -->|"approve"| Release["Merge or release"]
  Person -->|"needs work"| Task
  N["n8n · optional"] -.->|"reports open items"| Review
```

> **Runtime status** · The default launcher, CLI, dashboard and Compose deployment use Dart. The Python engine and React client remain available for comparison and rollback. See [migration scope](docs/pure-dart-migration.md), [current evidence](docs/pure-dart-progress.md) and [open platform checks](docs/platform-acceptance.md) before upgrading an existing installation.

## What it does

Software Factory runs on your own computer and is meant for anyone who builds Flutter apps or packages, alone or in a small team.

- **Plan** · Cards on a board, with subtasks, dependencies, milestones and sprints. A [work order](docs/work-orders.md) describes goal, limits and tests of a change.
- **Check** · Flutter analysis, tests and coverage, always tied to one commit. An old result does not count for new code.
- **Decide** · Reviews, [approvals](docs/approvals.md) and releases stay with a person. No workflow or agent merges on its own.
- **Search** · Short guides and, if you switch it on, the sources of your projects.
- **Automate** · Optional [n8n workflows](#n8n-automation) report what is waiting. An optional [AI agent](#agent-runs-with-claude-code) carries out a work order in a closed container.

You need neither n8n nor an AI account for the board, the checks and the search. The server accepts connections from its own computer only. Every installation is separate, and it is [not built to run as a public service](docs/github-login.md#current-limits).

### What has been tested

Tests with sample data and simulated services are part of the repository. They do not replace a trial with the real service. As of 30 December 2026:

| Part | Tested | Not tested |
| --- | --- | --- |
| Board, checks and dashboard | Automated tests on Linux, browser tests with the compiled app | Your own project setup |
| Docker | Image build and start on AMD64 and ARM64 Linux | A physical Raspberry Pi |
| Agent runs, own or server key | The whole run with a **simulated** Anthropic API and a simulated Claude Code | The real Anthropic API, a real bill |
| Your own n8n | The examples with sample data, storing imported workflows | Continuous operation over weeks |
| n8n Cloud | The Cloud workflow ran in a local n8n through an HTTPS proxy | A real n8n Cloud account, Cloudflare Tunnel, Tailscale Funnel |
| Issue drafts with a local model | n8n, Ollama and the model, with 24 invented issues | Real issues, the Ollama container, other models |
| GitHub sign-in | Automated tests with simulated GitHub responses | Private repositories and organizations with a real installation of the GitHub App |
| Windows app | Built and tested automatically | Acceptance on a Windows computer. There is no installer for the current version. |

The [release notes](docs/releases/2.0.0.md) and the [platform checks](docs/platform-acceptance.md) go into detail.

## Quick start

Do you have Docker and only want to try it? Use the [ready-made package](#ready-made-docker-package). To build from source, follow these steps.

Use a trusted checkout on Linux or macOS with Git, Flutter 3.50.4 and Dart 3.14.4 on your path. Run commands from the repository root after cloning. The first dependency resolution and SDK setup may need network access. Signing in needs no preparation. To use your own [GitHub App](#github-sign-in), set `FACTORY_GITHUB_CLIENT_ID` before the last command.

```sh
git clone https://github.com/jonasermert/SoftwareFactory.git
cd SoftwareFactory
flutter pub get --enforce-lockfile
dart run packages/factory_cli/bin/factory.dart doctor
sh start.sh --offline --state "$HOME/.softwarefactory-dart-trial"
```

1. Allow the launcher to compile the native server and Flutter web app.
2. Open [the dashboard](http://127.0.0.1:8765) and choose [**Sign in with GitHub**](#github-sign-in). Enter the displayed code on GitHub. The separate [status page](http://127.0.0.1:8765/status) shows service history over 90 days. Use ← and → to move between days, Home and End to jump to the boundaries, and Tab to reach the date selector. [Read the status guide](docs/status.md) for missing samples and incident filters.
3. Choose **DE** or **EN** next to the sun or moon. The choice takes effect immediately, including on the sign-in and status screens. You can change the theme independently.
4. Follow [**Set up Software Factory**](docs/setup-check.md#setup-guide) on the start page. It leads from your first project to the first check. Select **Connect project** and choose a folder on this computer. The factory recognizes your Flutter projects by their Git origin. If a project is only on GitHub, use [**Clone project**](docs/project-overview.md#clone-a-project). To run checks from the dashboard, [restart with `FACTORY_WEB_TOOLS=1`](docs/project-overview.md#allow-flutter-checks).

The launcher reuses a build for the same commit. Add `--rebuild` after editing sources. Here `--offline` skips the pilot refresh. The explicit state directory isolates trial data. Without `--state`, check `FACTORY_STATE` before starting.

### Ready-made Docker package

You need Docker with Compose v2 and a GitHub account, but no Flutter or Dart. Port 8765 must be free.

1. Open the [releases](https://github.com/jonasermert/SoftwareFactory/releases) and download the ZIP of the newest version. Choose **arm64** for Apple silicon and ARM64 Linux or **amd64** for Intel and AMD computers. Compare its checksum with `SHA256SUMS.txt`.
2. Extract it and open a terminal in the `softwarefactory` folder.
3. Build and start:

   ```sh
   docker compose build dashboard
   docker compose up -d --wait
   ```

4. Open [the dashboard](http://127.0.0.1:8765) and [sign in with GitHub](#github-sign-in).

`docker compose down` stops the factory and keeps your data. Versions with `-rc` in their name are release candidates. There is no Windows installer for the current version yet. The [release notes](docs/releases/2.0.0.md) list what has only been tested with simulated services.

### Update to a newer version

This applies to the ready-made package from 2.0.0-rc.13 on.

1. Create a [board backup](docs/board-backups.md) under **Projects → Backups** and copy it out of the Docker volume:

   ```sh
   docker compose cp dashboard:/data/backups ./board-backups
   ```

2. Extract the new package into a **new** folder.
3. Run `docker compose build dashboard` and `docker compose up -d --wait` there. The data volume has the same name and is used again.
4. If you use the Flutter or agent container, build these images again too. Name the same Compose files as before.

Accounts, cards and connected projects are kept. Everyone signs in again, because a restart ends all sessions. The [release notes](docs/releases/2.0.0.md) say what else changes.

### Language and theme

English and light mode are the defaults. The browser remembers both per origin in `softwarefactory.appearance.v1`. The native Windows app uses `%LOCALAPPDATA%\SoftwareFactory-Dart\appearance-v1.txt`. If storage is unavailable, the controls still work during the session. Switching keeps your form entries and current page. Project names, user content, provider messages, logs and CLI commands retain their original wording.

## Review walkthrough

Try a small change such as “Keep the selected project after refresh”.

1. In **Tasks**, create a card with the goal, the repository and one observable result. Add a checklist item for refresh and a second one for switching projects.
2. Open the card’s [work order](docs/work-orders.md). Set the issue number, scope, limits and tests. Inspect the [generated plan](docs/order-plan.md) before sending anything to a worker. In Docker, an [agent](docs/agent-runs.md) can carry out the order in a closed container and return a tested branch.
3. Run the checks on the target checkout. In **Runs**, compare the revision, commands and output with the card. Attach the relevant evidence to the review.
4. Follow [approval rules](docs/approvals.md) for connected work. Recheck the latest commit before closing the task. Local cards can be used without GitHub writes.

<details>
<summary>Show the work order example</summary>

![Example work order and review fields](docs/screenshots/first-order.webp)

</details>

### Board permissions

**Use case** · A developer with project access can read and edit cards. [Archiving](packages/factory_server/lib/src/tasks.dart) requires an operator with access to the project or an administrator. An n8n request can suggest a worker without assigning one.

![Developer and admin use the board. n8n requests suggestions.](docs/diagrams/uml/use-cases-en.svg)

## Dashboard guide

| Area | What you can do |
| --- | --- |
| Overview | Filter projects, open recent runs and spot failures in the test history. |
| Projects | Inspect a checkout, select its tools and compare quality or release evidence. |
| Tasks | Organize priorities, one level of subtasks, dependencies, checklists, Markdown comments, milestones, sprints, saved views and archives. |
| Agents | Inspect worker roles and the steps assigned to each worker. |
| Runs | Trace checks, failures and repair attempts to a revision. |
| GitHub | Review repository activity, issues and pull requests for enabled projects. |
| Analysis | Compare trends across 14 days, 12 weeks or 12 months in UTC. |
| Knowledge | Read and search short guides, even without a project. Search indexed project material and inspect its source. |

The bell shows recent events. Select a 5, 15 or 30 second refresh interval and inspect up to 50 recent items. See the [handbook](docs/handbook.md) for workflows and [project overview](docs/project-overview.md) for repository details. [All guides](docs/README.md) are listed by topic.

### Knowledge and source search

**Knowledge** always shows short guides in English and German, for example on sign-in, work orders, backups and n8n. They need no project and no setup.

An administrator can also make the sources of a project searchable:

1. [Connect or clone](docs/project-overview.md#connect-a-project) the project.
2. Open **Knowledge**, choose the project and select **Switch on source search**.
3. Search for a term. Each hit names file and lines and links to GitHub.

The index stays on your computer and is stored unencrypted. Everyone with access to the project can then read excerpts of its code. Key files and files with `secret` or `credential` in their name are left out, but passwords inside ordinary source files are **not** detected. [What is read and where it is stored](docs/project-overview.md#search-project-sources)

### System status

The [status page](http://127.0.0.1:8765/status) works without signing in and samples once a minute.

| Color | One day in the history |
| --- | --- |
| Green | Every check passed. |
| Yellow | Some checks failed. |
| Red | Every check failed. |
| Grey | Nothing was measured. This is not a success. |

If the factory itself is off, it cannot record that. The n8n [watchdog](#watchdog) covers this case from outside if n8n runs on another machine.

<details>
<summary>Show the status page</summary>

![Status page with green history, one yellow day and one component without measurements](docs/previews/status-demo.png)

</details>

### Wireframes and UI mockups

Each row pairs a simplified layout with the [Flutter widgets](apps/factory_dashboard/test/appearance_test.dart) rendered at 1440 × 940 using sample data. Select an image to open it at full size. [See the German dark theme](#wireframes-und-ui-mockups).

| Wireframe | UI mockup · English · Light |
| --- | --- |
| [![Project filters and three task columns](docs/wireframes/board-en.svg)](docs/wireframes/board-en.svg) | [![Tasks with six cards in Open, In work and Done](docs/wireframes/board-en-light-1440.png)](docs/wireframes/board-en-light-1440.png) |
| [![Search, result filters and coverage threshold](docs/wireframes/runs-en.svg)](docs/wireframes/runs-en.svg) | [![Two failed runs including demobutton at 73% coverage](docs/wireframes/runs-en-light-1440.png)](docs/wireframes/runs-en-light-1440.png) |
| [![Period selection, four metrics and daily results](docs/wireframes/analysis-en.svg)](docs/wireframes/analysis-en.svg) | [![14 days of results for 120 checks with CSV and JSON export](docs/wireframes/analysis-en-light-1440.png)](docs/wireframes/analysis-en-light-1440.png) |

1. **Tasks** · Open a card to inspect its work order. The three columns show progress. Task titles remain in the language in which they were entered.
2. **Runs → Error** · The filter leaves two of 18 runs. For `demobutton`, 73% coverage falls short of the 80% target.
3. **Analysis → Days** · A separate 14-day sample shows 110 passes and ten failures. Switch the chart from results to duration or export the figures.

<details>
<summary><strong>Narrow layout · 390 × 844</strong></summary>

At this width the main navigation moves to the bottom. Select **Open board** to switch from the overview to the task filters.

| Overview | Tasks |
| --- | --- |
| [![Project summary with bottom navigation](docs/wireframes/en-light-390.png)](docs/wireframes/en-light-390.png) | [![Task filters on a narrow screen](docs/wireframes/board-en-light-390.png)](docs/wireframes/board-en-light-390.png) |

</details>

### Project tools

| Goal | Guides |
| --- | --- |
| Investigate a failure | [Quality dashboard](docs/quality-dashboard.md) · [Diagnostics](docs/diagnostics.md) · [Monitoring](docs/monitoring.md) |
| Review risks | [Dependencies](docs/dependency-manager.md) · [Security](docs/security-center.md) · [Release decisions](docs/release-manager.md) |
| Compare results | [Benchmarks](docs/benchmark-center.md) · [Factory Bench](docs/factory-bench.md) · [Repair Bench](docs/repair-bench.md) |
| Start a Flutter project | [Local SDK](docs/local-flutter.md) · [Flutter projects](docs/flutter-projects.md) · [Starter build](docs/starter-build.md) · [Notes example](docs/notes-starter.md) |

### Board, reports and campaigns

- Open a [card](docs/previews/board.png) by its title. Drag it to another column or use the status selector on a narrow screen. Assigning a worker records intent. Starting a job is a separate action. To avoid overwriting a concurrent edit, run `factory tasks show ID` and pass the current revision to `factory tasks edit ID --state doing --revision N`.
- Compare [analytics](docs/previews/analytics.png) with `factory analytics --unit week --format csv`. Usage files in `runs/usage` must match the report filename, project and commit. Missing duration and cost measurements remain unknown.
- For a multi-project [pilot](docs/previews/pilots.png), review [the campaign definition](campaigns/regression-pilot.yaml) before running `factory campaign refresh PATH` with the same profile. Access to every participating project is required. Review the current revision before recording a decision.

#### Task transitions

**State machine** · A card can go straight from `todo` to `done`. [TaskBoard](packages/factory_server/lib/src/tasks.dart) recalculates dependencies before accepting a move. A blocked card can move back to `todo`. The guard `[free]` means no predecessor blocks the card.

```mermaid
stateDiagram-v2
  [*] --> todo
  todo --> doing : [free]
  todo --> done : [free]
  doing --> done : [free]
  done --> doing : [free]
  doing --> todo
  done --> todo
```

## AI in Software Factory

AI is optional and appears in two separate places. Neither one merges, releases or changes the board by itself.

> **Newer than 2.0.0** · Your own Anthropic key in the profile and the issue drafts are not in the 2.0.0 package. Until the next release, use a checkout of `main`. Agent runs with a key in `.env` work in 2.0.0.

| | Agent runs | Issue drafts |
| --- | --- | --- |
| Purpose | Carries out a finished work order and returns a branch | Sorts new GitHub issues and drafts goal and checks |
| Model | Claude Code with `claude-opus-5-6` | A local model in Ollama, for example `qwen3:4b-instruct` |
| Runs in | Docker containers next to the dashboard | Your own n8n |
| Cost | Anthropic bills the owner of the API key | No API costs |
| Your data | A copy of the project goes to Anthropic as far as the agent reads it | Issue texts go to your model and your chat |
| You decide | Branch, draft pull request and merge | What becomes a card |
| Tested | With a simulated API only | With 24 invented issues |
| Start here | [Agent runs](#agent-runs-with-claude-code) | [Issue drafts](#issue-drafts-with-a-local-model) |

### Agent runs with Claude Code

An administrator hands a stored [work order](docs/work-orders.md) to Claude Code. It works on a copy of your project. A second container then runs the analysis and the tests. If they fail, the agent gets up to three attempts in total.

```mermaid
flowchart LR
  O["Work order<br/>and cost limit"] --> A["Agent container<br/>writes the change"]
  A --> C["Check container<br/>analyze and test"]
  C -->|"failed, up to 3 attempts"| A
  C -->|"passed"| B["Local branch"]
  B -->|"your click"| P["Draft pull request"]
  P --> M["You review and merge"]
```

1. Build and start the additional containers. In a checkout, use `compose.dart.yaml` in place of `compose.yaml`.

   ```sh
   docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml build flutter
   docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml build
   docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml up -d --wait
   ```

2. Connect a key. Each administrator can store their own under **My account → Profile → Anthropic API**. The operator can also set one `ANTHROPIC_API_KEY` in `.env` for the whole server. Both are optional, but a run needs one of them.
3. Open the card, export a version of the work order, enter a cost limit between 0.50 and 100 US dollars and choose **Start agent**.
4. Read the output and the branch before you use it.

- **Costs** · You see before the start whose key pays. A run never switches to the other key. It stops before the next answer could exceed the limit. The invoice from Anthropic is what counts.
- **Keys** · A personal key is stored encrypted and never shown again. Whoever controls the server or Docker could still read it. Connect it only on a server you trust.
- **Boundaries** · The agent sees neither the board, the API key nor other projects. It reaches only Anthropic and `pub.dev`. Everything Git tracks is part of the copy, so do not commit secrets.
- **Draft pull requests** · The included GitHub App can only read. For this step you need [your own app](docs/github-login.md#provide-the-github-app-once) with write access.

The run has been tested with a simulated Anthropic API only. Start with a small limit. [Setup, limits and error messages](docs/agent-runs.md)

## Web and Windows

| Deployment | Pick it when | Entry point |
| --- | --- | --- |
| Flutter web | You want a local browser session | [Quick start](#quick-start) · [Client](apps/factory_dashboard/README.md) |
| Portable bundle | You need a prebuilt server and web assets for a matching platform | [Build and transfer](infrastructure/portable/README.md) |
| Windows x64 | You want a native window and a private engine process | [Windows builds](docs/windows.md#local-dart-builds) |
| Docker Compose | You want an isolated service with a persistent board volume | [Dart Compose](infrastructure/README.md#dart-compose) · [Transfer ZIP](infrastructure/README.md#dart-compose-zip) |

Build a local bundle and inspect it before copying it to another machine.

```sh
sh start.sh --rebuild --build-only
dart tools/check_portable.dart
```

### Windows x64

Install Visual Studio with Desktop development with C++, the Windows SDK and Flutter. Run the first command in PowerShell for the window test and portable ZIP. The second requires Inno Setup 6 and produces the installer and checksums under `.factory/dart-windows`.

```powershell
./scripts/build-windows.ps1 -TestWindow
./scripts/package-windows.ps1
```

### Docker Compose

Docker packages Flutter Web and the Dart server into **one image**. Compose starts the `dashboard` service from that image. The browser loads the UI and calls the API on the same port.

```mermaid
flowchart TD
  Source["Reviewed Git revision"] --> Web["Flutter Web · release"]
  Source --> Server["Dart server · amd64 or arm64"]
  Web --> Build["Docker Buildx · Dockerfile.dart"]
  Server --> Build
  Build --> Image["Local image · factory-migration"]
  Image --> Start["Compose starts dashboard"]
  Start --> Health{"Server ready?"}
  Health -->|"Yes"| Open["Open dashboard"]
  Health -->|"No"| Logs["Check container logs"]
```

The `container` command in the [build tool](tools/dart_distribution.dart) prepares the server and builds the [Docker image](infrastructure/Dockerfile.dart). [compose.dart.yaml](compose.dart.yaml) uses that local image. Keep the same Git revision throughout the build.

Start in a clean Linux checkout with Docker Compose v2 and Buildx. Free port 8765 first. Set `arm64` on ARM64. Then open the dashboard and [sign in with GitHub](#github-sign-in). To use your own GitHub App, add the [client ID override](docs/github-login.md#docker-compose) to the `up` command.

```sh
export FACTORY_ARCH=amd64
flutter pub get --enforce-lockfile
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --release --no-pub --no-web-resources-cdn)
dart run tools/dart_distribution.dart container "$FACTORY_ARCH"
docker compose -f compose.dart.yaml config --quiet
docker compose -f compose.dart.yaml up -d --wait
docker compose -f compose.dart.yaml ps
```

If the service stays unhealthy, inspect recent messages with `docker compose -f compose.dart.yaml logs --tail=50 dashboard`.

The image contains Git but no Flutter. To run `flutter analyze` and `flutter test` for projects you trust, [add the Flutter container](docs/project-overview.md#flutter-checks-in-docker). It sees your projects but not the board, keys or sign-ins.

**Other ways to get the image**

- **Download a package** · The [ready-made package](#ready-made-docker-package) contains the compiled server and the web app. You need no Flutter.
- **Build with Compose** · Replace `container` with `prepare-container` and run `docker compose build dashboard`. Both the [root configuration](compose.yaml) and the [infrastructure variant](infrastructure/compose.yaml) include the build step.
- **Transfer a ZIP to another Linux machine** · After `prepare-container`, run `dart run tools/docker_bundle.dart "$FACTORY_ARCH"` to create the [transfer package](infrastructure/README.md#dart-compose-zip). Docker builds the image on the destination host.
- **Use a published image** · Use [compose.ghcr.yaml](compose.ghcr.yaml) with a [verified Dart tag](infrastructure/README.md#github-container-registry) or the default `latest`. `latest` still contains 2.0.0-rc.15. For 2.0.0, use the ready-made package. Start it from a checkout with `docker compose -f compose.ghcr.yaml up -d --wait`. The image supports AMD64 and ARM64 and needs neither a build nor a sign-in to GitHub's registry. This variant omits the local reports mount.

### Compose networking and ports

The dashboard alone needs port `8765`. The [n8n overlay](compose.n8n.yaml) adds the editor on port `5678` with the `automation` profile. Both published ports bind to loopback on the Docker host.

```mermaid
flowchart TD
  subgraph Host["Docker host · local ports"]
    Web["Browser · 127.0.0.1:8765"]
    Editor["Browser · 127.0.0.1:5678"]
  end
  subgraph Net["Shared Compose network"]
    N["n8n · optional"]
    D["dashboard · Shelf and Flutter Web"]
    N -->|"HTTP to dashboard:8765"| D
  end
  Web -->|"Port 8765"| D
  Editor -->|"Port 5678"| N
```

**Which address goes where?** In a browser on the Docker host, open the [local health endpoint](http://127.0.0.1:8765/api/health). In an n8n HTTP Request node, use `http://dashboard:8765/api/health`. Inside that container, `localhost` refers to n8n itself. From another machine, use the [SSH tunnel](#raspberry-pi-access).

### Volumes and backups

This diagram shows the local combination of `compose.dart.yaml` and `compose.n8n.yaml`. The arrows distinguish writable Docker volumes from folders the containers can only read.

```mermaid
flowchart TD
  R["Host · .factory/runs"] -->|"read only · /reports"| D["dashboard"]
  W["Host · infrastructure/n8n/workflows"] -->|"read only · /workflows"| N["n8n"]
  D <-->|"/data"| Board[("dart-board · board and accounts")]
  D <-->|"/projects"| Projects[("projects · cloned Flutter projects")]
  N <-->|"/home/node/.n8n"| State[("n8n_data · workflows and credentials")]
```

- **Stop** · `docker compose -f compose.dart.yaml down` retains the board. With n8n enabled, use `docker compose -f compose.dart.yaml -f compose.n8n.yaml --profile automation down`. Omit `-v` to preserve managed volumes.
- **Projects** · The image contains Git. [Clone or connect projects](docs/project-overview.md#projects-in-docker) in the dashboard. Flutter checks need the additional [Flutter container](docs/project-overview.md#flutter-checks-in-docker).
- **Back up** · Save `dart-board` and `n8n_data` and keep `N8N_ENCRYPTION_KEY` separately. Edits made in the n8n editor live in the n8n volume. The JSON templates in the repository stay unchanged. See [Run n8n day to day](#run-n8n-day-to-day).
- **Raspberry Pi** · The [Pi bundle](infrastructure/pi/compose.yaml) uses external volumes and `./reports`. Follow the [backup and adoption guide](infrastructure/pi/README.md) before switching. For an older Python board, use the [reference configuration](compose.reference.yaml) with its original project name.

[Back to contents](#table-of-contents) · [Set up n8n](#n8n-automation) · [Docker operations and rollback](infrastructure/README.md)

## n8n automation

[n8n](https://n8n.io/) is a separate tool that starts steps on a schedule or after an event. Software Factory does not need it. With it, you no longer have to open the dashboard to find out that something is waiting.

n8n keeps the schedule and sends the messages. Software Factory runs the check and decides what the result means. n8n can only start fixed checks. It cannot choose a command, a path or another project, and it cannot approve, merge or publish.

| Your n8n | Good for | You need | Start here |
| --- | --- | --- | --- |
| Own computer or server with Docker | Trying it out, local AI model, no public address | Docker with Compose v2 | [Run n8n yourself](#self-hosted-n8n) |
| Raspberry Pi | Running all day | A 64-bit Pi, SSH | [ARM64 deployment guide](infrastructure/pi/README.md) |
| Account at n8n.io | No server for n8n | A plan at n8n and a tunnel to your computer | [Connect n8n Cloud](#n8n-cloud) |

n8n Cloud has not been tested with a real account and the Pi package not on a physical Pi. New to n8n? Run it yourself and import [factory-health.json](infrastructure/n8n/workflows/factory-health.json) first. It needs no key and shows at once whether the connection works.

### Which workflow for which purpose

The repository contains 14 workflows in three folders. All of them are inactive after the import and contain no keys.

| Folder | Content | Take it if |
| --- | --- | --- |
| [examples](infrastructure/n8n/examples) | Five [ready-made examples](#n8n-examples) for chat, mail, GitHub events, outages and issue drafts | you want a message or a draft |
| [workflows](infrastructure/n8n/workflows) | Eight [single checks](#workflow-catalogue), one per file, for the internal Compose address | you want the results in the dashboard or build your own workflow on them |
| [cloud](infrastructure/n8n/cloud) | One [combined workflow](#n8n-cloud) for n8n Cloud | your plan counts every run |

Do not run several workflows for the same check. Only the first one to ask gets a result marked as new. [Why this matters](#combine-them)

### What n8n gets to see

| Workflow | Passes through n8n | Leaves your computer |
| --- | --- | --- |
| Checks of Software Factory | Name of the check, status, count, time and whether it changed | With your own n8n nothing, until you add a message |
| Chat message, mail, watchdog, GitHub event | The same, plus the address of your chat or mail server | The short message to your chat or mailbox |
| Issue drafts | Title and text of the GitHub issues, the draft | The draft to your chat. The model runs locally. |

Task titles, code and GitHub tokens stay in Software Factory. The address of your chat is readable in the workflow. Give access to the n8n editor only to people you trust.

- Every project has its own key. Software Factory stores only its SHA-256 digest.
- The key works for the checks of this one project, not for signing in.
- **Projects → Automation** shows the last call and rejected calls. **Replace key** and **Disconnect n8n** take effect at once.

### n8n Cloud

You need no server for n8n. Software Factory keeps running on your computer. A tunnel gives n8n a public HTTPS address that reaches only the automation, never your dashboard.

```mermaid
flowchart LR
  C["n8n Cloud"] -->|"HTTPS + key"| T["Tunnel"] --> F["Software Factory<br/>on your computer"]
  F -->|"status and count"| C
```

1. **Create a key** · Open **Projects → Automation** as an administrator, choose your project and select **Create key**. Copy it at once, because it is shown only once. Every project has its own key.
2. **Open a tunnel** · Point [Cloudflare Tunnel or Tailscale Funnel](docs/n8n-cloud.md#2-open-the-tunnel) to port `8765`.
3. **Enter the address** · Save the name of your tunnel on the same page and select **Check address**.
4. **Import the workflow** · Load [factory-cloud.json](infrastructure/n8n/cloud/factory-cloud.json) in n8n Cloud. Enter your address in **Your settings** and add the key as **Header Auth** with the name `X-Factory-Automation`.
5. **Test and publish** · Run it once by hand, then publish it. Replace the last step with Slack, email or another n8n node to get messages.

One workflow checks issues, pull requests, agent suggestions and notifications every hour. That is up to 744 runs a month. n8n Starter included 2,500 on 25 December 2026 ([current plans](https://n8n.io/pricing/)). Your computer and the tunnel must be running when n8n calls. n8n receives no task titles, code or GitHub tokens.

![n8n Cloud workflow with settings, checks, filter and error path](docs/screenshots/n8n-cloud-workflow.png)

*`factory-cloud.json` after the import. For messages, see the [n8n examples](#n8n-examples).*

[Full n8n Cloud guide with Docker, limits and troubleshooting](docs/n8n-cloud.md)

### Self-hosted n8n

**Running on a Raspberry Pi?** The [ARM64 deployment guide](infrastructure/pi/README.md) covers a new installation, SSH access, existing data and restore testing. The [Pi bundle](docs/n8n.md#build-the-raspberry-pi-package) includes the web client and a native Dart launcher. Use `./pi start` for a fresh installation or `./pi adopt` after stopping and backing up the old stack. The installer connects all eight templates in a fresh n8n profile and tests authenticated delivery. Skip the manual import below when using this package.

The optional [eight workflow templates](infrastructure/n8n/workflows) ship inactive. Start with health. The other seven cover agents, dependencies, issues, notifications, pull requests, quality and release checks. The Windows desktop has no HTTP listener. Use a separate web service and profile for schedules.

1. Complete the Docker setup. Set `N8N_IMAGE` to a reviewed image tag or digest and keep a persistent random `N8N_ENCRYPTION_KEY` in your secret manager.
2. Run the following commands in the same project directory.

```sh
docker compose -f compose.dart.yaml -f compose.n8n.yaml --profile automation config --quiet
docker compose -f compose.dart.yaml -f compose.n8n.yaml --profile automation up -d --wait
```

3. Create the owner at [localhost:5678](http://localhost:5678). Import [factory-health.json](infrastructure/n8n/workflows/factory-health.json). Run **Manual Trigger** and expect HTTP 200 with `{"status":"ok"}`.
4. Open **Projects → Automation**, choose the project and select **Create key**. Copy it at once, because it is shown only once. Store the key in n8n **Header Auth** as `X-Factory-Automation`. Every project has its own key. [Key setup and rotation](docs/n8n.md#connect-a-project)
5. Test one scoped workflow manually. Inspect **Projects → Automation** before enabling a schedule. The image has no Flutter without the [Flutter container](docs/project-overview.md#flutter-checks-in-docker). A `blocked` result requires investigation. Workflows cannot grant approval, merge or publish a release.

<details>
<summary>Dashboard and n8n execution examples</summary>

![Automation panel with project evidence](docs/screenshots/automation-dashboard.png)

![Manual n8n workflow run](docs/screenshots/n8n-execution.png)

[Setup, security and limitations](docs/n8n.md)

</details>

### n8n examples

Five workflows to import and adapt. The first four work with n8n Cloud and with your own n8n. The issue drafts need your own n8n. All of them are inactive and contain no keys.

| I want to … | Import | Starts | Runs in 31 days |
| --- | --- | --- | --- |
| get a chat message about new issues, pull requests or tasks | [chat-message.json](infrastructure/n8n/examples/chat-message.json) | every hour | 744 |
| read a summary before work | [morning-mail.json](infrastructure/n8n/examples/morning-mail.json) | weekdays at 07:50 | about 23 |
| react as soon as something happens on GitHub | [github-event.json](infrastructure/n8n/examples/github-event.json) | on every event | one per event |
| know when my computer or tunnel is down | [watchdog.json](infrastructure/n8n/examples/watchdog.json) | every hour | 744 |
| let a local AI model sort new issues and draft the work | [issue-drafts.json](infrastructure/n8n/examples/issue-drafts.json) | every hour | 744 |

```mermaid
flowchart LR
  subgraph Start["What starts it"]
    Time["Schedule"]
    Event["GitHub Actions"]
  end
  subgraph N["n8n"]
    Ask["Ask Software Factory"] --> New{"New and not ok?"}
  end
  Time --> Ask
  Event -->|"webhook + key"| Ask
  Ask <-->|"name, status, count"| F["Software Factory"]
  New -->|"yes"| Out["Chat · mail · any n8n node"]
  New -->|"no"| Quiet["No message"]
  Out --> You["You decide in the dashboard"]
```

**Set up the first four in the same way**

1. Import the file and open **Your settings**. Enter your address: the tunnel for [n8n Cloud](#n8n-cloud), `http://dashboard:8765` for [n8n in the same Compose network](#self-hosted-n8n).
2. Open **Ask Software Factory** and select your **Header Auth** credential with the name `X-Factory-Automation`. The watchdog needs no key.
3. Run it by hand, check the result and publish it.

| Your settings | Header Auth |
| --- | --- |
| ![Fields for address, chat webhook and the list of checks](docs/screenshots/n8n-your-settings.png) | ![HTTP Request node with Header Auth and the Software Factory credential](docs/screenshots/n8n-header-auth.png) |

#### Chat message

![Executed workflow: three checks, one new result, one chat message](docs/screenshots/n8n-chat-message.png)

Create an incoming webhook in Slack or Mattermost and enter it as `chatWebhook`. Treat this address like a password, because anyone who knows it can post. **Send chat message** builds the text with this expression:

```js
{{ JSON.stringify({ text: 'Software Factory · ' + $json.job + ': ' + $json.status + ' (' + $json.count + ')' }) }}
```

Example messages:

```text
Software Factory · issues: review (3)
Software Factory · pulls: review (2)
```

Discord expects `content` instead of `text`. For Telegram, Teams or others, replace the last node with the matching n8n node.

#### Morning mail

![Executed workflow: four checks become one mail](docs/screenshots/n8n-morning-mail.png)

Enter `sender` and `recipient` and select your SMTP credential in **Send mail**. This is the result with sample data:

![Mail with four checks, their status and the number of open items](docs/screenshots/n8n-mail-result.png)

Choose the checks in the `jobs` list. `quality` stays `blocked` until a [checkout is linked](docs/n8n.md#github-and-flutter-on-a-trusted-host).

```json
["issues", "pulls", "agents", "quality", "dependencies", "release"]
```

#### GitHub event

![Executed workflow: a GitHub event starts the matching check](docs/screenshots/n8n-github-event.png)

GitHub does not have to wait for the next schedule. A small GitHub Actions workflow calls n8n, and n8n asks Software Factory.

```mermaid
sequenceDiagram
  participant G as GitHub Actions
  participant N as n8n
  participant F as Software Factory
  participant C as Chat
  G->>N: POST webhook, event = issues
  N->>N: Check X-Trigger-Key
  N->>F: POST /api/n8n/issues + key
  F-->>N: review, count 3, changed
  N->>C: issues: review (3)
```

1. In **GitHub calls** create a second **Header Auth** credential with the name `X-Trigger-Key` and a new random value. Do not reuse the Software Factory key.
2. Publish the workflow and copy its **Production URL**.
3. In your GitHub repository save the URL as secret `N8N_FACTORY_WEBHOOK` and the value as `N8N_FACTORY_TRIGGER_KEY`.
4. Add this file as `.github/workflows/ask-factory.yml`:

```yaml
name: Ask Software Factory
on:
  issues:
    types: [opened, reopened]
  pull_request:
    types: [opened, reopened, ready_for_review]
permissions: {}
jobs:
  notify:
    if: github.event.pull_request.head.repo.fork != true
    runs-on: ubuntu-latest
    steps:
      - env:
          URL: ${{ secrets.N8N_FACTORY_WEBHOOK }}
          KEY: ${{ secrets.N8N_FACTORY_TRIGGER_KEY }}
        run: |
          curl -fsS --max-time 20 "$URL" \
            -H "X-Trigger-Key: $KEY" \
            -H "Content-Type: application/json" \
            -d "{\"event\":\"$GITHUB_EVENT_NAME\"}"
```

The **Choose the check** node decides which event starts which check. It ignores everything else:

```js
const jobs = { issues: 'issues', pull_request: 'pulls' };
const job = jobs[$('GitHub calls').first().json.body?.event];
if (!job) return [];
return [{ json: { address: $json.address, job } }];
```

This needs an n8n that GitHub can reach. n8n Cloud has a public address. A Raspberry Pi without one should stay with a schedule.

#### Watchdog

![Workflow with health check, comparison and chat message](docs/screenshots/n8n-watchdog.png)

It calls `/api/health` up to three times and sends one message when the state changes, not one per failed run. The **Only when it changes** node remembers the last state:

```js
const healthy = $input.first().json.status === 'ok';
const memory = $getWorkflowStaticData('global');
const before = memory.healthy ?? true;
memory.healthy = healthy;
if (healthy === before) return [];
return [{ json: { text: healthy ? '✅ Software Factory is back.' : '🔴 Software Factory is not reachable.' } }];
```

n8n keeps this memory only for published workflows, so a manual run always starts fresh.

#### Issue drafts with a local model

n8n reads new issues from GitHub. An AI model on your own computer sorts each one as bug, feature, docs or question, suggests an urgency and drafts a goal with checks. You get the draft as a chat message and decide what goes on the board.

```mermaid
flowchart LR
  G["GitHub issues"] -->|"read only"| N["n8n"] <--> M["Local model<br/>Ollama"]
  N -->|"draft"| C["Chat"] --> You["You decide"]
```

It needs no API key and costs nothing per run. The issue text goes to your model and your chat, not to an AI provider. The workflow only reads from GitHub. It creates no card, label or reply.

![Workflow from the GitHub issues through the local model to the chat message](docs/screenshots/n8n-issue-drafts.png)

**Set it up.** You need [your own n8n](#self-hosted-n8n), about 3 GB of disk space, 5 GB of free memory and a chat webhook.

1. Start Ollama next to n8n, with the same `N8N_IMAGE` and `N8N_ENCRYPTION_KEY` as before. Then load the model once.

   ```sh
   export OLLAMA_IMAGE=ollama/ollama:0.40.26
   docker compose -f compose.dart.yaml -f compose.n8n.yaml -f compose.ollama.yaml --profile automation up -d --wait
   docker compose -f compose.dart.yaml -f compose.n8n.yaml -f compose.ollama.yaml --profile automation exec ollama ollama pull qwen3:4b-instruct
   ```

2. Import [issue-drafts.json](infrastructure/n8n/examples/issue-drafts.json) and fill in **Your settings**: `repository` as `owner/name`, `language` and `chatWebhook`. Keep `limit` at 5 on a slow computer.
3. Run it by hand and compare the drafts with the issues. Publish it only if they help you.

A message has this structure. The content is invented:

```text
#42 Total is wrong after deleting an entry
https://github.com/your-name/your-repository/issues/42
AI draft, please check: bug, urgency normal
The total still contains an entry that was deleted.
Goal: The total matches the visible entries at any time.
- Delete an entry. The total changes at once.
Missing: App version; platform
```

**How good is it?** Before the run, the expected answers for 24 invented issues in English and German were written down. `qwen3:4b-instruct` got the kind right in 21 of 24 cases and the urgency in 14 of 24. It found all five urgent issues. An issue took about 14 seconds on four CPU cores. Treat the urgency as a hint and read the issue before you act.

**Strangers write issues.** A text can try to steer the model. The model has no tools and fills in fixed fields only. The workflow removes links and mentions. A misleading draft is still possible, and in the test one such issue was sorted as the wrong kind.

[Private repositories, Ollama without Docker and all limits](docs/n8n-local-model.md)

#### Combine them

- **One messenger per check** · Software Factory marks a result as `changed` only once, for whoever asks first. If the mail runs before the chat workflow, the chat stays silent about it. Give each check to one message workflow. The mail always lists everything.
- **Stay within your plan** · Chat, mail and watchdog together need about 1,511 runs a month. Do not run `factory-cloud.json` and `chat-message.json` side by side, because they ask for the same checks.
- **You keep the decision** · n8n reports. Importing issues, merging and publishing remain steps for a person in the dashboard.

![Automation panel with an unread notification and results of the four checks](docs/screenshots/n8n-results-en.png)

*Projects → Automation after the example runs, with sample data.*

### Workflow catalogue

Each link opens an importable JSON file. The exports are **inactive**. Both triggers feed the same HTTP Request node. The schedule runs only after publication. The [Compose overlay](compose.n8n.yaml) sets `Europe/Berlin`.

| Template | Schedule | HTTP request | Purpose |
| --- | --- | --- | --- |
| [health](infrastructure/n8n/workflows/factory-health.json) | 15 min | `GET /api/health` | Check whether Shelf responds. |
| [issues](infrastructure/n8n/workflows/factory-issues.json) | 15 min | `POST /api/n8n/issues` | Identify open issues missing from the board. |
| [pulls](infrastructure/n8n/workflows/factory-pulls.json) | 15 min | `POST /api/n8n/pulls` | Find open, non-draft PRs awaiting approval. |
| [agents](infrastructure/n8n/workflows/factory-agents.json) | 15 min | `POST /api/n8n/agents` | Suggest one eligible task per available worker. |
| [quality](infrastructure/n8n/workflows/factory-quality.json) | 2 h | `POST /api/n8n/quality` | Verify analysis and tests for the current revision. |
| [dependencies](infrastructure/n8n/workflows/factory-dependencies.json) | Daily 08:00 | `POST /api/n8n/dependencies` | List package updates from the outdated check. |
| [release](infrastructure/n8n/workflows/factory-release.json) | 1 h | `POST /api/n8n/release` | Check the latest candidate, revision and artifact proof. |
| [notifications](infrastructure/n8n/workflows/factory-notifications.json) | 5 min | `POST /api/n8n/notifications` | Collect unresolved results in the local inbox. |

The three nodes inside the box belong to n8n. The selected template fixes the route. [Shelf](packages/factory_server/lib/src/http.dart) and the [Dart automation service](packages/factory_server/lib/src/automation.dart) check the request and credential, then run the job and store its result. Only one instance of a job can run per project at a time.

```mermaid
flowchart TD
  subgraph N["n8n · one template per workflow"]
    Manual["Manual Trigger"] --> Call["HTTP Request"]
    Timer["Schedule Trigger"] --> Call
  end
  Call -->|"GET /api/health"| Health["200 · ok"]
  Call -->|"POST /api/n8n/…"| Guard{"Authorized?"}
  Guard -->|"No"| Deny["403"]
  Guard -->|"Yes"| Busy{"Job already active?"}
  Busy -->|"Yes"| Retry["409 · busy"]
  Busy -->|"No"| Run["Dart evaluates the job"]
  Run --> DB[("Local details")]
  Run --> Reply["Summary to n8n"]
```

#### Automation stereotypes

**Profile** · This documentation model extends the UML metaclass `Operation` with two stereotypes. `«HealthProbe»` tests availability. `«ProjectJob»` requires a project and a header credential. The names describe the [HTTP contract](packages/factory_server/lib/src/http.dart) and have no corresponding Dart annotations.

<details>
<summary>Show diagram · Automation stereotypes</summary>

![HealthProbe and ProjectJob extend Operation with method and path constraints.](docs/diagrams/uml/profile-en.svg)

</details>

### Test an automation request

From the machine running the web service, check the loopback address. In the Compose network the templates use `http://dashboard:8765` instead. A healthy service returns `{"status":"ok"}`.

```sh
curl -q --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8765/api/health
```

After configuring Header Auth, use Bash to reproduce one **agents** request. This records a local suggestion run without assigning or starting tasks. The prompt takes the original 64-character header key. Keep it out of saved commands. No request body, query string, browser cookie, Origin header or redirect is needed.

```bash
(
  set +x
  read -rsp 'X-Factory-Automation > ' key || exit 1
  printf '\n'
  [[ $key =~ ^[0-9a-f]{64}$ ]] || exit 2
  printf 'X-Factory-Automation: %s\n' "$key" |
    curl -q --noproxy '*' -sS -i -X POST -H @- --max-time 15 \
      http://127.0.0.1:8765/api/n8n/agents
)
```

Example response body for two suggestions. Only these five fields go back to n8n. Open **Projects → Automation** as an administrator for task and worker details.

```json
{
  "job": "agents",
  "status": "review",
  "count": 2,
  "time": "2026-12-24T10:15:00.000Z",
  "changed": true
}
```

| Response | Next step |
| --- | --- |
| `200 · ok` | Check the timestamp. No follow-up was reported for this job. |
| `200 · review` | Review suggestions or the release candidate in the dashboard. |
| `200 · blocked` | Inspect the missing prerequisite, such as a trusted checkout or current evidence. |
| `403` | Check the host, header name, digest, project and empty request. |
| `409 · busy` | Wait for the active job in this project to finish. |
| `502 · error` | Inspect the failed evaluation in the dashboard before retrying. |

#### Who answers n8n

**Communication** · Follow the message numbers on the successful `agents` path. [Automation](packages/factory_server/lib/src/automation.dart) reads the task graph and saves the outcome locally. Only the summary returns to n8n.

![Dashboard delegates to _Automation, which reads TaskBoard and writes through _Records.](docs/diagrams/uml/communication-en.svg)

### Automated Flutter checks

Both jobs require a trusted checkout with no local changes. Start with stored results. They must match the directory, branch and commit. To allow fresh execution on a trusted host, [configure the checkout](docs/n8n.md#github-and-flutter-on-a-trusted-host), name the project in `FACTORY_N8N_PROJECT`, set `FACTORY_WEB_TOOLS=1` and pin `FACTORY_N8N_COMMIT` to the reviewed 40-character SHA. If the checkout changes during verification, the job is blocked. The dashboard buttons always inspect existing results.

```mermaid
flowchart TD
  Quality["quality · analyze + test"] --> Pin{"Commit pin?"}
  Deps["dependencies · outdated"] --> Pin
  Pin -->|"Unset"| Read["Read stored results"]
  Pin -->|"SHA matches, tools enabled"| Run["Run Flutter"]
  Pin -->|"Wrong SHA or tools off"| Block["blocked"]
  Read --> Result{"Result?"}
  Run --> Result
  Result -->|"Missing or stale"| Block
  Result -->|"Failed"| Error["error"]
  Result -->|"Passed"| Done["ok · review if updates exist"]
```

### Local inbox

**Example** · A dependency check finds two package updates. The next notifications run lists **one** job requiring review. Mark the digest as read. It stays read while the underlying results remain identical. After a successful recheck clears the finding, the next digest drops that alert.

```mermaid
flowchart TD
  GitHub["issues · pulls"] --> Last[("Latest result per job")]
  SDK["quality · dependencies"] --> Last
  Board["agents · release"] --> Last
  Poll["notifications · every 5 min"] --> Read["Read outstanding results"]
  Last --> Read
  Read --> Digest{"Inbox content changed?"}
  Digest -->|"Yes"| New["New entry"]
  Digest -->|"No"| Keep["Refresh time and keep read state"]
  New --> Inbox["Projects → Automation"]
  Keep --> Inbox
```

The health probe stays in n8n's execution history. The dashboard keeps up to 50 project run entries. Notifications stay local. Importing issues, merging changes and publishing releases remain operator decisions.

### Run n8n day to day

- **Back up** · Save the `n8n_data` volume and `N8N_ENCRYPTION_KEY` in separate places. Without this key, n8n cannot read its stored credentials any more. The downloaded models in `ollama_models` need no backup.
- **Update n8n** · Back up, set `N8N_IMAGE` to the new tag and run the same `up` command again. Then start one workflow by hand. Not every workflow has been tested with every n8n version.
- **Change a key** · Select **Replace key** under **Projects → Automation** and enter the new value in the n8n credential. The old key stops working at once.
- **Stop** · Unpublish a workflow to end its schedule. **Disconnect n8n** blocks the project even if a workflow is still running.
- **After a restart of Software Factory** · `issues` and `pulls` use the GitHub sign-in of an administrator and report `blocked` until someone signs in again. For permanent access, [set a read-only token on the server](docs/n8n.md#github-and-flutter-on-a-trusted-host).

#### When a workflow fails

| What you see in n8n | Cause and next step |
| --- | --- |
| Connection refused with `localhost` in the address | In the n8n container, `localhost` is n8n itself. Use `http://dashboard:8765`. |
| `dashboard` is not found | n8n does not run in the same Compose network. Start both with the two Compose files from [the setup](#self-hosted-n8n). n8n Cloud needs your tunnel address. |
| `403` | Wrong key, header name or address. The dashboard shows rejected calls. |
| `409` | The same check is still running. Wait for it. |
| `502` or `530` through a tunnel | The tunnel cannot reach your computer, or a check failed. Look at **Projects → Automation**. |
| Green run, but no message | Nothing new was found, or another workflow asked first. [Combine them](#combine-them) |
| Green run with `blocked` | Something is missing, for example a linked checkout, a current test result or the GitHub sign-in. A green run in n8n does not mean that your tests passed. |
| Issue drafts: model not found | Load it with `ollama pull` as shown [above](#issue-drafts-with-a-local-model). |
| Issue drafts: the same draft arrives again | n8n remembers sent drafts only in published workflows. A run by hand starts fresh. |

### Raspberry Pi access

With an SSH host alias named `factory-pi` and both local ports free, open this tunnel on your workstation. Keep the terminal open and visit [Software Factory](http://127.0.0.1:8765) and [n8n](http://localhost:5678). For an existing installation, follow the [backup and adoption instructions](infrastructure/pi/README.md) before connecting new workflows.

```sh
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:8765:127.0.0.1:8765 \
  -L 127.0.0.1:5678:127.0.0.1:5678 factory-pi
```

#### Software on the Pi

**Deployment** · In this [ARM64 setup](infrastructure/pi/compose.yaml), both containers run on the Pi. The laptop forwards two local ports over one SSH connection. The n8n request stays on the Pi.

![Laptop and Pi connected by SSH, dashboard and n8n connected by HTTP.](docs/diagrams/uml/deployment-en.svg)

[Back to contents](#table-of-contents) · [Credential setup and recovery](docs/n8n.md) · [Pi package build](docs/n8n.md#build-the-raspberry-pi-package)

## Architecture

The [Pub workspace](pubspec.yaml) shares application code across browser, desktop and CLI. The web server uses Shelf. Windows communicates with its child process over private JSON pipes. Drift manages SQLite storage.

### UML diagram index

| View | Jump to a UML diagram |
| --- | --- |
| Structure | [Class](#board-classes) · [Object](#one-running-dashboard) · [Component](#client-interfaces) · [Composite structure](#dashboard-internals) |
| Organization | [Package](#dart-package-dependencies) · [Deployment](#software-on-the-pi) · [Profile](#automation-stereotypes) |
| Behavior | [Use case](#board-permissions) · [Activity](#parallel-sdk-checks) · [State machine](#task-transitions) |
| Interaction | [Sequence](#concurrent-edits) · [Communication](#who-answers-n8n) · [Interaction overview](#review-decisions) · [Timing](#session-lifetime) |

The diagrams cover selected parts of the system. Edit the class, state and sequence diagrams here. Regenerate the other figures with the [Dart renderer](tools/readme_uml.dart) using `dart tools/readme_uml.dart`.

#### Client interfaces

**Component** · Arrows point to the service a client uses. Windows passes requests through [DesktopSession](packages/factory_server/lib/src/desktop_session.dart) to the same handler without opening a listening port.

![Web and n8n use HTTP, Windows uses a JSON pipe, the CLI shares quality code.](docs/diagrams/uml/components-en.svg)

The [Flutter UI](apps/factory_dashboard/lib) connects through the [browser adapter](apps/factory_dashboard/lib/browser_transport.dart) or the [Windows shell](apps/factory_windows). Inspect the [server](packages/factory_server), [core](packages/factory_core), [quality runner](packages/factory_quality/lib/src/runner.dart) and [browser checks](packages/factory_browser) for implementation details. The [report extension](extensions/factory_reports) handles offline evaluations.

#### Dashboard internals

**Composite structure** · The squares mark logical ports on [Dashboard](packages/factory_server/lib/src/http.dart). For a task edit, `Access.current` resolves the session and `TaskBoard.change` validates the edit. Both parts use the same database inside the write transaction.

<details>
<summary>Show diagram · Dashboard internals</summary>

![Session and task interfaces connect Access and TaskBoard to BoardStore.](docs/diagrams/uml/composite-en.svg)

</details>

#### Board classes

**Class** · Selected members of the [Dart server](packages/factory_server/lib/src/http.dart). Each dashboard references one `Access` and one `TaskBoard`. Both hold a [BoardStore](packages/factory_server/lib/src/board.dart), which extends Drift’s `GeneratedDatabase`.

```mermaid
classDiagram
  class Dashboard {
    +bool desktopMode
    +handler(int port) Handler
    +snapshotFor(user)
  }
  class Access {
    +Set~String~ projects
    +current(token, expected)
  }
  class TaskBoard {
    +Set~String~ agents
    +graph()
    +change(data, user)
  }
  class BoardStore {
    +File file
    +int schemaVersion
    +rows(query, args)
  }
  Dashboard --> "1" Access : access
  Dashboard --> "1" TaskBoard : board
  Access --> "1" BoardStore : db
  TaskBoard --> "1" BoardStore : db
  GeneratedDatabase <|-- BoardStore
```

#### One running dashboard

**Object** · Example snapshot after `Dashboard.open` for a single project in Docker. Follow both `db` links to the same object. The underlined names identify example instances.

<details>
<summary>Show diagram · One running dashboard</summary>

![The auth and tasks objects share store, backed by /data/board.sqlite3.](docs/diagrams/uml/objects-en.svg)

</details>

### Concurrent edits

**Sequence** · Two people can open the same card. If one saves first, the second editor needs to compare the newer revision before trying again. The [web transport](apps/factory_dashboard/lib/browser_transport.dart) uses an ETag to detect unchanged snapshots. The task revision protects writes.

```mermaid
sequenceDiagram
  participant A as Flutter Web
  participant S as Shelf
  participant B as Board
  A->>S: GET /api/snapshot
  S-->>A: 200 · snapshot and ETag
  A->>S: GET /api/snapshot with If-None-Match
  alt Visible data unchanged
    S-->>A: 304 · keep current view
  else Visible data changed
    S-->>A: 200 · updated snapshot and ETag
  end
  A->>S: POST /api/tasks with task revision
  S->>B: Check permissions and revision
  alt Current revision and allowed edit
    B-->>S: Save changes
    S-->>A: 200 · updated board
  else Another editor saved first
    B-->>S: Reject stale edit
    S-->>A: 409 · reload and compare
  end
```

[Transport test](packages/factory_browser/test/flutter_transport_test.dart) · [Task editor test](packages/factory_browser/test/task_entry_test.dart) · [Back to contents](#table-of-contents)

## Operations and data

- **Access** · Choose the least privileged role among `admin`, `operator`, `developer` and `viewer`. Limit project access, revoke stale sessions and inspect the audit trail. Keep loopback services private.
- **Backups** · Record the active profile and version. Stop writers, copy the complete state directory or volume and test a restore in a separate location. Verify accounts, cards and reports before switching over. Keep the original until the trial is accepted.
- **Trust** · Flutter checks execute project code with the runner’s permissions. Isolate unfamiliar repositories and keep production credentials out of runners. Enable checkout and tool access only where needed. Read [operations](docs/operations.md), [host setup](docs/flutter-host.md), [container limitations](docs/flutter-container.md), [runner endurance](docs/runner-endurance.md) and [Linux resource limits](docs/linux-budget.md).

### GitHub sign-in

Everyone signs in with their own GitHub account and manages its own Flutter projects and those of its organizations. The web dashboard, the Windows app and the React client no longer ask for a username and password.

<a href="docs/videos/github-login-en.mp4"><img src="docs/videos/github-login-en.gif" width="640" alt="Video: Sign in to SoftwareFactory with GitHub, 2 minutes 36 seconds"></a>

*Plays automatically · 2:36 · sample data. [Open with player controls and sound](docs/videos/github-login-en.mp4), 2 MB. [Deutsche Fassung](docs/videos/github-login-de.mp4)*

The video starts the ready-made Docker image, signs in with GitHub and opens your projects. It also shows how to include private projects and organizations.

1. **GitHub App included** · Software Factory signs in with the public app [Software Factory for Flutter](https://github.com/apps/software-factory-for-flutter). It has read-only access to Metadata, Contents, Issues and Pull requests. You do not need to create anything.
2. **Use your own app (optional)** · Create a GitHub App with **Device Flow** and the same permissions. Export its public client ID as `FACTORY_GITHUB_CLIENT_ID` before starting the server. A client secret is not needed. For Docker Compose, use the [override file](docs/github-login.md#docker-compose).
3. **Sign in** · Choose **Sign in with GitHub**, open GitHub from the dashboard and enter the displayed code. Your Flutter projects are loaded in the background. **Projects → GitHub-Sync** shows the progress.

```mermaid
sequenceDiagram
  actor You
  participant S as Software Factory
  participant G as GitHub
  You->>S: Sign in with GitHub
  S->>G: Request a code
  G-->>S: One-time code
  S-->>You: Show the code
  You->>G: Enter the code and confirm
  S->>G: Ask whether it is confirmed
  G-->>S: Access token, kept in memory
  S->>G: Find your Flutter projects
  S-->>You: Dashboard with your projects
```

- **Projects** · You see the Flutter repositories your account owns and those of [your organizations](docs/github-login.md#organizations) that you can write to. Forks are excluded. Install the GitHub App to include private repositories.
- **Roles** · The first person on an empty profile becomes administrator and can see all projects of that installation. Everyone after that joins as a developer with their own projects.
- **Sessions** · Access tokens stay in memory. Restarting the server asks everyone to sign in again.
- **Existing password accounts** · Back up the board and [link the account](docs/github-login.md#existing-profiles) once in the terminal before the first sign-in.

The [GitHub sign-in guide](docs/github-login.md) covers the setup and current limits.

### Session lifetime

**Timing** · Reading a board after four hours does not extend the [session](packages/factory_server/lib/src/access.dart). At eight hours, the next authenticated request needs a new login. The [expiry test](packages/factory_server/test/board_test.dart) advances the clock to that exact boundary.

![The session is valid before eight hours and expired from that instant.](docs/diagrams/uml/timing-en.svg)

## Dart operator CLI

Start by inspecting the plan. Later examples use `factory` as shorthand for `dart packages/factory_cli/bin/factory.dart` from the repository root. Read the [command guide](packages/factory_cli/README.md) and [offline JSON reports](packages/factory_cli/README.md#offline-reports) for input formats and blockers.

```sh
export FACTORY_ROOT="$PWD"
dart packages/factory_cli/bin/factory.dart doctor
dart packages/factory_cli/bin/factory.dart plan softwarefactory
dart packages/factory_cli/bin/factory.dart plan --local examples/adaptive_form
```

To inspect a runner, use `factory_server environment .` with the compiled server in your path. It reads cached Flutter version metadata first. Without a Dart version there, it probes the standalone Dart executable on the runner’s path. Missing SDKs stay absent from the report. Compare the `tools` and `locks` fields before repeating a check on another machine.

### Project profiles

| Profile | Example | Scope |
| --- | --- | --- |
| `softwarefactory` | `factory run softwarefactory --offline` | Repository configuration, Dart workspace and Flutter checks |
| `demobutton` | `factory plan demobutton ../demobutton --package-preview` | Package, example, coverage and publication dry run |
| `demoexpenses` | `factory plan demoexpenses ../demoexpenses` | App, focused tests and complete suite with coverage |

`demobutton` and `demoexpenses` are [invented samples](docs/flutter-projects.md). Use your own project and adjust the path. Use `analyze` to inspect metadata, `plan` to review steps and `run` to execute trusted code. Package preview is only for packages. Check both package and example SDK requirements. For coordinated work, review [the campaign example](campaigns/example.yaml) and [worker bundle instructions](docs/worker-bundle.md).

### Build a plan in Dart

Inspect the [registered `demobutton` profile](config/projects.yaml) without starting a process. After resolving workspace dependencies, save this example as `$HOME/factory_plan.dart`. Run it from the repository root so it reads the same registry as the CLI.

```dart
import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:factory_quality/factory_quality.dart';

void main() {
  final yaml = File('config/projects.yaml').readAsStringSync();
  final projects = parseProjectRegistry(yaml);
  final plan = profilePlan(projects['demobutton']!, preview: true);

  for (final step in plan) {
    print('${step.cwd}  ${step.argv.join(' ')}');
  }
}
```

```sh
dart --packages=.dart_tool/package_config.json "$HOME/factory_plan.dart"
```

The first column is the working directory. Look for `example` in the package checks and `flutter pub publish --dry-run` at the end. [profilePlan](packages/factory_quality/lib/src/planning.dart) only builds the command list. Nothing is published.

### Implementation notes

The [checkout inspector](packages/factory_core/lib/src/checkout.dart) checks root, remotes, manifest and target paths. When editing the [project registry](config/projects.yaml), run `factory sync --write`, inspect changes from the [synchronizer](packages/factory_core/lib/src/automation.dart) and commit generated routes with their source.

#### Dart package dependencies

**Package** · Each dashed arrow follows a direct dependency in a `pubspec.yaml`. The [CLI](packages/factory_cli/pubspec.yaml) and [server](packages/factory_server/pubspec.yaml) both use `factory_quality` and `factory_core`. Only dependencies among the six packages shown are included.

![Browser checks depend on the server. Quality checks and reports depend on core.](docs/diagrams/uml/packages-en.svg)

### Knowledge and integrations

| Feature | Setup and boundary |
| --- | --- |
| GitHub | Authenticate `gh` on the server. Try `factory github softwarefactory`. Enable `FACTORY_GITHUB=softwarefactory` for permitted dashboard users. The minimal container omits `gh`. |
| Web tools | [Connect trusted folders](docs/project-overview.md#connect-a-project) under **Projects → Checkouts**. `FACTORY_WEB_CHECKOUTS` fixes the list on the server. Enable `FACTORY_WEB_TOOLS=1` only on a host prepared to run project code. |
| Repository search | An administrator [switches it on](docs/project-overview.md#search-project-sources) for a connected project under **Knowledge**. For a fixed server setup, run `factory knowledge index softwarefactory --compact --partitioned` then `factory knowledge find softwarefactory "Coverage"`. Reindex after HEAD changes. Protect the plaintext index. Set `FACTORY_KNOWLEDGE=softwarefactory` for web access. |
| Curated notes | `factory knowledge audit` checks source digests. `factory knowledge sync` updates shared content. Local SQLite FTS5 search uses no external model. Keep private notes outside the shared skill. |
| Terminal | Follow the [project terminal guide](docs/project-terminal.md) to configure a trusted compiled binary with `FACTORY_CLI` and verify its digest. |

## T3 Code

Open the repository root and import [t3.json](t3.json) under **Settings → Projects → Actions**. Run setup in each new worktree. The actions are manual and target macOS and Linux.

## Connecting Warp

1. Limit the Warp GitHub integration to intended repositories. Review permissions for issues, labels, branches and draft PRs.
2. With authenticated `gh`, run `sh scripts/setup-labels.sh softwarefactory`. This changes repository labels.
3. In Warp, connect `jonasermert/SoftwareFactory`, branch `main`, directory `factory`. Check the synchronized definition and alias `SoftwareFactory`. Start with a documentation issue.
4. A maintainer applies `factory-ready` to start work. The foreman adds `factory:SoftwareFactory` for routing. The [settings](config/settings.yaml) set 45 minutes, two review rounds and three repair attempts. Manage provider spending separately.

## Issue to review

Describe the goal, boundaries and observable acceptance criteria in the target repository. Use the [specification template](factory/workers/spec/skills/spec-format/SKILL.md) and review the committed file in the draft PR.

### Review decisions

**Interaction overview** · Each `ref` frame represents an interaction. A repair returns to implementation. A change of scope goes back to the specification and requires approval again.

![Specification approval, tests, review and a human decision with two return paths.](docs/diagrams/uml/overview-en.svg)

After reviewing, replace the PR number and full commit hash in the following example and comment on the **original issue**.

> @warp I approve the specification in PR #12 at commit &lt;full SHA&gt;.

A changed specification needs fresh approval. Reuse the branch for corrections, compare the final SHA and stop on missing evidence. Use `@warp cancel` on the issue to request cancellation. Workers check at task boundaries. For local processes use Ctrl+C.

## Checkout quality checks

| Rule | Evidence required |
| --- | --- |
| Q-01 | Start with a clean Git checkout. |
| Q-02 | Reject unexpected untracked files even after a successful command. |
| Q-03 | Check the index for staged edits even if the working file looks unchanged. |
| Q-04 | Reject a changed HEAD or unexpected source changes. Review and commit repairs before retesting. |
| Q-05 | Require fresh valid LCOV for desktop checks and preserve failed exit codes. |
| Q-06 | Verify the final report against the measured bytes. See [quality evidence](docs/quality-dashboard.md). |
| Q-07 | Compare LCOV line and hit totals (`LF` and `LH`) with each record’s measurements. |

### Parallel SDK checks

**Activity** · In the [SDK matrix](packages/factory_server/lib/src/sdk_matrix.dart), `--preflight` or a version mismatch returns readiness immediately after the version check. With `--parallel` and separate SDK installations, the two probes use the same Git commit. The lower bar waits for both results.

![A decision leads to a readiness report or two concurrent SDK probes followed by a join.](docs/diagrams/uml/activity-en.svg)

### Quality and repair

Save redirected reports outside the checkout. Review missing suites, a failed process or a changed revision before retrying. When selecting Flutter suites, check available golden, accessibility and integration tests and supply the intended device. Coverage thresholds such as `--min-coverage 80` use the unrounded ratio. Opt-in formatting repairs can modify tracked files. Inspect the diff and rerun from a reviewed commit.

### Check coverage in Dart

Three of these four lines ran. Line 12 ran twice and counts as one covered line. Save the example as `$HOME/factory_coverage.dart` and run it from the repository root after dependency resolution.

```dart
import 'package:factory_quality/factory_quality.dart';

void main() {
  const lcov = '''
SF:lib/cart.dart
DA:10,1
DA:11,0
DA:12,2
DA:13,1
LF:4
LH:3
end_of_record
''';
  for (final minimum in [75, 80]) {
    final result = coverageSummary(lcov, minimum);
    print('${result['percent']}% / $minimum% → ${result['passed']}');
  }
}
```

```sh
dart --packages=.dart_tool/package_config.json "$HOME/factory_coverage.dart"
```

Expect `75.0% / 75% → true` and `75.0% / 80% → false`. Change `LH:3` to `LH:4` to see the [LCOV reader](packages/factory_quality/lib/src/evidence.dart) reject a contradictory report. The threshold uses the original counts before rounding.

[Back to contents](#table-of-contents)

## Check the Dart workspace

Run from the root after dependency resolution. The CLI smoke test uses a local clone and needs a populated package cache.

```sh
dart analyze packages
dart tools/check_quality.dart
dart run test:test -r expanded tools/test
dart run packages/factory_cli/test/smoke.dart
(cd apps/factory_dashboard && flutter test --no-pub)
```

With Chrome installed, run `flutter test --no-pub --platform chrome test/browser_contracts.dart` in `apps/factory_dashboard`. To test the compiled app with Shelf in three browsers, follow the [release checks](docs/pure-dart-migration.md#compiled-dashboard-checks).

<details>
<summary>Reference comparison and migration inventory</summary>

Run `dart run packages/factory_browser/bin/contracts.dart --flutter` after building the [local web release](docs/pure-dart-migration.md#compiled-dashboard-checks). The checks create a project-scoped viewer and verify which controls remain available after login. A simulated terminal job checks that cancellation works and switching projects clears the output. The browser checks follow a task into the next sprint, compare a downloaded work order with its preview, reject a damaged report and verify the release confirmation. They intercept release requests locally and publish nothing. [Desktop recovery](docs/windows.md#recovery-without-setup) uses disposable profiles.

The [migration guide](docs/pure-dart-migration.md) separates the Flutter release tests from the React comparisons and lists the remaining platform trials. To run a reviewed positive and negative case across multiple runners, see [journey-demo](docs/journey-criteria.md#run-a-reviewed-demonstration).

The deployment checks import two emulated Pi reports and verify that physical acceptance stays open after reloading. They also check the downloaded diagnostics at 390 px and rehearse a [board backup](docs/board-backups.md) while preserving a newer task on the live test board.

The [test index](docs/contracts/test-traceability.md) links 358 Python methods to named Dart tests. Use the [case table](docs/contracts/test-cases.tsv) to find a regression by method or suite. Run `dart test tools/test/test_traceability_test.dart` to check the links and declarations. Create your own execution record with `dart run tools/compare_test_results.dart REPORT_DIRECTORY`. It links each fixture and its assertions to the Dart result and lists all 30 Chromium scenarios on both backends. [Platform checks](docs/platform-acceptance.md) are tracked separately.

A workspace trial showed how a breaking change in `factory_core` affected eight files and how the migration was rolled back with two SDK versions. The monitoring comparison covered scheduled checks, Git remotes and desktop alerts.

Retain Python 3.12 for the reference suite. Use a disposable profile for `sh start.sh --reference` or PowerShell `-Reference`. The [React client](apps/web/README.md) has a separate build. See [browser comparison](apps/web/README.md#dart-browser-checks), [checkout tests](tests/test_quality_checkout.py) and [coverage fixtures](tests/test_evidence.py). The strict inventory deliberately fails while legacy runtime sources remain.

```bash
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m unittest discover -s tests -v
(cd apps/web && npm ci && npm run build)
dart tools/migration_audit.dart --require-dart-only
```

</details>

## Test evidence

Use **Runs** to filter recent runs by project, commit prefix and status. Coverage changes refer to the prior run of the same project even when filtered out. Separate measured results from pending checks in your own notes.

1. Build from a clean checkout into a new directory with `dart run tools/candidate.dart --out ../candidate`.
2. Generate the checklist with `factory release verify ../candidate --template ../acceptance.json`. Record the platform, browser, device and integration results you actually observed.
3. Check evidence with `factory release verify ../candidate --evidence ../acceptance.json --require-ready`. Resolve blockers and obtain a release decision. Verification does not publish artifacts.

## FAQ

**Do I need Docker, Python or n8n?**

The [local web app](#quick-start) builds with Git, Flutter and Dart. With Docker, the [ready-made package](#ready-made-docker-package) needs none of them. Choose [Docker Compose](#docker-compose) for a containerized service you build yourself. Python is only needed for the reference engine. Add [n8n](#n8n-automation) if you want scheduled workflows.

**How do I sign in for the first time?**

[No preparation is needed](#github-sign-in). Open the dashboard and choose **Sign in with GitHub**. The [video](docs/videos/github-login-en.mp4) shows each step. The first person on an empty profile becomes its administrator. Link an existing password account [in the terminal](docs/github-login.md#existing-profiles) first.

**Can I run offline?**

`--offline` skips the GitHub pilot refresh. A first build or rebuild can still download dependencies. For a machine without an SDK, prepare a [portable bundle](infrastructure/portable/README.md) for its OS and architecture on a connected build host.

**Where are my board and accounts?**

The quick start keeps `board.sqlite3` in `$HOME/.softwarefactory-dart-trial`. The [Windows app](#windows-x64) defaults to `%LOCALAPPDATA%\SoftwareFactory-Dart` unless `FACTORY_STATE` overrides it. [Compose](#volumes-and-backups) mounts the `dart-board` volume at `/data`. Stop all writers and back up the entire profile or volume before switching versions.

**Does it cost anything?**

Software Factory is open source and has no fees. n8n on your own computer and the local model cause no API costs. You pay only for services you choose yourself: Anthropic for [agent runs](#agent-runs-with-claude-code) or a plan at [n8n Cloud](#n8n-cloud).

**Do I need an AI account?**

No. Board, checks, search and the n8n checks work without AI. The [issue drafts](#issue-drafts-with-a-local-model) use a model on your own computer. Only [agent runs](#agent-runs-with-claude-code) need an Anthropic API key.

**Does it work for projects without Flutter?**

The project overview, the checks and the agent runs are made for Flutter and Dart. Agent runs for other projects are [not planned](ROADMAP.md) at the moment.

**Can n8n or the AI change my code?**

n8n cannot. An agent run writes to a copy and hands you a new branch. Your open files, the current branch and `main` stay as they are.

**Can I use my n8n Cloud subscription?**

Yes. [Connect it through a tunnel](#n8n-cloud). The templates for self-hosted n8n use an internal address that n8n Cloud cannot reach, so import `factory-cloud.json` instead.

**Can n8n connect to the Windows desktop app?**

The native window uses a private engine connection. Run a separate [web service](#web-and-windows) with its own profile for n8n. In the shared Compose network, use `http://dashboard:8765`. Inside the n8n container, `localhost` points to n8n itself.

## Troubleshooting

[Installation](#installation-problems) · [Startup](#startup-problems) · [Operation](#operating-problems) · [Deutsch](#fehlerhilfe)

### Installation problems

| Symptom | What to do |
| --- | --- |
| `dart` or `flutter` not found | In the terminal you use to launch the app, run `flutter --version` and `dart --version`. Add the Flutter SDK’s `bin` directory to `PATH`, open a new terminal and compare both versions with the [quick start](#quick-start). |
| `Flutter workspace unavailable` | From the repository root, run `flutter pub get --enforce-lockfile` with network access. Check the first package error and confirm that the SDK and committed lockfile match the checkout. Keep the lockfile. |
| Compose cannot find `factory-migration` | [compose.dart.yaml](compose.dart.yaml) only uses a local image. Run `docker image ls factory-migration`. Match the tag to `FACTORY_ARCH` (`amd64` or `arm64`) and repeat the [image build](#docker-compose) on the Docker host. |
| Windows reports a missing DLL | Extract the entire ZIP. Keep the executable, DLLs, `data` and `engine` together. For a missing Visual C++ runtime, follow the [Windows guide](docs/windows.md). |

### Startup problems

For the web app, run this on the server host. Replace `8765` if the launcher printed a different port.

```sh
curl -q --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8765/api/health
```

A response of `{"status":"ok"}` confirms the API is reachable. If the browser stays blank, check the page and bundle next. The native Windows app has no HTTP endpoint.

| Symptom | What to do |
| --- | --- |
| Connection refused or container unhealthy | Check the launch terminal for a build error. For Compose, run `docker compose -f compose.dart.yaml ps` and `docker compose -f compose.dart.yaml logs --tail=50 dashboard`. For the Pi bundle, run `./pi status` on the Pi. |
| `Address already in use` | Check whether the existing service is the one you need. For a separate local trial, add `--ephemeral` to the [quick start](#quick-start) launcher command and use a separate state directory. Open the printed URL. Omit `--port` when using this flag. |
| `Multiple databases found` or an unexpectedly empty board | Stop the launcher. Locate the intended directory containing `board.sqlite3`. Pass that directory to `--state`, which takes precedence over `FACTORY_STATE`. For Compose, verify the project and volume before initializing any accounts. |
| API responds but the page is blank or outdated | Open the exact URL printed at startup and reload. For local source edits, stop the launcher and repeat the same command with `--rebuild`. For access from another machine, check the [SSH tunnel](#raspberry-pi-access). |

### Operating problems

| Symptom | What to do |
| --- | --- |
| Sign-in reports a problem with the GitHub client ID | If you set `FACTORY_GITHUB_CLIENT_ID`, check the value and enable **Device Flow** in your [GitHub App](#github-sign-in), or remove the variable to use the included app. Then restart the server. Versions before rc.15 need your own client ID. |
| This profile already has a local account | [Link the account](docs/github-login.md#existing-profiles) once in the terminal. |
| A repository is missing after sign-in | Open **Projects → GitHub-Sync** and repeat the scan. Check that your account owns the Flutter repository or can write to it in your organization, and that it is not a fork. For private repositories, install the GitHub App and select them. |
| The app asks me to sign in again | [Sessions expire after eight hours](#session-lifetime) and end when the server restarts. Copy unsaved edits before signing in again. |
| A card changed before I could save it | Reopen the card, compare the latest text and reapply only your changes. See [concurrent edits](#concurrent-edits). |
| Language resets | Check browser storage for this exact address and port, or write access to the [Windows preferences file](#language-and-theme). Leave the board database in place. |
| Repository not recognized | Compare the Git remote, checkout root, manifest and project key with [projects.yaml](config/projects.yaml). |
| GitHub or search is empty | Check project permissions, server opt-in and the indexed commit. On a host using the GitHub CLI, run `gh auth status` as the service user. |
| n8n returns HTTP 403 | Check the service address, allowed project and [Header Auth setup](docs/n8n.md). The `X-Factory-Automation` header carries the key. **Projects → Automation** shows rejected calls and creates a new key. |
| n8n succeeds but the result is `blocked` | Open **Projects → Automation**. Compare the stored result’s path, branch and commit with the checkout. Without the [Flutter container](docs/project-overview.md#flutter-checks-in-docker), the image has no Flutter. See [automated Flutter checks](#automated-flutter-checks) for fresh runs. |
| Coverage is blocked | Check `git status --short`, LCOV timestamps and totals. Write reports outside the checkout and [repeat the coverage check](#check-coverage-in-dart). |
| Restore or upgrade fails | Stop the new process. Preserve both copies and test the original version against an isolated backup. Verify accounts, cards and reports before switching back. Avoid `down -v` when [preserving volumes](#volumes-and-backups). |

**Still stuck?** Include the OS, architecture, deployment method, version or commit, first error and health check result in your issue. Remove passwords, tokens, cookies and private paths from logs.

[Back to contents](#table-of-contents) · [Roadmap](ROADMAP.md) · [Contributors](#contributors-) · [Change history](CHANGELOG.md)

---

## Deutsch

**Software Factory** bündelt Aufgaben, Testergebnisse und Reviews für Flutter-Projekte in einem lokalen Dashboard. Vor einer Übergabe kannst du drei Fragen beantworten. Was war vereinbart? Welcher Commit wurde geprüft? Welche Entscheidung steht noch aus?

### Inhaltsverzeichnis

<details open>
<summary><strong>Deutsch · Kapitelübersicht</strong></summary>

1. **Erste Schritte**
   - [Was sie kann](#was-sie-kann)
   - [Was getestet ist](#was-getestet-ist)
   - [Schnellstart](#schnellstart)
   - [Fertiges Docker-Paket](#fertiges-docker-paket)
   - [Mit GitHub anmelden](#anmeldung-mit-github)
   - [Auf eine neue Version aktualisieren](#auf-eine-neue-version-aktualisieren)
   - [Sprache und Design](#sprache-und-design)
   - [Erster Auftrag](#erster-auftrag)
   - [Rechte am Board](#rechte-am-board)

2. **Arbeiten mit dem Dashboard**
   - [Das Dashboard](#das-dashboard)
     - [Wissen und Quellensuche](#wissen-und-quellensuche)
     - [Systemstatus](#systemstatus)
   - [KI in der Software Factory](#ki-in-der-software-factory)
     - [Agentenläufe mit Claude Code](#agentenläufe-mit-claude-code)
   - [Wireframes und UI-Mockups](#wireframes-und-ui-mockups)
   - [Projektwerkzeuge](#projektwerkzeuge)
   - [Board, Berichte und Kampagnen](#board-berichte-und-kampagnen)
     - [Statuswechsel einer Aufgabe](#statuswechsel-einer-aufgabe)

3. **Installation und Betrieb**
   - [Web und Windows im Überblick](#web-und-windows)
   - [Natives Windows x64](#natives-windows-x64)
   - [Docker Compose unter Linux](#docker-compose-unter-linux)
     - [Compose-Netzwerk und Ports](#compose-netzwerk-und-ports)
     - [Volumes und Datensicherung](#volumes-und-datensicherung)
   - [Betrieb und Daten](#betrieb-und-daten)
     - [Sitzungsdauer](#sitzungsdauer)

4. **Prüfungen mit n8n automatisieren**
   - [Was n8n hier macht](#automatisierung-mit-n8n)
     - [Welcher Workflow wofür](#welcher-workflow-wofür)
     - [Was n8n zu sehen bekommt](#was-n8n-zu-sehen-bekommt)
     - [Konto bei n8n Cloud](#n8n-cloud-verbinden)
     - [n8n selbst betreiben](#n8n-selbst-betreiben)
   - [Beispiele für n8n](#beispiele-für-n8n)
     - [Chatnachricht](#chatnachricht)
     - [Morgenmail](#morgenmail)
     - [GitHub-Ereignis](#github-ereignis)
     - [Watchdog](#watchdog-1)
     - [Issue-Entwürfe mit lokalem Modell](#issue-entwürfe-mit-lokalem-modell)
   - [Alle acht Workflows](#workflow-katalog)
     - [Stereotypen für Automatisierungen](#stereotypen-für-automatisierungen)
   - [Anfrage testen und Antwort prüfen](#automatisierung-testen)
     - [Wer n8n antwortet](#wer-n8n-antwortet)
   - [Automatische Flutter-Prüfungen](#automatische-flutter-prüfungen)
   - [Lokaler Posteingang](#lokaler-posteingang)
   - [n8n im Alltag](#n8n-im-alltag)
     - [Wenn ein Workflow scheitert](#wenn-ein-workflow-scheitert)
   - [Zugriff auf den Raspberry Pi](#zugriff-auf-den-raspberry-pi)
     - [Verteilungsdiagramm](#software-auf-dem-pi)

5. **Architektur und UML**
   - [Architektur im Überblick](#architektur)
   - [Alle 14 UML-Diagrammtypen](#uml-diagrammverzeichnis)
     - [Komponenten und Schnittstellen](#schnittstellen-der-clients)
     - [Innerer Aufbau des Dashboards](#innerer-aufbau-des-dashboards)
     - [Klassen und Beziehungen](#klassen-des-boards)
     - [Objekte zur Laufzeit](#ein-laufendes-dashboard)
   - [Gleichzeitige Änderungen](#gleichzeitige-änderungen)

6. **Mit der Dart-CLI arbeiten**
   - [Dart-CLI](#dart-cli)
   - [Projektprofile](#projektprofile)
   - [Prüfplan in Dart erstellen](#prüfplan-in-dart-erstellen)
   - [Implementierung](#implementierung)
     - [Abhängigkeiten der Dart-Pakete](#abhängigkeiten-der-dart-pakete)

7. **Tools verbinden und Änderungen prüfen**
   - [Wissen und Integrationen](#wissen-und-integrationen)
   - [T3 Code einrichten](#t3-code-einrichten)
   - [Warp verbinden](#warp-verbinden)
   - [Vom Issue zum Review](#vom-issue-zum-review)
     - [Entscheidungen im Review](#entscheidungen-im-review)

8. **Tests und Fehleranalyse**
   - [Qualitätsprüfungen](#qualitätsprüfungen)
     - [Parallele SDK-Prüfungen](#parallele-sdk-prüfungen)
     - [Qualität und Reparaturen](#qualität-und-reparaturen)
     - [Testabdeckung mit LCOV prüfen](#testabdeckung-in-dart-prüfen)
   - [Dart Workspace prüfen](#dart-workspace-prüfen)
   - [Testnachweise](#testnachweise)
   - [Häufige Fragen](#häufige-fragen)
   - [Fehlerhilfe](#fehlerhilfe)
     - [Installation](#probleme-bei-der-installation)
     - [Start](#probleme-beim-start)
     - [Betrieb](#probleme-im-betrieb)

9. **Projektverlauf und Mitwirkende**
   - [Roadmap](ROADMAP.md)
   - [Änderungsprotokoll](CHANGELOG.md)
   - [Änderungsprotokoll](CHANGELOG.md)
   - [Mitwirkende](#contributors-)
   - [Lizenz](#license--lizenz)
   - [Herkunft und Beiträge](#project-history-and-attribution--herkunft-und-beiträge)

</details>

![Deutsches Dashboard im dunklen Design mit Projektfiltern, Testverlauf und Sprachschalter](docs/screenshots/dashboard-de-dark.png)

*Flutter-Dashboard mit Beispieldaten. [Dieselben Projekte auf Englisch im hellen Design ansehen](#english).*

**Von der Änderung zur Entscheidung**

```mermaid
flowchart LR
  Dev["Änderung in deinem<br/>Flutter-Projekt"] --> Task["Aufgabe mit Ziel<br/>und Prüfpunkten"]
  Task --> Check["Analyse und Tests<br/>für einen Commit"]
  Check --> Review["Review mit<br/>Nachweisen"]
  Review --> Person{"Deine Entscheidung"}
  Person -->|"freigeben"| Release["Mergen oder veröffentlichen"]
  Person -->|"nacharbeiten"| Task
  N["n8n · optional"] -.->|"meldet offene Punkte"| Review
```

> **Stand der Migration** · Starter, CLI, Dashboard und Compose verwenden standardmäßig Dart. Für Vergleiche und einen möglichen Rückwechsel stehen die Python-Engine und der React-Client weiter zur Verfügung. Prüfe vor einem Upgrade den [Migrationsumfang](docs/pure-dart-migration.md), den [aktuellen Stand](docs/pure-dart-progress.md) und die [offenen Plattformprüfungen](docs/platform-acceptance.md).

## Was sie kann

Die Software Factory läuft auf deinem eigenen Rechner. Sie ist für alle gedacht, die Flutter-Apps oder Pakete bauen, allein oder in einem kleinen Team.

- **Planen** · Karten auf einem Board, mit Unteraufgaben, Abhängigkeiten, Meilensteinen und Sprints. Ein [Arbeitsauftrag](docs/work-orders.md) beschreibt Ziel, Grenzen und Tests einer Änderung.
- **Prüfen** · Flutter-Analyse, Tests und Testabdeckung, immer für einen bestimmten Commit. Ein altes Ergebnis zählt nicht für neuen Code.
- **Entscheiden** · Reviews, [Freigaben](docs/approvals.md) und Releases bleiben bei einem Menschen. Kein Workflow und kein Agent merged von selbst.
- **Suchen** · Kurze Anleitungen und, wenn du es einschaltest, die Quellen deiner Projekte.
- **Automatisieren** · Optionale [n8n-Workflows](#automatisierung-mit-n8n) melden, was wartet. Ein optionaler [KI-Agent](#agentenläufe-mit-claude-code) erledigt einen Arbeitsauftrag in einem abgeschotteten Container.

Für Board, Prüfungen und Suche brauchst du weder n8n noch ein KI-Konto. Der Server nimmt nur Verbindungen vom eigenen Rechner an. Jede Installation steht für sich und ist [nicht als öffentlicher Dienst gedacht](docs/github-login.md#current-limits).

### Was getestet ist

Tests mit Beispieldaten und simulierten Diensten gehören zum Repository. Einen Versuch mit dem echten Dienst ersetzen sie nicht. Stand 30. Dezember 2026:

| Teil | Getestet | Nicht getestet |
| --- | --- | --- |
| Board, Prüfungen und Dashboard | Automatische Tests unter Linux, Browsertests mit der kompilierten App | Deine eigene Projektumgebung |
| Docker | Bau und Start des Images unter Linux auf AMD64 und ARM64 | Ein echter Raspberry Pi |
| Agentenläufe mit eigenem oder Server-Schlüssel | Der ganze Ablauf mit **simulierter** Anthropic-API und simuliertem Claude Code | Die echte Anthropic-API, eine echte Rechnung |
| Eigenes n8n | Die Beispiele mit Beispieldaten, das Speichern importierter Workflows | Dauerbetrieb über Wochen |
| n8n Cloud | Der Cloud-Workflow in einem lokalen n8n über einen HTTPS-Proxy | Ein echtes Konto bei n8n Cloud, Cloudflare Tunnel, Tailscale Funnel |
| Issue-Entwürfe mit lokalem Modell | n8n, Ollama und das Modell mit 24 erfundenen Issues | Echte Issues, der Ollama-Container, andere Modelle |
| Anmeldung mit GitHub | Automatische Tests mit simulierten Antworten von GitHub | Private Repositories und Organisationen mit einer echten Installation der GitHub App |
| Windows-App | Automatisch gebaut und getestet | Abnahme auf einem Windows-Rechner. Für die aktuelle Version gibt es keinen Installer. |

Einzelheiten stehen in den [Release Notes](docs/releases/2.0.0.md) und den [Plattformprüfungen](docs/platform-acceptance.md) (Englisch).

## Schnellstart

Hast du Docker und möchtest die Software Factory nur ausprobieren? Dann nimm das [fertige Paket](#fertiges-docker-paket). Mit den folgenden Schritten baust du sie aus dem Quellcode.

Für Linux und macOS brauchst du ein vertrauenswürdiges Repository sowie Git, Flutter 3.50.4 und Dart 3.14.4 im Suchpfad. Führe die Befehle nach dem Klonen im Stammverzeichnis aus. Beim ersten Einrichten von SDK und Paketen kann ein Internetzugang nötig sein. Für die Anmeldung musst du nichts vorbereiten. Möchtest du eine eigene [GitHub App](#anmeldung-mit-github) verwenden, setze `FACTORY_GITHUB_CLIENT_ID` vor dem letzten Befehl.

```sh
git clone https://github.com/jonasermert/SoftwareFactory.git
cd SoftwareFactory
flutter pub get --enforce-lockfile
dart run packages/factory_cli/bin/factory.dart doctor
sh start.sh --offline --state "$HOME/.softwarefactory-dart-trial"
```

1. Beim ersten Start baut der Starter den nativen Server und die Flutter-Web-App.
2. Öffne [das Dashboard](http://127.0.0.1:8765) und wähle [**Mit GitHub anmelden**](#anmeldung-mit-github). Gib den angezeigten Code bei GitHub ein. Die separate [Statusseite](http://127.0.0.1:8765/status) zeigt den Dienstverlauf der letzten 90 Tage. Mit ← und → wechselst du den Tag, mit Pos1 und Ende springst du zum ersten oder letzten Tag. Tab führt zur Datumsauswahl. Der [Leitfaden zur Statusseite](docs/status.md) erklärt Messlücken und Störungsfilter.
3. Wähle **DE** oder **EN** neben der Sonne oder dem Mond. Die Sprache wechselt sofort, auch bei der Anmeldung und auf der Statusseite. Das Design lässt sich unabhängig davon umschalten.
4. Folge [**Software Factory einrichten**](docs/setup-check.md#setup-guide) auf der Startseite. Die Hilfe führt vom ersten Projekt bis zur ersten Prüfung. Wähle **Projekt verbinden** und dann einen Ordner auf diesem Rechner. Die Factory erkennt deine Flutter-Projekte am Git-Origin. Liegt ein Projekt bisher nur auf GitHub, nutze [**Projekt klonen**](docs/project-overview.md#clone-a-project). Um Prüfungen aus dem Dashboard zu starten, [starte mit `FACTORY_WEB_TOOLS=1` neu](docs/project-overview.md#allow-flutter-checks).

Für denselben Commit verwendet der Starter den vorhandenen Build. Ergänze nach lokalen Änderungen `--rebuild`. Hier überspringt `--offline` die Aktualisierung der Pilotprojekte. Das angegebene Verzeichnis trennt Testdaten vom regulären Betrieb. Prüfe vor dem Start ohne `--state` die Variable `FACTORY_STATE`.

### Fertiges Docker-Paket

Du brauchst Docker mit Compose v2 und ein GitHub-Konto, aber weder Flutter noch Dart. Port 8765 muss frei sein.

1. Öffne die [Releases](https://github.com/jonasermert/SoftwareFactory/releases) und lade das ZIP der neuesten Version herunter. Nimm **arm64** für Macs mit Apple-Chip und ARM64-Linux oder **amd64** für Rechner mit Intel oder AMD. Vergleiche die Prüfsumme mit `SHA256SUMS.txt`.
2. Entpacke es und öffne ein Terminal im Ordner `softwarefactory`.
3. Baue und starte den Dienst:

   ```sh
   docker compose build dashboard
   docker compose up -d --wait
   ```

4. Öffne [das Dashboard](http://127.0.0.1:8765) und [melde dich mit GitHub an](#anmeldung-mit-github).

`docker compose down` beendet die Factory und behält deine Daten. Versionen mit `-rc` im Namen sind Vorabversionen. Einen Windows-Installer für die aktuelle Version gibt es noch nicht. Was bisher nur mit simulierten Diensten getestet ist, steht in den [Release Notes](docs/releases/2.0.0.md) (Englisch).

### Auf eine neue Version aktualisieren

Das gilt für das fertige Paket ab 2.0.0-rc.13.

1. Lege unter **Projekte → Backups** eine [Sicherung des Boards](docs/board-backups.md) an und kopiere sie aus dem Docker-Volume:

   ```sh
   docker compose cp dashboard:/data/backups ./board-backups
   ```

2. Entpacke das neue Paket in einen **neuen** Ordner.
3. Führe dort `docker compose build dashboard` und `docker compose up -d --wait` aus. Das Datenvolume heißt gleich und wird weiterverwendet.
4. Nutzt du den Flutter- oder den Agenten-Container, baue auch diese Images neu. Gib dabei dieselben Compose-Dateien an wie bisher.

Konten, Karten und verbundene Projekte bleiben erhalten. Alle melden sich neu an, denn ein Neustart beendet jede Sitzung. Was sich sonst ändert, steht in den [Release Notes](docs/releases/2.0.0.md).

### Sprache und Design

Beim ersten Start ist das helle Design auf Englisch aktiv. Der Browser speichert beide Einstellungen pro Webadresse in `softwarefactory.appearance.v1`. Die native Windows-App verwendet `%LOCALAPPDATA%\SoftwareFactory-Dart\appearance-v1.txt`. Bei gesperrtem Speicher funktionieren die Schalter für die laufende Sitzung. Eingaben und geöffnete Ansicht bleiben erhalten. Projektnamen, eigene Inhalte, Meldungen externer Dienste, Protokolle und CLI-Befehle bleiben im Original.

## Erster Auftrag

Probiere eine kleine Änderung aus, etwa „Das ausgewählte Projekt nach dem Aktualisieren beibehalten“.

1. Lege unter **Aufgaben** eine Karte mit Ziel, Repository und prüfbarem Ergebnis an. Ergänze je einen Prüfpunkt für das Aktualisieren und den Projektwechsel.
2. Öffne den [Arbeitsauftrag](docs/work-orders.md) der Karte. Trage Issue-Nummer, Umfang, Grenzen und Tests ein. Prüfe den [erzeugten Plan](docs/order-plan.md), bevor du einen Agenten beauftragst. In Docker kann ein [Agent](docs/agent-runs.md) den Auftrag in einem abgeschotteten Container ausführen und einen geprüften Branch zurückgeben.
3. Führe die Prüfungen im Zielprojekt aus. Vergleiche unter **Läufe** Commit, Befehle und Ausgaben mit der Aufgabe. Füge die relevanten Nachweise dem Review hinzu.
4. Beachte bei verbundenen Projekten die [Freigaberegeln](docs/approvals.md). Prüfe vor dem Abschluss den letzten Commit. Lokale Karten funktionieren auch ohne Schreibzugriff auf GitHub.

<details>
<summary>Beispiel für einen Arbeitsauftrag anzeigen</summary>

![Beispiel eines Arbeitsauftrags mit Prüffeldern](docs/screenshots/first-order.webp)

</details>

### Rechte am Board

**Anwendungsfalldiagramm** · Mit Projektzugriff darf ein Developer Karten lesen und bearbeiten. Für das [Archivieren](packages/factory_server/lib/src/tasks.dart) brauchst du die Rolle Operator mit Projektzugriff oder Admin. n8n kann einen Agenten vorschlagen, ohne ihm die Aufgabe zuzuweisen.

![Developer und Admin arbeiten am Board. n8n ruft Vorschläge ab.](docs/diagrams/uml/use-cases-de.svg)

## Das Dashboard

| Bereich | Was du hier tun kannst |
| --- | --- |
| Übersicht | Projekte filtern, aktuelle Läufe öffnen und Fehler im Testverlauf erkennen. |
| Projekte | Den lokalen Projektstand prüfen, Werkzeuge auswählen und Qualitäts- oder Release-Nachweise vergleichen. |
| Aufgaben | Prioritäten, eine Ebene von Unteraufgaben, Abhängigkeiten, Checklisten, Markdown-Kommentare, Meilensteine, Sprints, gespeicherte Ansichten und Archiv verwalten. |
| Agenten | Rollen und Arbeitsschritte der beteiligten Agenten einsehen. |
| Läufe | Prüfungen, Fehler und Reparaturversuche bis zum Commit zurückverfolgen. |
| GitHub | Aktivitäten, Issues und Pull Requests freigeschalteter Projekte prüfen. |
| Analyse | Trends über 14 Tage, 12 Wochen oder 12 Monate in UTC vergleichen. |
| Wissen | Kurze Anleitungen lesen und durchsuchen, auch ohne Projekt. Indizierte Projektinhalte durchsuchen und die Quelle öffnen. |

Die Glocke zeigt aktuelle Ereignisse. Wähle ein Intervall von 5, 15 oder 30 Sekunden und prüfe bis zu 50 aktuelle Einträge. Das [Handbuch](docs/handbook.md) erklärt die Abläufe, die [Projektübersicht](docs/project-overview.md) die Details zum Repository. [Alle Anleitungen](docs/README.md) findest du nach Themen sortiert.

### Wissen und Quellensuche

**Wissen** zeigt immer kurze Anleitungen auf Deutsch und Englisch, zum Beispiel zu Anmeldung, Arbeitsaufträgen, Sicherung und n8n. Dafür brauchst du weder ein Projekt noch eine Einrichtung.

Ein Administrator kann außerdem die Quellen eines Projekts durchsuchbar machen:

1. [Verbinde oder klone](docs/project-overview.md#connect-a-project) das Projekt.
2. Öffne **Wissen**, wähle das Projekt und klicke auf **Quellensuche einschalten**.
3. Suche nach einem Begriff. Jeder Treffer nennt Datei und Zeilen und verlinkt zu GitHub.

![Quellensuche nach payment im Beispielprojekt demobutton mit drei Treffern](docs/screenshots/source-search-de.png)

*Quellensuche mit einem erfundenen Projekt.*

Der Index bleibt auf deinem Rechner und liegt dort unverschlüsselt. Alle mit Zugriff auf das Projekt können dann Ausschnitte aus dem Code lesen. Schlüsseldateien und Dateien mit `secret` oder `credential` im Namen bleiben außen vor. Passwörter in gewöhnlichen Quelldateien werden **nicht** erkannt. [Was gelesen und wo es gespeichert wird](docs/project-overview.md#search-project-sources) (Englisch)

### Systemstatus

Die [Statusseite](http://127.0.0.1:8765/status) ist ohne Anmeldung erreichbar und misst einmal pro Minute.

| Farbe | Ein Tag im Verlauf |
| --- | --- |
| Grün | Alle Prüfungen waren erfolgreich. |
| Gelb | Einige Prüfungen sind fehlgeschlagen. |
| Rot | Alle Prüfungen sind fehlgeschlagen. |
| Grau | Es wurde nichts gemessen. Das ist kein Erfolg. |

Ist die Factory selbst aus, kann sie das nicht aufzeichnen. Diesen Fall deckt der [Watchdog](#watchdog-1) in n8n von außen ab, wenn n8n auf einem anderen Rechner läuft.

### Wireframes und UI-Mockups

Jede Zeile zeigt links den vereinfachten Aufbau und rechts die [Flutter-Widgets](apps/factory_dashboard/test/appearance_test.dart) mit Beispieldaten bei 1440 × 940 Pixeln. Ein Klick öffnet das Bild in voller Größe. [Zur englischen Ansicht im hellen Design](#wireframes-and-ui-mockups).

| Wireframe | UI-Mockup · Deutsch · Dunkel |
| --- | --- |
| [![Projektfilter und drei Aufgabenspalten](docs/wireframes/board-de.svg)](docs/wireframes/board-de.svg) | [![Sechs Karten in den Spalten Offen, In Arbeit und Erledigt](docs/wireframes/board-de-dark-1440.png)](docs/wireframes/board-de-dark-1440.png) |
| [![Suche, Ergebnisfilter und Mindestabdeckung](docs/wireframes/runs-de.svg)](docs/wireframes/runs-de.svg) | [![Zwei fehlgeschlagene Läufe, darunter demobutton mit 73 % Abdeckung](docs/wireframes/runs-de-dark-1440.png)](docs/wireframes/runs-de-dark-1440.png) |
| [![Zeitraumwahl, vier Kennzahlen und Tagesergebnisse](docs/wireframes/analysis-de.svg)](docs/wireframes/analysis-de.svg) | [![14 Tage mit 120 Prüfläufen und Export als CSV oder JSON](docs/wireframes/analysis-de-dark-1440.png)](docs/wireframes/analysis-de-dark-1440.png) |

1. **Aufgaben** · Öffne eine Karte, um den Arbeitsauftrag zu prüfen. Die drei Spalten zeigen den Fortschritt. Kartentitel bleiben in der Sprache, in der sie eingegeben wurden.
2. **Läufe → Fehler** · Der Filter zeigt zwei von 18 Läufen. Bei `demobutton` liegen 73 % Testabdeckung unter dem Ziel von 80 %.
3. **Analyse → Tage** · Ein separater Beispieldatensatz zeigt 110 bestandene und zehn fehlgeschlagene Prüfungen in 14 Tagen. Wechsle im Diagramm von Ergebnissen zur Dauer oder exportiere die Werte.

<details>
<summary><strong>Schmale Ansicht · 390 × 844</strong></summary>

Bei dieser Breite wandert die Hauptnavigation an den unteren Rand. Mit **Board öffnen** gelangst du von der Übersicht zu den Aufgabenfiltern.

| Übersicht | Aufgaben |
| --- | --- |
| [![Projektübersicht mit unterer Navigation](docs/wireframes/de-dark-390.png)](docs/wireframes/de-dark-390.png) | [![Aufgabenfilter auf einem schmalen Bildschirm](docs/wireframes/board-de-dark-390.png)](docs/wireframes/board-de-dark-390.png) |

</details>

### Projektwerkzeuge

| Ziel | Anleitungen |
| --- | --- |
| Fehler untersuchen | [Qualität](docs/quality-dashboard.md) · [Diagnose](docs/diagnostics.md) · [Monitoring](docs/monitoring.md) |
| Risiken einschätzen | [Abhängigkeiten](docs/dependency-manager.md) · [Sicherheit](docs/security-center.md) · [Release-Entscheidung](docs/release-manager.md) |
| Ergebnisse vergleichen | [Benchmarks](docs/benchmark-center.md) · [Factory Bench](docs/factory-bench.md) · [Repair Bench](docs/repair-bench.md) |
| Flutter-Projekt anlegen | [Lokales SDK](docs/local-flutter.md) · [Flutter-Projekte](docs/flutter-projects.md) · [Starter-Build](docs/starter-build.md) · [Notiz-App](docs/notes-starter.md) |

### Board, Berichte und Kampagnen

- Öffne eine [Karte](docs/previews/board.png) über ihren Titel. Verschiebe sie per Drag-and-drop oder nutze auf schmalen Bildschirmen die Statusauswahl. Die Zuweisung eines Agenten dient der Planung. Den Auftrag startest du separat. Gegen parallele Änderungen hilft `factory tasks show ID`. Übergib die aktuelle Revision an `factory tasks edit ID --state doing --revision N`.
- Vergleiche die [Analyse](docs/previews/analytics.png) mit `factory analytics --unit week --format csv`. Nutzungsdateien unter `runs/usage` müssen in Berichtsname, Projekt und Commit übereinstimmen. Fehlende Messwerte für Dauer oder Kosten bleiben unbekannt.
- Prüfe bei einem projektübergreifenden [Pilotlauf](docs/previews/pilots.png) zunächst die [Kampagnendefinition](campaigns/regression-pilot.yaml). Führe dann `factory campaign refresh PATH` mit demselben Profil aus. Du brauchst Zugriff auf jedes beteiligte Projekt. Prüfe vor einer Entscheidung den aktuellen Commit.

#### Statuswechsel einer Aufgabe

**Zustandsdiagramm** · Eine Karte kann direkt von `todo` nach `done` wechseln. [TaskBoard](packages/factory_server/lib/src/tasks.dart) berechnet die Abhängigkeiten vor dem Speichern neu. Eine blockierte Karte darf zurück nach `todo`. Die Bedingung `[frei]` bedeutet, dass kein Vorgänger die Karte blockiert.

```mermaid
stateDiagram-v2
  [*] --> todo
  todo --> doing : [frei]
  todo --> done : [frei]
  doing --> done : [frei]
  done --> doing : [frei]
  doing --> todo
  done --> todo
```

## KI in der Software Factory

KI ist freiwillig und kommt an zwei getrennten Stellen vor. Keine davon merged, veröffentlicht oder ändert das Board von selbst.

> **Neuer als 2.0.0** · Der eigene Anthropic-Schlüssel im Profil und die Issue-Entwürfe fehlen im Paket 2.0.0. Bis zum nächsten Release brauchst du dafür das geklonte Repository auf dem Stand von `main`. Agentenläufe mit einem Schlüssel in `.env` gibt es schon in 2.0.0.

| | Agentenläufe | Issue-Entwürfe |
| --- | --- | --- |
| Zweck | Erledigt einen fertigen Arbeitsauftrag und liefert einen Branch | Ordnet neue GitHub-Issues ein und entwirft Ziel und Prüfungen |
| Modell | Claude Code mit `claude-opus-5-6` | Ein lokales Modell in Ollama, zum Beispiel `qwen3:4b-instruct` |
| Läuft in | Docker-Containern neben dem Dashboard | Deinem eigenen n8n |
| Kosten | Anthropic rechnet mit dem Inhaber des API-Schlüssels ab | Keine API-Kosten |
| Deine Daten | Was der Agent von der Projektkopie liest, geht an Anthropic | Issue-Texte gehen an dein Modell und deinen Chat |
| Du entscheidest über | Branch, Pull-Request-Entwurf und Merge | Was zur Karte wird |
| Getestet | Nur mit simulierter API | Mit 24 erfundenen Issues |
| Hier geht es los | [Agentenläufe](#agentenläufe-mit-claude-code) | [Issue-Entwürfe](#issue-entwürfe-mit-lokalem-modell) |

### Agentenläufe mit Claude Code

Ein Administrator übergibt einen gespeicherten [Arbeitsauftrag](docs/work-orders.md) an Claude Code. Der Agent arbeitet an einer Kopie deines Projekts. Danach führt ein zweiter Container Analyse und Tests aus. Schlagen sie fehl, hat der Agent insgesamt bis zu drei Versuche.

```mermaid
flowchart LR
  O["Arbeitsauftrag<br/>und Kostenlimit"] --> A["Agenten-Container<br/>schreibt die Änderung"]
  A --> C["Prüf-Container<br/>Analyse und Tests"]
  C -->|"fehlgeschlagen, bis zu 3 Versuche"| A
  C -->|"bestanden"| B["Lokaler Branch"]
  B -->|"dein Klick"| P["Pull-Request-Entwurf"]
  P --> M["Du prüfst und mergst"]
```

1. Baue und starte die zusätzlichen Container. Im geklonten Repository nimmst du `compose.dart.yaml` statt `compose.yaml`.

   ```sh
   docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml build flutter
   docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml build
   docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml up -d --wait
   ```

2. Verbinde einen Schlüssel. Jeder Administrator kann unter **Mein Konto → Profil → Anthropic-API** seinen eigenen hinterlegen. Der Betreiber kann außerdem in `.env` einen `ANTHROPIC_API_KEY` für den ganzen Server setzen. Beides ist freiwillig, aber ein Lauf braucht einen der beiden.
3. Öffne die Karte, exportiere eine Version des Arbeitsauftrags, gib ein Kostenlimit zwischen 0,50 und 100 US-Dollar ein und klicke auf **Agent starten**.
4. Lies die Ausgabe und den Branch, bevor du ihn verwendest.

- **Kosten** · Vor dem Start siehst du, wessen Schlüssel zahlt. Ein Lauf wechselt nie zum anderen Schlüssel. Er endet, bevor die nächste Antwort das Limit überschreiten könnte. Maßgeblich ist die Rechnung von Anthropic.
- **Schlüssel** · Ein persönlicher Schlüssel wird verschlüsselt gespeichert und nie wieder angezeigt. Wer den Server oder Docker kontrolliert, könnte ihn trotzdem lesen. Verbinde ihn nur auf einem Server, dem du vertraust.
- **Grenzen** · Der Agent sieht weder das Board noch den API-Schlüssel noch andere Projekte. Er erreicht nur Anthropic und `pub.dev`. Zur Kopie gehört alles, was Git verfolgt. Committe deshalb keine Geheimnisse.
- **Pull-Request-Entwürfe** · Die mitgelieferte GitHub App darf nur lesen. Für diesen Schritt brauchst du [eine eigene App](docs/github-login.md#provide-the-github-app-once) mit Schreibzugriff.

Der Ablauf ist nur mit simulierter Anthropic-API getestet. Beginne mit einem kleinen Limit. [Einrichtung, Grenzen und Fehlermeldungen](docs/agent-runs.md) (Englisch)

## Web und Windows

| Variante | Wofür sie sich eignet | Einstieg |
| --- | --- | --- |
| Flutter Web | Lokaler Betrieb im Browser | [Schnellstart](#schnellstart) · [Client](apps/factory_dashboard/README.md) |
| Portables Paket | Vorgebauter Server mit Webdateien für eine passende Plattform | [Bau und Übertragung](infrastructure/portable/README.md) |
| Windows x64 | Natives Fenster mit eigenem Hintergrundprozess | [Windows-Builds](docs/windows.md#local-dart-builds) |
| Docker Compose | Isolierter Dienst mit eigenem Datenvolume | [Dart Compose](infrastructure/README.md#dart-compose) · [ZIP-Übertragung](infrastructure/README.md#dart-compose-zip) |

Erstelle das lokale Paket und prüfe es vor der Übertragung auf einen anderen Rechner.

```sh
sh start.sh --rebuild --build-only
dart tools/check_portable.dart
```

### Natives Windows x64

Installiere Visual Studio mit „Desktopentwicklung mit C++“, das Windows SDK und Flutter. Der erste PowerShell-Befehl testet das Fenster und erstellt ein portables ZIP. Der zweite benötigt Inno Setup 6 und erzeugt Installer und Prüfsummen unter `.factory/dart-windows`.

```powershell
./scripts/build-windows.ps1 -TestWindow
./scripts/package-windows.ps1
```

### Docker Compose unter Linux

Docker verpackt die Flutter-Weboberfläche und den Dart-Server in **ein Image**. Compose startet daraus den Dienst `dashboard`. Der Browser lädt die Oberfläche und ruft die API über denselben Port auf.

```mermaid
flowchart TD
  Source["Geprüfter Git-Stand"] --> Web["Flutter Web · Release"]
  Source --> Server["Dart-Server · amd64 oder arm64"]
  Web --> Build["Docker Buildx · Dockerfile.dart"]
  Server --> Build
  Build --> Image["Lokales Image · factory-migration"]
  Image --> Start["Compose startet dashboard"]
  Start --> Health{"Server bereit?"}
  Health -->|"Ja"| Open["Dashboard öffnen"]
  Health -->|"Nein"| Logs["Container-Logs prüfen"]
```

Der Befehl `container` im [Build-Skript](tools/dart_distribution.dart) bereitet den Server vor und baut das [Docker-Image](infrastructure/Dockerfile.dart). [compose.dart.yaml](compose.dart.yaml) verwendet dieses lokale Image. Bleibe für alle Schritte beim selben Git-Stand.

Starte mit einem sauberen Git-Arbeitsverzeichnis, Docker Compose v2 und Buildx. Port 8765 muss frei sein. Verwende auf ARM64 den Wert `arm64`. Öffne danach das Dashboard und [melde dich mit GitHub an](#anmeldung-mit-github). Für eine eigene GitHub App ergänzt du den Befehl `up` um die [Zusatzdatei mit der Client-ID](docs/github-login.md#docker-compose).

```sh
export FACTORY_ARCH=amd64
flutter pub get --enforce-lockfile
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --release --no-pub --no-web-resources-cdn)
dart run tools/dart_distribution.dart container "$FACTORY_ARCH"
docker compose -f compose.dart.yaml config --quiet
docker compose -f compose.dart.yaml up -d --wait
docker compose -f compose.dart.yaml ps
```

Wenn der Dienst nicht bereit wird, prüfe die letzten Meldungen mit `docker compose -f compose.dart.yaml logs --tail=50 dashboard`.

Das Image enthält Git, aber kein Flutter. Möchtest du `flutter analyze` und `flutter test` für Projekte ausführen, denen du vertraust, [ergänze den Flutter-Container](docs/project-overview.md#flutter-checks-in-docker) (Englisch). Er sieht deine Projekte, aber weder Board noch Schlüssel oder Anmeldungen.

**Weitere Wege zum Image**

- **Paket herunterladen** · Das [fertige Paket](#fertiges-docker-paket) enthält den kompilierten Server und die Web-App. Du brauchst dafür kein Flutter.
- **Lokal mit Compose bauen** · Ersetze `container` durch `prepare-container` und führe `docker compose build dashboard` aus. Die [Standarddatei](compose.yaml) und die [Variante unter infrastructure](infrastructure/compose.yaml) enthalten den Build-Schritt.
- **ZIP für einen anderen Linux-Rechner** · Nach `prepare-container` erstellt `dart run tools/docker_bundle.dart "$FACTORY_ARCH"` das [Übertragungspaket](infrastructure/README.md#dart-compose-zip). Docker baut das Image auf dem Zielrechner.
- **Veröffentlichtes Image** · Verwende [compose.ghcr.yaml](compose.ghcr.yaml) mit einem [geprüften Dart-Tag](infrastructure/README.md#github-container-registry) oder mit der Vorgabe `latest`. `latest` enthält noch 2.0.0-rc.15. Für 2.0.0 nimm das fertige Paket. Starte es im geklonten Repository mit `docker compose -f compose.ghcr.yaml up -d --wait`. Das Image läuft auf AMD64 und ARM64. Du musst nichts bauen und dich nicht bei der GitHub-Registry anmelden. Diese Variante bindet keinen lokalen Berichtsordner ein.

### Compose-Netzwerk und Ports

Für das Dashboard allein genügt Port `8765`. Die [n8n-Erweiterung](compose.n8n.yaml) ergänzt mit dem Profil `automation` den Editor auf Port `5678`. Beide Ports sind auf dem Docker-Rechner nur lokal erreichbar.

```mermaid
flowchart TD
  subgraph Host["Docker-Rechner · lokale Ports"]
    Web["Browser · 127.0.0.1:8765"]
    Editor["Browser · 127.0.0.1:5678"]
  end
  subgraph Net["Gemeinsames Compose-Netzwerk"]
    N["n8n · optional"]
    D["dashboard · Shelf und Flutter Web"]
    N -->|"HTTP an dashboard:8765"| D
  end
  Web -->|"Port 8765"| D
  Editor -->|"Port 5678"| N
```

**Welche Adresse gehört wohin?** Im Browser auf dem Docker-Rechner prüfst du [die lokale Health-Route](http://127.0.0.1:8765/api/health). Im HTTP-Request-Knoten von n8n verwendest du `http://dashboard:8765/api/health`. Dort verweist `localhost` auf den n8n-Container selbst. Für den Zugriff von einem anderen Rechner nutze den [SSH-Tunnel](#zugriff-auf-den-raspberry-pi).

### Volumes und Datensicherung

Das Diagramm zeigt die lokale Kombination aus `compose.dart.yaml` und `compose.n8n.yaml`. Die Pfeile unterscheiden beschreibbare Docker-Volumes von Ordnern, die Container nur lesen dürfen.

```mermaid
flowchart TD
  R["Host · .factory/runs"] -->|"nur lesen · /reports"| D["dashboard"]
  W["Host · infrastructure/n8n/workflows"] -->|"nur lesen · /workflows"| N["n8n"]
  D <-->|"/data"| Board[("dart-board · Board und Konten")]
  D <-->|"/projects"| Projects[("projects · geklonte Flutter-Projekte")]
  N <-->|"/home/node/.n8n"| State[("n8n_data · Workflows und Zugangsdaten")]
```

- **Stoppen** · `docker compose -f compose.dart.yaml down` behält das Board. Läuft auch n8n, verwende `docker compose -f compose.dart.yaml -f compose.n8n.yaml --profile automation down`. Lasse `-v` weg, damit die verwalteten Volumes erhalten bleiben.
- **Projekte** · Das Image enthält Git. [Klone oder verbinde Projekte](docs/project-overview.md#projects-in-docker) im Dashboard. Für Flutter-Prüfungen brauchst du zusätzlich den [Flutter-Container](docs/project-overview.md#flutter-checks-in-docker).
- **Sichern** · Sichere `dart-board` und `n8n_data` und verwahre `N8N_ENCRYPTION_KEY` separat. Änderungen im n8n-Editor liegen im n8n-Volume. Die JSON-Vorlagen im Repository bleiben unverändert. Mehr dazu unter [n8n im Alltag](#n8n-im-alltag).
- **Raspberry Pi** · Das [Pi-Paket](infrastructure/pi/compose.yaml) verwendet externe Volumes und `./reports`. Folge vor einem Wechsel der [Anleitung zur Sicherung und Übernahme](infrastructure/pi/README.md). Für ein älteres Python-Board brauchst du die [Referenzkonfiguration](compose.reference.yaml) mit dem ursprünglichen Projektnamen.

[Zurück zum Inhaltsverzeichnis](#inhaltsverzeichnis) · [n8n einrichten](#automatisierung-mit-n8n) · [Docker-Betrieb und Rückkehr](infrastructure/README.md)

## Automatisierung mit n8n

[n8n](https://n8n.io/) ist ein eigenes Werkzeug, das Schritte nach Zeitplan oder nach einem Ereignis startet. Die Software Factory braucht es nicht. Mit n8n musst du aber nicht mehr das Dashboard öffnen, um zu erfahren, dass etwas wartet.

n8n kümmert sich um Zeitplan und Nachrichten. Die Software Factory prüft und bewertet das Ergebnis. n8n kann nur fest vorgegebene Prüfungen starten. Es kann keinen Befehl, keinen Pfad und kein anderes Projekt wählen und weder freigeben noch mergen oder veröffentlichen.

| Dein n8n | Gut für | Du brauchst | Hier geht es los |
| --- | --- | --- | --- |
| Eigener Rechner oder Server mit Docker | Ausprobieren, lokales KI-Modell, keine öffentliche Adresse | Docker mit Compose v2 | [n8n selbst betreiben](#n8n-selbst-betreiben) |
| Raspberry Pi | Dauerbetrieb | Einen Pi mit 64-Bit-System, SSH | [Anleitung für ARM64](infrastructure/pi/README.md) |
| Konto bei n8n.io | Kein eigener Server für n8n | Einen Tarif bei n8n und einen Tunnel zu deinem Rechner | [n8n Cloud verbinden](#n8n-cloud-verbinden) |

n8n Cloud ist nicht mit einem echten Konto getestet und das Pi-Paket nicht auf einem echten Pi. Du kennst n8n noch nicht? Dann betreibe es selbst und importiere zuerst [factory-health.json](infrastructure/n8n/workflows/factory-health.json). Der Workflow braucht keinen Schlüssel und zeigt sofort, ob die Verbindung steht.

### Welcher Workflow wofür

Das Repository enthält 14 Workflows in drei Ordnern. Alle sind nach dem Import inaktiv und enthalten keine Schlüssel.

| Ordner | Inhalt | Nimm ihn, wenn |
| --- | --- | --- |
| [examples](infrastructure/n8n/examples) | Fünf [fertige Beispiele](#beispiele-für-n8n) für Chat, Mail, GitHub-Ereignisse, Ausfälle und Issue-Entwürfe | du eine Nachricht oder einen Entwurf möchtest |
| [workflows](infrastructure/n8n/workflows) | Acht [einzelne Prüfungen](#workflow-katalog), je eine pro Datei, für die interne Compose-Adresse | dir die Ergebnisse im Dashboard reichen oder du darauf eigene Workflows aufbaust |
| [cloud](infrastructure/n8n/cloud) | Ein [gebündelter Workflow](#n8n-cloud-verbinden) für n8n Cloud | dein Tarif jeden Lauf zählt |

Lass nicht mehrere Workflows dieselbe Prüfung abfragen. Nur wer zuerst fragt, bekommt ein Ergebnis als neu gemeldet. [Warum das wichtig ist](#beispiele-kombinieren)

### Was n8n zu sehen bekommt

| Workflow | Läuft durch n8n | Verlässt deinen Rechner |
| --- | --- | --- |
| Prüfungen der Software Factory | Name der Prüfung, Status, Anzahl, Zeit und ob sich etwas geändert hat | Bei eigenem n8n nichts, solange du keine Nachricht ergänzt |
| Chatnachricht, Mail, Watchdog, GitHub-Ereignis | Dasselbe, dazu die Adresse deines Chats oder Mailservers | Die kurze Nachricht an deinen Chat oder dein Postfach |
| Issue-Entwürfe | Titel und Text der GitHub-Issues, der Entwurf | Der Entwurf an deinen Chat. Das Modell läuft lokal. |

Aufgabentitel, Code und GitHub-Tokens bleiben in der Software Factory. Die Adresse deines Chats steht lesbar im Workflow. Gib deshalb nur Menschen Zugang zum n8n-Editor, denen du vertraust.

- Jedes Projekt hat einen eigenen Schlüssel. Die Software Factory speichert davon nur den SHA-256-Wert.
- Der Schlüssel gilt für die Prüfungen dieses einen Projekts, nicht für die Anmeldung.
- **Projekte → Automatisierung** zeigt den letzten Aufruf und abgelehnte Aufrufe. **Schlüssel ersetzen** und **n8n trennen** wirken sofort.

### n8n Cloud verbinden

Für n8n brauchst du keinen eigenen Server. Software Factory läuft weiter auf deinem Rechner. Ein Tunnel gibt n8n eine öffentliche HTTPS-Adresse. Darüber ist nur die Automatisierung erreichbar, nie dein Dashboard.

```mermaid
flowchart LR
  C["n8n Cloud"] -->|"HTTPS + Schlüssel"| T["Tunnel"] --> F["Software Factory<br/>auf deinem Rechner"]
  F -->|"Status und Anzahl"| C
```

1. **Schlüssel erstellen** · Öffne als Administrator **Projekte → Automatisierung**, wähle dein Projekt und klicke auf **Schlüssel erstellen**. Kopiere ihn sofort, denn er wird nur einmal angezeigt. Jedes Projekt hat einen eigenen Schlüssel.
2. **Tunnel öffnen** · Leite [Cloudflare Tunnel oder Tailscale Funnel](docs/n8n-cloud.md#2-open-the-tunnel) auf Port `8765`.
3. **Adresse eintragen** · Speichere den Namen deines Tunnels auf derselben Seite und klicke auf **Adresse prüfen**.
4. **Workflow importieren** · Lade [factory-cloud.json](infrastructure/n8n/cloud/factory-cloud.json) in n8n Cloud. Trage deine Adresse in **Your settings** ein und hinterlege den Schlüssel als **Header Auth** mit dem Namen `X-Factory-Automation`.
5. **Testen und veröffentlichen** · Starte den Workflow einmal von Hand und veröffentliche ihn dann. Ersetze den letzten Schritt durch Slack, E-Mail oder einen anderen n8n-Knoten, wenn du Nachrichten bekommen möchtest.

Ein einziger Workflow prüft stündlich Issues, Pull Requests, Agentenvorschläge und Benachrichtigungen. Das sind höchstens 744 Läufe im Monat. Der Starter-Tarif von n8n enthielt am 25. Dezember 2026 2.500 Läufe ([aktuelle Tarife](https://n8n.io/pricing/)). Dein Rechner und der Tunnel müssen laufen, wenn n8n anfragt. Aufgabentitel, Code und GitHub-Tokens gehen nicht an n8n.

![Workflow für n8n Cloud mit Einstellungen, Prüfungen, Filter und Fehlerweg](docs/screenshots/n8n-cloud-workflow.png)

*`factory-cloud.json` nach dem Import. Nachrichten einrichten: [Beispiele für n8n](#beispiele-für-n8n).*

[Ausführliche Anleitung mit Docker, Grenzen und Fehlerhilfe](docs/n8n-cloud.md) (Englisch)

### n8n selbst betreiben

**Für den Raspberry Pi** gibt es eine [Anleitung für ARM64](infrastructure/pi/README.md) mit SSH-Zugang, Datenübernahme und Wiederherstellung. Das [Pi-Paket](docs/n8n.md#build-the-raspberry-pi-package) enthält die Weboberfläche und einen nativen Dart-Starter. Nutze `./pi start` für eine Neuinstallation oder `./pi adopt` nach dem Stoppen und Sichern des alten Stacks. Bei einem neuen n8n-Profil verbindet der Starter alle acht Vorlagen und testet den authentifizierten Zugriff. Der folgende manuelle Import entfällt dann.

Die [acht optionalen Workflow-Vorlagen](infrastructure/n8n/workflows) sind zunächst inaktiv. Beginne mit der Erreichbarkeitsprüfung. Die übrigen sieben decken Agenten, Abhängigkeiten, Issues, Benachrichtigungen, Pull Requests, Qualität und Release-Prüfungen ab. Die Windows-App öffnet keinen HTTP-Port. Für Zeitpläne brauchst du einen eigenen Webdienst mit separatem Profil.

1. Schließe die Docker-Einrichtung ab. Setze `N8N_IMAGE` auf einen geprüften Image-Tag oder Digest. Bewahre einen dauerhaft gültigen Zufallswert für `N8N_ENCRYPTION_KEY` in deiner Geheimnisverwaltung auf.
2. Führe diese Befehle im selben Projektverzeichnis aus.

```sh
docker compose -f compose.dart.yaml -f compose.n8n.yaml --profile automation config --quiet
docker compose -f compose.dart.yaml -f compose.n8n.yaml --profile automation up -d --wait
```

3. Lege unter [localhost:5678](http://localhost:5678) das Besitzerkonto an. Importiere [factory-health.json](infrastructure/n8n/workflows/factory-health.json). Starte **Manual Trigger**. Erwartet werden HTTP 200 und `{"status":"ok"}`.
4. Öffne **Projekte → Automatisierung**, wähle das Projekt und klicke auf **Schlüssel erstellen**. Kopiere ihn sofort, denn er wird nur einmal angezeigt. Speichere den Schlüssel in n8n unter **Header Auth** als `X-Factory-Automation`. Jedes Projekt hat einen eigenen Schlüssel. [Schlüssel verwalten](docs/n8n.md#connect-a-project) (Englisch)
5. Teste einen projektbezogenen Workflow manuell. Prüfe **Projekte → Automatisierung**, bevor du einen Zeitplan aktivierst. Ohne den [Flutter-Container](docs/project-overview.md#flutter-checks-in-docker) enthält das Image kein Flutter. Untersuche Meldungen mit `blocked`. Workflows können weder Freigaben erteilen noch PRs mergen oder Releases veröffentlichen.

<details>
<summary>Beispiele aus Dashboard und n8n anzeigen</summary>

![Automatisierung mit Prüfergebnissen zum Projekt](docs/screenshots/automation-dashboard.png)

![Manueller Workflow-Lauf in n8n](docs/screenshots/n8n-execution.png)

[Einrichtung, Sicherheit und Grenzen](docs/n8n.md)

</details>

### Beispiele für n8n

Fünf Workflows zum Importieren und Anpassen. Die ersten vier laufen mit n8n Cloud und mit einem eigenen n8n. Die Issue-Entwürfe brauchen ein eigenes n8n. Alle sind zunächst inaktiv und enthalten keine Schlüssel.

| Ich möchte … | Importieren | Start | Läufe in 31 Tagen |
| --- | --- | --- | --- |
| eine Chatnachricht zu neuen Issues, Pull Requests oder Aufgaben | [chat-message.json](infrastructure/n8n/examples/chat-message.json) | stündlich | 744 |
| vor der Arbeit eine Zusammenfassung lesen | [morning-mail.json](infrastructure/n8n/examples/morning-mail.json) | werktags um 07:50 Uhr | etwa 23 |
| sofort reagieren, wenn auf GitHub etwas passiert | [github-event.json](infrastructure/n8n/examples/github-event.json) | bei jedem Ereignis | einer pro Ereignis |
| wissen, wenn mein Rechner oder Tunnel ausfällt | [watchdog.json](infrastructure/n8n/examples/watchdog.json) | stündlich | 744 |
| neue Issues von einem lokalen KI-Modell einordnen und die Arbeit entwerfen lassen | [issue-drafts.json](infrastructure/n8n/examples/issue-drafts.json) | stündlich | 744 |

```mermaid
flowchart LR
  subgraph Start["Auslöser"]
    Time["Zeitplan"]
    Event["GitHub Actions"]
  end
  subgraph N["n8n"]
    Ask["Software Factory fragen"] --> New{"Neu und nicht ok?"}
  end
  Time --> Ask
  Event -->|"Webhook + Schlüssel"| Ask
  Ask <-->|"Name, Status, Anzahl"| F["Software Factory"]
  New -->|"ja"| Out["Chat · E-Mail · beliebiger n8n-Knoten"]
  New -->|"nein"| Quiet["Keine Nachricht"]
  Out --> You["Du entscheidest im Dashboard"]
```

**Die ersten vier richtest du gleich ein**

1. Importiere die Datei und öffne **Your settings**. Trage deine Adresse ein: den Tunnel bei [n8n Cloud](#n8n-cloud-verbinden), `http://dashboard:8765` bei [n8n im selben Compose-Netz](#n8n-selbst-betreiben).
2. Öffne **Ask Software Factory** und wähle deine **Header Auth**-Zugangsdaten mit dem Namen `X-Factory-Automation`. Der Watchdog braucht keinen Schlüssel.
3. Starte den Workflow von Hand, prüfe das Ergebnis und veröffentliche ihn.

| Your settings | Header Auth |
| --- | --- |
| ![Felder für Adresse, Chat-Webhook und Liste der Prüfungen](docs/screenshots/n8n-your-settings.png) | ![HTTP-Request-Knoten mit Header Auth und den Zugangsdaten für Software Factory](docs/screenshots/n8n-header-auth.png) |

#### Chatnachricht

![Ausgeführter Workflow: drei Prüfungen, ein neues Ergebnis, eine Chatnachricht](docs/screenshots/n8n-chat-message.png)

Lege in Slack oder Mattermost einen eingehenden Webhook an und trage ihn als `chatWebhook` ein. Behandle diese Adresse wie ein Passwort, denn wer sie kennt, kann dort schreiben. **Send chat message** baut den Text mit diesem Ausdruck:

```js
{{ JSON.stringify({ text: 'Software Factory · ' + $json.job + ': ' + $json.status + ' (' + $json.count + ')' }) }}
```

Beispielnachrichten:

```text
Software Factory · issues: review (3)
Software Factory · pulls: review (2)
```

Discord erwartet `content` statt `text`. Für Telegram, Teams und andere Dienste ersetzt du den letzten Knoten durch den passenden n8n-Knoten.

#### Morgenmail

![Ausgeführter Workflow: Aus vier Prüfungen wird eine E-Mail](docs/screenshots/n8n-morning-mail.png)

Trage `sender` und `recipient` ein und wähle in **Send mail** deine SMTP-Zugangsdaten. So sieht das Ergebnis mit Beispieldaten aus. Den Text kannst du im Knoten **Write summary** ins Deutsche übertragen:

![E-Mail mit vier Prüfungen, ihrem Status und der Anzahl offener Punkte](docs/screenshots/n8n-mail-result.png)

Welche Prüfungen in der Mail stehen, legst du in der Liste `jobs` fest. `quality` bleibt `blocked`, bis ein [Checkout verknüpft](docs/n8n.md#github-and-flutter-on-a-trusted-host) ist.

```json
["issues", "pulls", "agents", "quality", "dependencies", "release"]
```

#### GitHub-Ereignis

![Ausgeführter Workflow: Ein GitHub-Ereignis startet die passende Prüfung](docs/screenshots/n8n-github-event.png)

So wartest du nicht auf den nächsten Zeitplan. Ein kleiner GitHub-Actions-Workflow ruft n8n auf, und n8n fragt Software Factory.

```mermaid
sequenceDiagram
  participant G as GitHub Actions
  participant N as n8n
  participant F as Software Factory
  participant C as Chat
  G->>N: POST Webhook, event = issues
  N->>N: X-Trigger-Key prüfen
  N->>F: POST /api/n8n/issues + Schlüssel
  F-->>N: review, Anzahl 3, neu
  N->>C: issues: review (3)
```

1. Lege in **GitHub calls** eigene **Header Auth**-Zugangsdaten mit dem Namen `X-Trigger-Key` und einem neuen Zufallswert an. Verwende nicht den Schlüssel der Software Factory.
2. Veröffentliche den Workflow und kopiere seine **Production URL**.
3. Speichere in deinem GitHub-Repository die URL als Secret `N8N_FACTORY_WEBHOOK` und den Wert als `N8N_FACTORY_TRIGGER_KEY`.
4. Lege diese Datei als `.github/workflows/ask-factory.yml` an:

```yaml
name: Ask Software Factory
on:
  issues:
    types: [opened, reopened]
  pull_request:
    types: [opened, reopened, ready_for_review]
permissions: {}
jobs:
  notify:
    if: github.event.pull_request.head.repo.fork != true
    runs-on: ubuntu-latest
    steps:
      - env:
          URL: ${{ secrets.N8N_FACTORY_WEBHOOK }}
          KEY: ${{ secrets.N8N_FACTORY_TRIGGER_KEY }}
        run: |
          curl -fsS --max-time 20 "$URL" \
            -H "X-Trigger-Key: $KEY" \
            -H "Content-Type: application/json" \
            -d "{\"event\":\"$GITHUB_EVENT_NAME\"}"
```

Der Knoten **Choose the check** legt fest, welches Ereignis welche Prüfung startet. Alles andere ignoriert er:

```js
const jobs = { issues: 'issues', pull_request: 'pulls' };
const job = jobs[$('GitHub calls').first().json.body?.event];
if (!job) return [];
return [{ json: { address: $json.address, job } }];
```

Dafür muss GitHub dein n8n erreichen. n8n Cloud hat eine öffentliche Adresse. Auf einem Raspberry Pi ohne öffentliche Adresse bleibst du beim Zeitplan.

#### Watchdog

![Workflow mit Erreichbarkeitsprüfung, Vergleich und Chatnachricht](docs/screenshots/n8n-watchdog.png)

Er ruft `/api/health` bis zu dreimal auf und meldet sich nur, wenn sich der Zustand ändert, nicht bei jedem Fehlversuch. Der Knoten **Only when it changes** merkt sich den letzten Zustand:

```js
const healthy = $input.first().json.status === 'ok';
const memory = $getWorkflowStaticData('global');
const before = memory.healthy ?? true;
memory.healthy = healthy;
if (healthy === before) return [];
return [{ json: { text: healthy ? '✅ Software Factory is back.' : '🔴 Software Factory is not reachable.' } }];
```

n8n behält diesen Zustand nur bei veröffentlichten Workflows. Ein Start von Hand beginnt immer neu.

#### Issue-Entwürfe mit lokalem Modell

n8n liest neue Issues bei GitHub. Ein KI-Modell auf deinem eigenen Rechner ordnet jedes als Fehler, Wunsch, Dokumentation oder Frage ein, schlägt eine Dringlichkeit vor und entwirft ein Ziel mit Prüfungen. Du bekommst den Entwurf als Chatnachricht und entscheidest, was aufs Board kommt.

```mermaid
flowchart LR
  G["GitHub-Issues"] -->|"nur lesen"| N["n8n"] <--> M["Lokales Modell<br/>Ollama"]
  N -->|"Entwurf"| C["Chat"] --> You["Du entscheidest"]
```

Du brauchst keinen API-Schlüssel, und für einen Lauf fallen keine API-Kosten an. Der Issue-Text geht an dein Modell und deinen Chat, nicht an einen KI-Anbieter. Der Workflow liest nur bei GitHub. Er legt keine Karte an, vergibt keine Labels und antwortet niemandem.

![Workflow von den GitHub-Issues über das lokale Modell bis zur Chatnachricht](docs/screenshots/n8n-issue-drafts.png)

**So richtest du es ein.** Du brauchst [ein eigenes n8n](#n8n-selbst-betreiben), etwa 3 GB Speicherplatz, 5 GB freien Arbeitsspeicher und einen Chat-Webhook.

1. Starte Ollama neben n8n, mit denselben Werten für `N8N_IMAGE` und `N8N_ENCRYPTION_KEY` wie bisher. Lade danach einmalig das Modell.

   ```sh
   export OLLAMA_IMAGE=ollama/ollama:0.40.26
   docker compose -f compose.dart.yaml -f compose.n8n.yaml -f compose.ollama.yaml --profile automation up -d --wait
   docker compose -f compose.dart.yaml -f compose.n8n.yaml -f compose.ollama.yaml --profile automation exec ollama ollama pull qwen3:4b-instruct
   ```

2. Importiere [issue-drafts.json](infrastructure/n8n/examples/issue-drafts.json) und fülle **Your settings** aus: `repository` als `besitzer/name`, `chatWebhook` und für deutsche Entwürfe `language` mit dem Wert `German`. Lass `limit` auf einem langsamen Rechner bei 5.
3. Starte den Workflow von Hand und vergleiche die Entwürfe mit den Issues. Veröffentliche ihn nur, wenn sie dir helfen.

So ist eine Nachricht aufgebaut. Der Inhalt ist erfunden, die festen Wörter sind immer englisch:

```text
#42 Summe stimmt nach dem Löschen nicht
https://github.com/your-name/your-repository/issues/42
AI draft, please check: bug, urgency normal
Die Summe enthält noch einen gelöschten Eintrag.
Goal: Die Summe passt immer zu den sichtbaren Einträgen.
- Einen Eintrag löschen. Die Summe ändert sich sofort.
Missing: App-Version; Plattform
```

**Wie gut ist das?** Für 24 erfundene Issues auf Deutsch und Englisch standen die richtigen Antworten vor dem Lauf fest. `qwen3:4b-instruct` traf die Art in 21 von 24 Fällen und die Dringlichkeit in 14 von 24. Alle fünf dringenden Issues hat es erkannt. Ein Issue dauerte auf vier CPU-Kernen etwa 14 Sekunden. Nimm die Dringlichkeit als Hinweis und lies das Issue selbst, bevor du handelst.

**Issues schreiben auch Fremde.** Ein Text kann versuchen, das Modell zu lenken. Das Modell hat keine Werkzeuge und füllt nur feste Felder aus. Der Workflow entfernt Links und Erwähnungen. Ein irreführender Entwurf bleibt möglich, und im Test wurde ein solches Issue falsch eingeordnet.

[Private Repositories, Ollama ohne Docker und alle Grenzen](docs/n8n-local-model.md) (Englisch)

#### Beispiele kombinieren

- **Eine Nachricht pro Prüfung** · Software Factory meldet ein Ergebnis nur einmal als `changed`, und zwar an den, der zuerst fragt. Läuft die Mail vor dem Chat-Workflow, bleibt der Chat dazu still. Teile jede Prüfung nur einem Nachrichten-Workflow zu. Die Mail listet immer alles auf.
- **Im Tarif bleiben** · Chat, Mail und Watchdog brauchen zusammen etwa 1.511 Läufe im Monat. Nutze `factory-cloud.json` und `chat-message.json` nicht nebeneinander, denn beide fragen dieselben Prüfungen ab.
- **Du entscheidest** · n8n meldet nur. Issues importieren, mergen und veröffentlichen bleiben Schritte für Menschen im Dashboard.

![Automatisierung mit einer ungelesenen Benachrichtigung und Ergebnissen der vier Prüfungen](docs/screenshots/n8n-results-de.png)

*Projekte → Automatisierung nach den Beispielläufen, mit Beispieldaten.*

### Workflow-Katalog

Jeder Link öffnet eine importierbare JSON-Datei. Alle Vorlagen sind **inaktiv**. Manueller Start und Zeitplan führen zum selben HTTP-Knoten. Erst nach der Veröffentlichung läuft der Zeitplan. Die [Compose-Erweiterung](compose.n8n.yaml) verwendet `Europe/Berlin`.

| Vorlage | Zeitplan | HTTP-Anfrage | Aufgabe |
| --- | --- | --- | --- |
| [health](infrastructure/n8n/workflows/factory-health.json) | 15 Min. | `GET /api/health` | Erreichbarkeit von Shelf prüfen. |
| [issues](infrastructure/n8n/workflows/factory-issues.json) | 15 Min. | `POST /api/n8n/issues` | Offene Issues ohne Zuordnung zum Board finden. |
| [pulls](infrastructure/n8n/workflows/factory-pulls.json) | 15 Min. | `POST /api/n8n/pulls` | Offene PRs ohne Freigabe finden. Entwürfe bleiben außen vor. |
| [agents](infrastructure/n8n/workflows/factory-agents.json) | 15 Min. | `POST /api/n8n/agents` | Pro freiem Agenten eine passende Aufgabe vorschlagen. |
| [quality](infrastructure/n8n/workflows/factory-quality.json) | 2 Std. | `POST /api/n8n/quality` | Analyse und Tests für den aktuellen Commit prüfen. |
| [dependencies](infrastructure/n8n/workflows/factory-dependencies.json) | Täglich 08:00 | `POST /api/n8n/dependencies` | Verfügbare Paketupdates aus der Versionsprüfung auflisten. |
| [release](infrastructure/n8n/workflows/factory-release.json) | 1 Std. | `POST /api/n8n/release` | Letzten Release-Kandidaten, Commit und Artefaktnachweis prüfen. |
| [notifications](infrastructure/n8n/workflows/factory-notifications.json) | 5 Min. | `POST /api/n8n/notifications` | Offene Ergebnisse im lokalen Posteingang bündeln. |

Die drei Knoten im Rahmen gehören zu n8n. Die gewählte Vorlage legt die Route fest. [Shelf](packages/factory_server/lib/src/http.dart) und der [Automatisierungsdienst in Dart](packages/factory_server/lib/src/automation.dart) prüfen Anfrage und Schlüssel, führen den Auftrag aus und speichern das Ergebnis. Läuft derselbe Auftrag für dieses Projekt bereits, antwortet der Server mit `409`.

```mermaid
flowchart TD
  subgraph N["n8n · eine Vorlage pro Workflow"]
    Manual["Manual Trigger"] --> Call["HTTP Request"]
    Timer["Schedule Trigger"] --> Call
  end
  Call -->|"GET /api/health"| Health["200 · ok"]
  Call -->|"POST /api/n8n/…"| Guard{"Zugriff erlaubt?"}
  Guard -->|"Nein"| Deny["403"]
  Guard -->|"Ja"| Busy{"Job läuft schon?"}
  Busy -->|"Ja"| Retry["409 · busy"]
  Busy -->|"Nein"| Run["Dart wertet den Auftrag aus"]
  Run --> DB[("Lokale Details")]
  Run --> Reply["Kurzantwort an n8n"]
```

#### Stereotypen für Automatisierungen

**Profildiagramm** · Dieses Dokumentationsmodell erweitert die UML-Metaklasse `Operation` um zwei Stereotypen. `«HealthProbe»` prüft die Erreichbarkeit. `«ProjectJob»` setzt ein Projekt und einen Schlüssel im Header voraus. Die Namen beschreiben den [HTTP-Vertrag](packages/factory_server/lib/src/http.dart). Es gibt dafür keine Dart-Annotationen.

<details>
<summary>Diagramm anzeigen · Stereotypen für Automatisierungen</summary>

![HealthProbe und ProjectJob erweitern Operation um Vorgaben für Methode und Pfad.](docs/diagrams/uml/profile-de.svg)

</details>

### Automatisierung testen

Prüfe auf dem Rechner mit dem Webdienst zunächst die lokale Adresse. Im Compose-Netzwerk verwenden die Vorlagen `http://dashboard:8765`. Ein erreichbarer Dienst antwortet mit `{"status":"ok"}`.

```sh
curl -q --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8765/api/health
```

Nach der Einrichtung von Header Auth kannst du in Bash einen **agents**-Aufruf testen. Dabei speichert die Factory Vorschläge, ohne Aufgaben zuzuweisen oder zu starten. Gib am verdeckten Prompt den ursprünglichen 64-stelligen Schlüssel ein. Die Anfrage muss ohne Inhalt, URL-Parameter, Browser-Cookie und Origin-Header auskommen. Lass Weiterleitungen deaktiviert.

```bash
(
  set +x
  read -rsp 'X-Factory-Automation > ' key || exit 1
  printf '\n'
  [[ $key =~ ^[0-9a-f]{64}$ ]] || exit 2
  printf 'X-Factory-Automation: %s\n' "$key" |
    curl -q --noproxy '*' -sS -i -X POST -H @- --max-time 15 \
      http://127.0.0.1:8765/api/n8n/agents
)
```

Beispiel für zwei Vorschläge. Nur diese fünf Felder gehen an n8n zurück. Die zugehörigen Aufgaben und Agenten siehst du als Administrator unter **Projekte → Automatisierung**.

```json
{
  "job": "agents",
  "status": "review",
  "count": 2,
  "time": "2026-12-24T10:15:00.000Z",
  "changed": true
}
```

| Antwort | Nächster Schritt |
| --- | --- |
| `200 · ok` | Zeitstempel prüfen. Der Auftrag meldet keinen Handlungsbedarf. |
| `200 · review` | Vorschläge oder Release-Kandidaten im Dashboard prüfen. |
| `200 · blocked` | Fehlende Voraussetzung ermitteln, etwa einen vertrauenswürdigen Checkout oder aktuelle Testergebnisse. |
| `403` | Host, Header-Name, Hash und Projekt prüfen. Der Anfrageinhalt muss leer sein. |
| `409 · busy` | Den laufenden Auftrag im selben Projekt abwarten. |
| `502 · error` | Vor dem nächsten Versuch die fehlgeschlagene Auswertung im Dashboard prüfen. |

#### Wer n8n antwortet

**Kommunikationsdiagramm** · Die Nummern zeigen die Reihenfolge beim erfolgreichen `agents`-Aufruf. Die [Automatisierung](packages/factory_server/lib/src/automation.dart) liest den Aufgabengraphen und speichert das Ergebnis lokal. Nur die Zusammenfassung geht an n8n zurück.

![Dashboard delegiert an _Automation. Diese liest TaskBoard und speichert über _Records.](docs/diagrams/uml/communication-de.svg)

### Automatische Flutter-Prüfungen

Beide Aufträge benötigen einen vertrauenswürdigen Checkout ohne lokale Änderungen. Beginne mit gespeicherten Ergebnissen. Verzeichnis, Branch und Commit müssen übereinstimmen. Für neue Prüfläufe auf einem vertrauenswürdigen Rechner [verknüpfst du den Checkout](docs/n8n.md#github-and-flutter-on-a-trusted-host), nennst das Projekt in `FACTORY_N8N_PROJECT`, setzt `FACTORY_WEB_TOOLS=1` und trägst die geprüfte 40-stellige Commit-SHA in `FACTORY_N8N_COMMIT` ein. Ändert sich der Checkout während der Prüfung, erhält der Auftrag den Status `blocked`. Die Schaltflächen im Dashboard werten immer vorhandene Ergebnisse aus.

```mermaid
flowchart TD
  Quality["quality · analyze + test"] --> Pin{"Commit-Vorgabe?"}
  Deps["dependencies · outdated"] --> Pin
  Pin -->|"Keine"| Read["Nachweise lesen"]
  Pin -->|"SHA passt, Tools aktiv"| Run["Flutter ausführen"]
  Pin -->|"SHA falsch oder Tools aus"| Block["blocked"]
  Read --> Result{"Ergebnis?"}
  Run --> Result
  Result -->|"Fehlt oder veraltet"| Block
  Result -->|"Fehler"| Error["error"]
  Result -->|"Bestanden"| Done["ok · bei Updates review"]
```

### Lokaler Posteingang

**Beispiel** · Die Abhängigkeitsprüfung findet zwei Paketupdates. Der nächste Benachrichtigungslauf meldet **einen** Auftrag mit Handlungsbedarf. Markierst du die Zusammenfassung als gelesen, bleibt sie bei unveränderten Ergebnissen gelesen. Sobald eine neue Prüfung keine Updates mehr meldet, entfällt der Hinweis in der nächsten Zusammenfassung.

```mermaid
flowchart TD
  GitHub["issues · pulls"] --> Last[("Letztes Ergebnis je Job")]
  SDK["quality · dependencies"] --> Last
  Board["agents · release"] --> Last
  Poll["notifications · alle 5 Min."] --> Read["Offene Ergebnisse lesen"]
  Last --> Read
  Read --> Digest{"Inhalt geändert?"}
  Digest -->|"Ja"| New["Neuer Eintrag"]
  Digest -->|"Nein"| Keep["Zeit aktualisieren, Lesestatus behalten"]
  New --> Inbox["Projekte → Automatisierung"]
  Keep --> Inbox
```

Der Health-Check erscheint im Ausführungsverlauf von n8n. Das Dashboard hält bis zu 50 Einträge pro Projekt vor. Die Benachrichtigungen bleiben lokal. Über Issue-Importe, Merges und Veröffentlichungen entscheidest du selbst.

### n8n im Alltag

- **Sichern** · Bewahre das Volume `n8n_data` und den `N8N_ENCRYPTION_KEY` getrennt voneinander auf. Ohne diesen Schlüssel kann n8n seine gespeicherten Zugangsdaten nicht mehr lesen. Die geladenen Modelle in `ollama_models` musst du nicht sichern.
- **n8n aktualisieren** · Sichere zuerst, setze `N8N_IMAGE` auf den neuen Tag und führe denselben `up`-Befehl noch einmal aus. Starte danach einen Workflow von Hand. Nicht jeder Workflow ist mit jeder n8n-Version getestet.
- **Schlüssel wechseln** · Klicke unter **Projekte → Automatisierung** auf **Schlüssel ersetzen** und trage den neuen Wert in n8n ein. Der alte Schlüssel gilt sofort nicht mehr.
- **Anhalten** · Nimm die Veröffentlichung eines Workflows zurück, um seinen Zeitplan zu beenden. **n8n trennen** sperrt das Projekt auch dann, wenn noch ein Workflow läuft.
- **Nach einem Neustart der Software Factory** · `issues` und `pulls` nutzen die GitHub-Anmeldung eines Administrators und melden `blocked`, bis sich wieder jemand anmeldet. Für dauerhaften Zugriff [hinterlegst du auf dem Server ein Token mit Leserechten](docs/n8n.md#github-and-flutter-on-a-trusted-host).

#### Wenn ein Workflow scheitert

| Das siehst du in n8n | Ursache und nächster Schritt |
| --- | --- |
| Verbindung abgelehnt, in der Adresse steht `localhost` | Im n8n-Container ist `localhost` n8n selbst. Nimm `http://dashboard:8765`. |
| `dashboard` wird nicht gefunden | n8n läuft nicht im selben Compose-Netz. Starte beide mit den zwei Compose-Dateien aus [der Einrichtung](#n8n-selbst-betreiben). n8n Cloud braucht die Adresse deines Tunnels. |
| `403` | Schlüssel, Header-Name oder Adresse stimmt nicht. Das Dashboard zeigt abgelehnte Aufrufe. |
| `409` | Dieselbe Prüfung läuft noch. Warte sie ab. |
| `502` oder `530` über einen Tunnel | Der Tunnel erreicht deinen Rechner nicht, oder eine Prüfung ist gescheitert. Sieh unter **Projekte → Automatisierung** nach. |
| Grüner Lauf, aber keine Nachricht | Es gab nichts Neues, oder ein anderer Workflow hat zuerst gefragt. [Beispiele kombinieren](#beispiele-kombinieren) |
| Grüner Lauf mit `blocked` | Etwas fehlt, zum Beispiel ein verbundener Checkout, ein aktuelles Testergebnis oder die GitHub-Anmeldung. Ein grüner Lauf in n8n heißt nicht, dass deine Tests bestanden sind. |
| Issue-Entwürfe: Modell nicht gefunden | Lade es mit `ollama pull`, wie [oben](#issue-entwürfe-mit-lokalem-modell) gezeigt. |
| Issue-Entwürfe: Derselbe Entwurf kommt noch einmal | n8n merkt sich gesendete Entwürfe nur bei veröffentlichten Workflows. Ein Start von Hand beginnt immer neu. |

### Zugriff auf den Raspberry Pi

Wenn dein SSH-Konfigurationsalias `factory-pi` heißt und beide lokalen Ports frei sind, öffne diesen Tunnel auf deinem Rechner. Lass das Terminal offen und rufe [Software Factory](http://127.0.0.1:8765) und [n8n](http://localhost:5678) auf. Bei einer bestehenden Installation zuerst die [Anleitung für Sicherung und Übernahme](infrastructure/pi/README.md) durchgehen, bevor du weitere Workflows verbindest.

```sh
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:8765:127.0.0.1:8765 \
  -L 127.0.0.1:5678:127.0.0.1:5678 factory-pi
```

#### Software auf dem Pi

**Verteilungsdiagramm** · Im [ARM64-Setup](infrastructure/pi/compose.yaml) laufen beide Container auf dem Pi. Das Notebook leitet zwei lokale Ports über eine SSH-Verbindung weiter. Für Aufrufe von n8n an das Dashboard bleiben die Daten auf dem Pi.

![Notebook und Pi sind per SSH verbunden. Dashboard und n8n kommunizieren per HTTP.](docs/diagrams/uml/deployment-de.svg)

[Zum Inhaltsverzeichnis](#inhaltsverzeichnis) · [Schlüssel und Wiederherstellung](docs/n8n.md) · [Pi-Paket bauen](docs/n8n.md#build-the-raspberry-pi-package)

## Architektur

Im [Pub Workspace](pubspec.yaml) teilen sich Browser, Desktop und CLI den Anwendungscode. Der Webserver nutzt Shelf. Windows kommuniziert über private JSON-Pipes mit seinem Unterprozess. Drift verwaltet die SQLite-Datenhaltung.

### UML-Diagrammverzeichnis

| Sicht | Direkt zum UML-Diagramm |
| --- | --- |
| Struktur | [Klassendiagramm](#klassen-des-boards) · [Objektdiagramm](#ein-laufendes-dashboard) · [Komponentendiagramm](#schnittstellen-der-clients) · [Kompositionsstrukturdiagramm](#innerer-aufbau-des-dashboards) |
| Organisation | [Paketdiagramm](#abhängigkeiten-der-dart-pakete) · [Verteilungsdiagramm](#software-auf-dem-pi) · [Profildiagramm](#stereotypen-für-automatisierungen) |
| Verhalten | [Anwendungsfalldiagramm](#rechte-am-board) · [Aktivitätsdiagramm](#parallele-sdk-prüfungen) · [Zustandsdiagramm](#statuswechsel-einer-aufgabe) |
| Interaktion | [Sequenzdiagramm](#gleichzeitige-änderungen) · [Kommunikationsdiagramm](#wer-n8n-antwortet) · [Interaktionsübersichtsdiagramm](#entscheidungen-im-review) · [Zeitverlaufsdiagramm](#sitzungsdauer) |

Die Diagramme zeigen ausgewählte Teile des Systems. Klassen-, Zustands- und Sequenzdiagramme lassen sich direkt hier bearbeiten. Die übrigen Abbildungen erzeugst du mit dem [Dart-Skript](tools/readme_uml.dart) über `dart tools/readme_uml.dart`.

#### Schnittstellen der Clients

**Komponentendiagramm** · Die Pfeile zeigen zum verwendeten Dienst. Windows leitet Anfragen über [DesktopSession](packages/factory_server/lib/src/desktop_session.dart) an denselben Handler weiter, ohne einen Port zu öffnen.

![Web und n8n nutzen HTTP, Windows eine JSON-Pipe. Die CLI nutzt denselben Prüfcode.](docs/diagrams/uml/components-de.svg)

Die [Flutter-Oberfläche](apps/factory_dashboard/lib) kommuniziert über den [Browser-Adapter](apps/factory_dashboard/lib/browser_transport.dart) oder den [Windows-Host](apps/factory_windows). Details findest du im [Server](packages/factory_server), im [Kern](packages/factory_core), in der [Qualitätsprüfung](packages/factory_quality/lib/src/runner.dart) und in den [Browsertests](packages/factory_browser). Die [Berichtserweiterung](extensions/factory_reports) wertet Daten offline aus.

#### Innerer Aufbau des Dashboards

**Kompositionsstrukturdiagramm** · Die Quadrate markieren logische Ports des [Dashboards](packages/factory_server/lib/src/http.dart). Beim Bearbeiten einer Aufgabe prüft `Access.current` die Sitzung und `TaskBoard.change` die Änderung. Beide Teile nutzen in derselben Schreibtransaktion dieselbe Datenbank.

<details>
<summary>Diagramm anzeigen · Innerer Aufbau des Dashboards</summary>

![Die Schnittstellen für Sitzung und Aufgaben verbinden Access und TaskBoard mit BoardStore.](docs/diagrams/uml/composite-de.svg)

</details>

#### Klassen des Boards

**Klassendiagramm** · Ausgewählte Elemente des [Dart-Servers](packages/factory_server/lib/src/http.dart). Jedes Dashboard verweist auf je eine Instanz von `Access` und `TaskBoard`. Beide halten einen [BoardStore](packages/factory_server/lib/src/board.dart), der von Drifts `GeneratedDatabase` erbt.

```mermaid
classDiagram
  class Dashboard {
    +bool desktopMode
    +handler(int port) Handler
    +snapshotFor(user)
  }
  class Access {
    +Set~String~ projects
    +current(token, expected)
  }
  class TaskBoard {
    +Set~String~ agents
    +graph()
    +change(data, user)
  }
  class BoardStore {
    +File file
    +int schemaVersion
    +rows(query, args)
  }
  Dashboard --> "1" Access : access
  Dashboard --> "1" TaskBoard : board
  Access --> "1" BoardStore : db
  TaskBoard --> "1" BoardStore : db
  GeneratedDatabase <|-- BoardStore
```

#### Ein laufendes Dashboard

**Objektdiagramm** · Beispiel nach `Dashboard.open` mit einem einzelnen Projekt in Docker. Beide `db`-Verknüpfungen führen zu derselben Instanz. Die unterstrichenen Namen kennzeichnen Beispielobjekte.

<details>
<summary>Diagramm anzeigen · Ein laufendes Dashboard</summary>

![Die Objekte auth und tasks teilen sich store mit der Datei /data/board.sqlite3.](docs/diagrams/uml/objects-de.svg)

</details>

### Gleichzeitige Änderungen

**Sequenzdiagramm** · Wenn zwei Personen dieselbe Karte öffnen, kann die erste ihre Änderungen direkt speichern. Die zweite muss die neuere Fassung prüfen, bevor sie erneut speichert. Der [Web-Client](apps/factory_dashboard/lib/browser_transport.dart) erkennt unveränderte Ansichten am ETag. Beim Speichern schützt die Versionsnummer der Aufgabe vor dem Überschreiben.

```mermaid
sequenceDiagram
  participant A as Flutter Web
  participant S as Shelf
  participant B as Board
  A->>S: GET /api/snapshot
  S-->>A: 200 · Daten und ETag
  A->>S: GET /api/snapshot mit If-None-Match
  alt Sichtbare Daten unverändert
    S-->>A: 304 · Ansicht behalten
  else Sichtbare Daten geändert
    S-->>A: 200 · neue Daten und ETag
  end
  A->>S: POST /api/tasks mit Aufgabenversion
  S->>B: Rechte und Version prüfen
  alt Version aktuell und Änderung erlaubt
    B-->>S: Änderungen speichern
    S-->>A: 200 · aktualisiertes Board
  else Andere Person hat zuerst gespeichert
    B-->>S: Veraltete Änderung ablehnen
    S-->>A: 409 · neu laden und vergleichen
  end
```

[Transporttest](packages/factory_browser/test/flutter_transport_test.dart) · [Test des Karteneditors](packages/factory_browser/test/task_entry_test.dart) · [Zum Inhaltsverzeichnis](#inhaltsverzeichnis)

## Betrieb und Daten

- **Zugriff** · Vergib aus `admin`, `operator`, `developer` und `viewer` die kleinste passende Rolle. Begrenze den Projektzugriff, widerrufe veraltete Sitzungen und prüfe das Auditprotokoll. Halte lokale Dienste privat.
- **Sicherung** · Halte aktives Profil und Version fest. Stoppe schreibende Prozesse, kopiere das vollständige Datenverzeichnis oder Volume und teste die Wiederherstellung an einem separaten Ort. Prüfe Konten, Karten und Berichte vor dem Wechsel. Behalte das Original bis zur Abnahme.
- **Vertrauen** · Flutter-Prüfungen führen Projektcode mit den Rechten des ausführenden Kontos aus. Isoliere unbekannte Repositories und halte produktive Zugangsdaten fern. Aktiviere Zugriff auf Arbeitsverzeichnisse und Werkzeuge nur bei Bedarf. Weitere Hinweise zu [Betrieb](docs/operations.md), [Host](docs/flutter-host.md), [Containern](docs/flutter-container.md), [Dauerbetrieb](docs/runner-endurance.md) und [Linux-Ressourcen](docs/linux-budget.md).

### Anmeldung mit GitHub

Alle melden sich mit ihrem eigenen GitHub-Konto an und verwalten ihre eigenen Flutter-Projekte. Web-Dashboard, Windows-App und React-Client fragen nicht mehr nach Benutzername und Passwort.

<a href="docs/videos/github-login-de.mp4"><img src="docs/videos/github-login-de.gif" width="640" alt="Video: Mit GitHub bei SoftwareFactory anmelden, 2 Minuten 36 Sekunden"></a>

*Läuft automatisch · 2:36 · Beispieldaten. [Mit Steuerung und Ton öffnen](docs/videos/github-login-de.mp4), 2 MB. [English version](docs/videos/github-login-en.mp4)*

Das Video startet das fertige Docker-Image, meldet sich mit GitHub an und öffnet deine Projekte. Es zeigt auch, wie du private Projekte und Organisationen freigibst.

1. **GitHub App ist enthalten** · Software Factory meldet dich über die öffentliche App [Software Factory for Flutter](https://github.com/apps/software-factory-for-flutter) an. Sie darf Metadata, Contents, Issues und Pull requests nur lesen. Du musst nichts anlegen.
2. **Eigene App verwenden (optional)** · Lege eine GitHub App mit **Device Flow** und denselben Rechten an. Setze ihre öffentliche Client-ID vor dem Serverstart als `FACTORY_GITHUB_CLIENT_ID`. Ein Client-Secret ist nicht nötig. Für Docker Compose gibt es eine [Zusatzdatei](docs/github-login.md#docker-compose).
3. **Anmelden** · Wähle **Mit GitHub anmelden**, öffne GitHub über das Dashboard und gib den angezeigten Code ein. Deine Flutter-Projekte werden im Hintergrund geladen. Den Fortschritt siehst du unter **Projekte → GitHub-Sync**.

```mermaid
sequenceDiagram
  actor Du
  participant S as Software Factory
  participant G as GitHub
  Du->>S: Mit GitHub anmelden
  S->>G: Code anfordern
  G-->>S: Einmalcode
  S-->>Du: Code anzeigen
  Du->>G: Code eingeben und bestätigen
  S->>G: Bestätigung abfragen
  G-->>S: Zugriffstoken, nur im Arbeitsspeicher
  S->>G: Deine Flutter-Projekte suchen
  S-->>Du: Dashboard mit deinen Projekten
```

- **Projekte** · Du siehst die Flutter-Repositories deines Kontos und die [deiner Organisationen](docs/github-login.md#organizations), in die du schreiben darfst. Forks sind ausgenommen. Für private Repositories installierst du die GitHub App.
- **Rollen** · Wer sich auf einem leeren Profil zuerst anmeldet, wird Administrator und kann alle Projekte dieser Installation sehen. Alle weiteren Personen arbeiten als Entwickler mit ihren eigenen Projekten.
- **Sitzungen** · Zugriffstokens bleiben im Arbeitsspeicher. Nach einem Neustart des Servers melden sich alle neu an.
- **Vorhandene Passwort-Konten** · Sichere das Board und [verknüpfe das Konto](docs/github-login.md#existing-profiles) vor der ersten Anmeldung einmalig im Terminal.

Einrichtung und aktuelle Grenzen beschreibt die [Anleitung zur GitHub-Anmeldung](docs/github-login.md) auf Englisch.

### Sitzungsdauer

**Zeitverlaufsdiagramm** · Ein Abruf nach vier Stunden verlängert die [Sitzung](packages/factory_server/lib/src/access.dart) nicht. Ab acht Stunden ist für den nächsten geschützten Aufruf eine neue Anmeldung nötig. Der [Ablauftest](packages/factory_server/test/board_test.dart) setzt die Uhr genau auf diesen Zeitpunkt.

![Die Sitzung gilt bis unmittelbar vor Ablauf von acht Stunden und endet dann.](docs/diagrams/uml/timing-de.svg)

## Dart-CLI

Sieh dir zuerst den Prüfplan an. In den weiteren Beispielen steht `factory` für `dart packages/factory_cli/bin/factory.dart` im Stammverzeichnis. Die [Befehlsübersicht](packages/factory_cli/README.md) und die [Offline-JSON-Berichte](packages/factory_cli/README.md#offline-reports) erklären Eingabeformate und mögliche Blockaden.

```sh
export FACTORY_ROOT="$PWD"
dart packages/factory_cli/bin/factory.dart doctor
dart packages/factory_cli/bin/factory.dart plan softwarefactory
dart packages/factory_cli/bin/factory.dart plan --local examples/adaptive_form
```

Mit `factory_server environment .` prüfst du die Umgebung, wenn der kompilierte Server im Suchpfad liegt. Er liest zuerst die gespeicherten Flutter-Versionsdaten. Fehlt dort die Dart-Version, fragt er das eigenständige Dart-Programm im Suchpfad ab. Fehlende SDKs bleiben im Bericht ausgespart. Vergleiche `tools` und `locks`, bevor du eine Prüfung auf einem anderen Rechner wiederholst.

### Projektprofile

| Profil | Beispiel | Umfang |
| --- | --- | --- |
| `softwarefactory` | `factory run softwarefactory --offline` | Repository-Konfiguration, Dart Workspace und Flutter-Prüfungen |
| `demobutton` | `factory plan demobutton ../demobutton --package-preview` | Paket, Beispiel, Testabdeckung und Veröffentlichung im Probelauf |
| `demoexpenses` | `factory plan demoexpenses ../demoexpenses` | App, gezielte Tests und vollständige Testsuite mit Abdeckung |

`demobutton` und `demoexpenses` sind [erfundene Beispiele](docs/flutter-projects.md). Setze dein eigenes Projekt und den passenden Pfad ein. Mit `analyze` prüfst du Metadaten, mit `plan` die Schritte und mit `run` führst du vertrauenswürdigen Code aus. Die Veröffentlichungsvorschau gilt nur für Pakete. Beachte die SDK-Anforderungen von Paket und Beispiel. Für koordinierte Änderungen helfen das [Kampagnenbeispiel](campaigns/example.yaml) und die [Anleitung für Agentenpakete](docs/worker-bundle.md).

### Prüfplan in Dart erstellen

Lies das [registrierte Profil `demobutton`](config/projects.yaml) aus, ohne eine Prüfung zu starten. Speichere das Beispiel nach der Installation der Workspace-Abhängigkeiten als `$HOME/factory_plan.dart`. Führe es im Stammverzeichnis des Repositorys aus, damit es dieselbe Projektliste wie die CLI liest.

```dart
import 'dart:io';
import 'package:factory_core/factory_core.dart';
import 'package:factory_quality/factory_quality.dart';

void main() {
  final yaml = File('config/projects.yaml').readAsStringSync();
  final projects = parseProjectRegistry(yaml);
  final plan = profilePlan(projects['demobutton']!, preview: true);

  for (final step in plan) {
    print('${step.cwd}  ${step.argv.join(' ')}');
  }
}
```

```sh
dart --packages=.dart_tool/package_config.json "$HOME/factory_plan.dart"
```

Die erste Spalte zeigt das Arbeitsverzeichnis. Achte auf die Schritte in `example` und auf `flutter pub publish --dry-run` am Ende. [profilePlan](packages/factory_quality/lib/src/planning.dart) erzeugt nur die Befehlsliste. Es wird nichts veröffentlicht.

### Implementierung

Die [Checkout-Prüfung](packages/factory_core/lib/src/checkout.dart) kontrolliert Stammverzeichnis, Remotes, Manifest und Zielpfade. Führe nach Änderungen am [Projektregister](config/projects.yaml) den Befehl `factory sync --write` aus. Prüfe die Änderungen der [Synchronisierung](packages/factory_core/lib/src/automation.dart) und committe die generierten Zuordnungen zusammen mit der Quelle.

#### Abhängigkeiten der Dart-Pakete

**Paketdiagramm** · Jeder gestrichelte Pfeil folgt einer direkten Abhängigkeit aus einer `pubspec.yaml`. [CLI](packages/factory_cli/pubspec.yaml) und [Server](packages/factory_server/pubspec.yaml) verwenden beide `factory_quality` und `factory_core`. Gezeigt sind die Abhängigkeiten zwischen den sechs dargestellten Paketen.

![Browsertests benötigen den Server. Qualitätsprüfungen und Berichte benötigen den Kern.](docs/diagrams/uml/packages-de.svg)

### Wissen und Integrationen

| Funktion | Einrichtung und Grenzen |
| --- | --- |
| GitHub | Melde `gh` auf dem Server an. Teste `factory github softwarefactory`. Aktiviere `FACTORY_GITHUB=softwarefactory` für berechtigte Dashboard-Nutzer. Im Minimal-Container fehlt `gh`. |
| Webwerkzeuge | [Verbinde vertrauenswürdige Ordner](docs/project-overview.md#connect-a-project) unter **Projekte → Checkouts**. `FACTORY_WEB_CHECKOUTS` legt die Liste auf dem Server fest. Aktiviere `FACTORY_WEB_TOOLS=1` nur auf einem Host, der Projektcode ausführen darf. |
| Repository-Suche | Ein Administrator [schaltet sie](docs/project-overview.md#search-project-sources) für ein verbundenes Projekt unter **Wissen** ein. Für eine feste Servereinrichtung führe `factory knowledge index softwarefactory --compact --partitioned` und dann `factory knowledge find softwarefactory "Coverage"` aus. Erneuere den Index bei geändertem HEAD. Schütze den Klartextindex. Für Webzugriff gilt `FACTORY_KNOWLEDGE=softwarefactory`. |
| Geprüfte Notizen | `factory knowledge audit` prüft Quellprüfsummen. `factory knowledge sync` aktualisiert geteilte Inhalte. Die lokale SQLite-FTS5-Suche arbeitet ohne externes Modell. Halte private Notizen vom gemeinsamen Skill getrennt. |
| Terminal | Richte über `FACTORY_CLI` eine vertrauenswürdige, kompilierte CLI ein und prüfe die Prüfsumme gemäß [Anleitung für das Projekt-Terminal](docs/project-terminal.md). |

## T3 Code einrichten

Öffne das Stammverzeichnis und importiere [t3.json](t3.json) unter **Settings → Projects → Actions**. Führe die Einrichtung in jedem neuen Worktree aus. Die Aktionen werden unter macOS und Linux manuell gestartet.

## Warp verbinden

1. Begrenze die GitHub-Integration von Warp auf die vorgesehenen Repositories. Prüfe die Rechte für Issues, Labels, Branches und PR-Entwürfe.
2. Führe mit angemeldetem `gh` den Befehl `sh scripts/setup-labels.sh softwarefactory` aus. Er verändert die Labels im Repository.
3. Verbinde in Warp `jonasermert/SoftwareFactory`, Branch `main`, Verzeichnis `factory`. Prüfe die synchronisierte Definition und den Alias `SoftwareFactory`. Beginne mit einer Dokumentationsaufgabe.
4. Ein Maintainer startet die Arbeit mit `factory-ready`. Der Koordinator ergänzt `factory:SoftwareFactory` für die Zuordnung. Die [Einstellungen](config/settings.yaml) sehen 45 Minuten, zwei Review-Runden und drei Reparaturversuche vor. Verwalte Anbieterkosten separat.

## Vom Issue zum Review

Beschreibe Ziel, Grenzen und beobachtbare Abnahmekriterien im Ziel-Repository. Nutze die [Spezifikationsvorlage](factory/workers/spec/skills/spec-format/SKILL.md) und prüfe die eingecheckte Datei im PR-Entwurf.

### Entscheidungen im Review

**Interaktionsübersichtsdiagramm** · Jeder `ref`-Rahmen steht für eine Interaktion. Eine Korrektur führt zurück zur Umsetzung. Ändert sich der Umfang, geht es zur Spezifikation und einer erneuten Freigabe zurück.

![Freigabe der Spezifikation, Tests, Review und menschliche Entscheidung mit zwei Rückwegen.](docs/diagrams/uml/overview-de.svg)

Ersetze nach der Prüfung die PR-Nummer und den vollständigen Commit-Hash im folgenden Beispiel und antworte im **ursprünglichen Issue**.

> @warp I approve the specification in PR #12 at commit &lt;full SHA&gt;.

Eine geänderte Spezifikation braucht eine neue Freigabe. Verwende für Korrekturen denselben Branch, vergleiche den letzten Commit und halte bei fehlenden Nachweisen an. Mit `@warp cancel` im Issue forderst du den Abbruch an. Agenten prüfen dies zwischen Arbeitsschritten. Lokale Prozesse stoppst du mit Strg+C.

## Qualitätsprüfungen

| Regel | Erforderlicher Nachweis |
| --- | --- |
| Q-01 | Mit einem sauberen Git-Arbeitsverzeichnis starten. |
| Q-02 | Unerwartete neue Dateien auch nach einem erfolgreichen Befehl zurückweisen. |
| Q-03 | Den Git-Index auf vorgemerkte Änderungen prüfen, selbst wenn die Arbeitsdatei unverändert aussieht. |
| Q-04 | Geänderten HEAD oder unerwartete Quelländerungen zurückweisen. Reparaturen vor dem nächsten Test prüfen und committen. |
| Q-05 | Für Desktop-Prüfungen einen neuen gültigen LCOV-Bericht verlangen und Fehlercodes erhalten. |
| Q-06 | Den Abschlussbericht mit den gemessenen Bytes abgleichen. Siehe [Qualitätsnachweise](docs/quality-dashboard.md). |
| Q-07 | Die LCOV-Summen für Zeilen und Treffer (`LF` und `LH`) mit den Messungen jedes Eintrags vergleichen. |

### Parallele SDK-Prüfungen

**Aktivitätsdiagramm** · In der [SDK-Matrix](packages/factory_server/lib/src/sdk_matrix.dart) endet der Lauf bei `--preflight` oder einer Versionsabweichung direkt nach dem Versionsvergleich. Mit `--parallel` und getrennten SDK-Installationen prüfen beide Läufe denselben Git-Commit. Der untere Balken wartet auf beide Ergebnisse.

![Die Entscheidung führt zur Bereitschaftsmeldung oder zu zwei parallelen SDK-Prüfungen, die anschließend zusammenlaufen.](docs/diagrams/uml/activity-de.svg)

### Qualität und Reparaturen

Speichere umgeleitete Berichte außerhalb des Arbeitsverzeichnisses. Prüfe fehlende Testsuiten, abgebrochene Prozesse oder geänderte Commits vor einem neuen Versuch. Beachte bei Flutter die verfügbaren Golden-, Barrierefreiheits- und Integrationstests und gib das Zielgerät an. Für Schwellenwerte wie `--min-coverage 80` gilt die ungerundete Quote. Optionale Formatkorrekturen können versionierte Dateien ändern. Prüfe den Diff und starte vom geprüften Commit neu.

### Testabdeckung in Dart prüfen

Drei von vier Zeilen wurden ausgeführt. Zeile 12 lief zweimal und zählt als eine abgedeckte Zeile. Speichere das Beispiel als `$HOME/factory_coverage.dart` und starte es nach der Installation der Abhängigkeiten im Stammverzeichnis des Repositorys.

```dart
import 'package:factory_quality/factory_quality.dart';

void main() {
  const lcov = '''
SF:lib/cart.dart
DA:10,1
DA:11,0
DA:12,2
DA:13,1
LF:4
LH:3
end_of_record
''';
  for (final minimum in [75, 80]) {
    final result = coverageSummary(lcov, minimum);
    print('${result['percent']}% / $minimum% → ${result['passed']}');
  }
}
```

```sh
dart --packages=.dart_tool/package_config.json "$HOME/factory_coverage.dart"
```

Erwartet werden `75.0% / 75% → true` und `75.0% / 80% → false`. Ändere `LH:3` in `LH:4`. Der [LCOV-Parser](packages/factory_quality/lib/src/evidence.dart) weist den widersprüchlichen Bericht zurück. Für den Grenzwert zählen die ungerundeten Messwerte.

[Zum Inhaltsverzeichnis](#inhaltsverzeichnis)

## Dart Workspace prüfen

Führe die Befehle nach der Paketauflösung im Stammverzeichnis aus. Der CLI-Kurztest verwendet einen lokalen Klon und benötigt einen gefüllten Paketcache.

```sh
dart analyze packages
dart tools/check_quality.dart
dart run test:test -r expanded tools/test
dart run packages/factory_cli/test/smoke.dart
(cd apps/factory_dashboard && flutter test --no-pub)
```

Mit installiertem Chrome kannst du in `apps/factory_dashboard` die Widgets über `flutter test --no-pub --platform chrome test/browser_contracts.dart` testen. Für die kompilierte App mit Shelf in drei Browsern gibt es die [Release-Prüfungen](docs/pure-dart-migration.md#compiled-dashboard-checks).

<details>
<summary>Referenzvergleich und Migrationsinventar</summary>

Nach dem [lokalen Web-Build](docs/pure-dart-migration.md#compiled-dashboard-checks) startet `dart run packages/factory_browser/bin/contracts.dart --flutter` die Browserprüfungen. Die Tests legen ein Lesekonto für ein einzelnes Projekt an und prüfen nach der Anmeldung, welche Funktionen verfügbar sind. Ein simulierter Terminalauftrag prüft den Abbruch und das Ausblenden der Ausgabe beim Projektwechsel. Die Tests übertragen eine Aufgabe in den nächsten Sprint, vergleichen den heruntergeladenen Arbeitsauftrag mit der Vorschau, weisen einen beschädigten Bericht zurück und prüfen die Release-Bestätigung. Alle Release-Anfragen werden lokal abgefangen. Es wird nichts veröffentlicht. Die [Wiederherstellungsprobe](docs/windows.md#recovery-without-setup) verwendet temporäre Profile.

Die [Migrationsanleitung](docs/pure-dart-migration.md) trennt die Flutter-Release-Tests von den React-Vergleichen und nennt die noch offenen Plattformprüfungen. Mit [journey-demo](docs/journey-criteria.md#run-a-reviewed-demonstration) prüfst du einen bestätigten Positiv- und Negativfall auf mehreren Runnern.

Die Bereitstellungstests importieren zwei Berichte einer Pi-Emulation. Nach dem Neuladen muss die Abnahme auf echter Hardware weiterhin offen sein. Die Tests prüfen außerdem den Diagnoseexport bei 390 Pixeln Fensterbreite. Bei der [Wiederherstellungsprobe](docs/board-backups.md) muss eine nach der Sicherung erstellte Aufgabe auf dem aktiven Testboard erhalten bleiben.

Der [Testindex](docs/contracts/test-traceability.md) ordnet 358 Python-Methoden konkreten Dart-Tests zu. In der [Tabelle](docs/contracts/test-cases.tsv) kannst du nach Methode oder Testsuite suchen. Mit `dart test tools/test/test_traceability_test.dart` prüfst du die Verweise und Testdeklarationen. Ein eigenes Prüfprotokoll erstellst du mit `dart run tools/compare_test_results.dart BERICHTSORDNER`. Es verknüpft die Eingaben und Erwartungen jedes Falls mit dem Dart-Ergebnis und enthält auch alle 30 Chromium-Szenarien auf beiden Backends. Die [Plattformprüfungen](docs/platform-acceptance.md) sind separat aufgeführt.

Ein Pakettest zeigte, wie sich eine inkompatible Änderung an `factory_core` auf acht Dateien auswirkte und wie der Rückbau mit zwei SDK-Versionen lief. Der Monitoring-Vergleich behandelte geplante Prüfungen, Git-Remotes und Desktop-Hinweise.

Behalte Python 3.12 für die Referenztests. Verwende für `sh start.sh --reference` oder PowerShell `-Reference` ein Testprofil. Der [React-Client](apps/web/README.md) hat einen eigenen Build. Siehe [Browservergleich](apps/web/README.md#dart-browser-checks), [Checkout-Tests](tests/test_quality_checkout.py) und [Abdeckungsbeispiele](tests/test_evidence.py). Die strenge Inventarprüfung meldet absichtlich einen Fehler, solange Quellen der früheren Laufzeiten vorhanden sind.

```bash
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m unittest discover -s tests -v
(cd apps/web && npm ci && npm run build)
dart tools/migration_audit.dart --require-dart-only
```

</details>

## Testnachweise

Filtere unter **Läufe** nach Projekt, Commit-Anfang und Status. Die Änderung der Testabdeckung bezieht sich auf den vorherigen Lauf desselben Projekts, auch wenn ihn der Filter ausblendet. Trenne gemessene Ergebnisse von offenen Prüfungen in deinen Notizen.

1. Erstelle mit `dart run tools/candidate.dart --out ../candidate` aus einem sauberen Arbeitsverzeichnis einen Build in einem neuen Ordner.
2. Erzeuge mit `factory release verify ../candidate --template ../acceptance.json` die Checkliste. Halte tatsächlich beobachtete Ergebnisse für Plattformen, Browser, Geräte und Integrationen fest.
3. Prüfe die Nachweise mit `factory release verify ../candidate --evidence ../acceptance.json --require-ready`. Kläre offene Punkte und hole die Release-Entscheidung ein. Der Prüfbefehl veröffentlicht keine Artefakte.

## Häufige Fragen

**Brauche ich Docker, Python oder n8n?**

Für die [lokale Web-App](#schnellstart) reichen Git, Flutter und Dart. Mit Docker und dem [fertigen Paket](#fertiges-docker-paket) brauchst du nichts davon. Mit [Docker Compose](#docker-compose-unter-linux) kannst du den Dienst in einem Container betreiben. Python brauchst du nur für die Referenz-Engine. Mit [n8n](#automatisierung-mit-n8n) kannst du Abläufe zeitgesteuert ausführen.

**Wie melde ich mich zum ersten Mal an?**

Du musst [nichts vorbereiten](#anmeldung-mit-github). Öffne das Dashboard und wähle **Mit GitHub anmelden**. Das [Video](docs/videos/github-login-de.mp4) zeigt alle Schritte. Wer sich auf einem leeren Profil zuerst anmeldet, wird dort Administrator. Ein vorhandenes Passwort-Konto verknüpfst du vorher [im Terminal](docs/github-login.md#existing-profiles).

**Kann ich offline arbeiten?**

`--offline` überspringt die Aktualisierung der Pilotprojekte über GitHub. Beim ersten oder erneuten Build kann der Starter trotzdem Abhängigkeiten herunterladen. Für einen Rechner ohne SDK kannst du vorab mit Internetzugang ein [portables Paket](infrastructure/portable/README.md) für das Zielsystem und dessen Architektur bauen.

**Wo liegen mein Board und meine Konten?**

Beim Schnellstart liegt `board.sqlite3` in `$HOME/.softwarefactory-dart-trial`. Die [Windows-App](#natives-windows-x64) verwendet standardmäßig `%LOCALAPPDATA%\SoftwareFactory-Dart`, sofern `FACTORY_STATE` keinen anderen Ordner vorgibt. [Compose](#volumes-und-datensicherung) bindet das Volume `dart-board` unter `/data` ein. Stoppe vor einem Versionswechsel alle schreibenden Prozesse und sichere das gesamte Profil oder Volume.

**Kostet das etwas?**

Die Software Factory ist quelloffen und kostet nichts. Ein eigenes n8n und das lokale Modell verursachen keine API-Kosten. Du zahlst nur für Dienste, die du selbst dazunimmst: Anthropic für [Agentenläufe](#agentenläufe-mit-claude-code) oder einen Tarif bei [n8n Cloud](#n8n-cloud-verbinden).

**Brauche ich ein KI-Konto?**

Nein. Board, Prüfungen, Suche und die Prüfungen über n8n funktionieren ohne KI. Die [Issue-Entwürfe](#issue-entwürfe-mit-lokalem-modell) nutzen ein Modell auf deinem eigenen Rechner. Nur [Agentenläufe](#agentenläufe-mit-claude-code) brauchen einen API-Schlüssel von Anthropic.

**Geht das auch mit Projekten ohne Flutter?**

Projektübersicht, Prüfungen und Agentenläufe sind für Flutter und Dart gemacht. Agentenläufe für andere Projekte sind [derzeit nicht geplant](ROADMAP.md).

**Können n8n oder die KI meinen Code ändern?**

n8n kann es nicht. Ein Agentenlauf arbeitet an einer Kopie und übergibt dir einen neuen Branch. Deine offenen Dateien, der aktuelle Branch und `main` bleiben, wie sie sind.

**Kann ich mein Abo bei n8n Cloud nutzen?**

Ja. [Verbinde es über einen Tunnel](#n8n-cloud-verbinden). Die Vorlagen für ein eigenes n8n verwenden eine interne Adresse, die n8n Cloud nicht erreicht. Importiere deshalb `factory-cloud.json`.

**Kann n8n direkt auf die Windows-App zugreifen?**

Die native App kommuniziert über eine private Verbindung mit der Engine. Starte für n8n einen separaten [Webdienst](#web-und-windows) mit eigenem Profil. Im gemeinsamen Compose-Netz erreichst du ihn unter `http://dashboard:8765`. Im n8n-Container verweist `localhost` auf n8n selbst.

## Fehlerhilfe

[Installation](#probleme-bei-der-installation) · [Start](#probleme-beim-start) · [Betrieb](#probleme-im-betrieb) · [English](#troubleshooting)

### Probleme bei der Installation

| Symptom | So gehst du vor |
| --- | --- |
| `dart` oder `flutter` wird nicht gefunden | Prüfe im Terminal `flutter --version` und `dart --version`. Ergänze den Ordner `bin` des Flutter SDK im `PATH`, öffne ein neues Terminal und vergleiche beide Versionen mit dem [Schnellstart](#schnellstart). |
| `Flutter workspace unavailable` | Führe im Stammverzeichnis des Repositorys mit Internetzugang `flutter pub get --enforce-lockfile` aus. Lies den ersten Paketfehler und prüfe, ob SDK und eingecheckte Lockdatei zum Projektstand passen. Behalte die Lockdatei bei. |
| Compose findet `factory-migration` nicht | [compose.dart.yaml](compose.dart.yaml) verwendet ausschließlich ein lokales Image. Prüfe mit `docker image ls factory-migration`, ob der Tag zu `FACTORY_ARCH` (`amd64` oder `arm64`) passt. Wiederhole den [Image-Build](#docker-compose-unter-linux) auf dem Docker-Host. |
| Windows meldet eine fehlende DLL | Entpacke das gesamte ZIP. Lass die EXE, die DLLs und die Ordner `data` und `engine` zusammen. Fehlt die Visual-C++-Laufzeit, folge der [Windows-Anleitung](docs/windows.md). |

### Probleme beim Start

Prüfe die Web-App direkt auf dem Server. Ersetze `8765`, falls der Starter einen anderen Port anzeigt.

```sh
curl -q --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8765/api/health
```

Die Antwort `{"status":"ok"}` bestätigt, dass die API erreichbar ist. Bleibt die Seite leer, prüfe als Nächstes die Browseradresse und das verwendete Paket. Die native Windows-App hat keinen HTTP-Endpunkt.

| Symptom | So gehst du vor |
| --- | --- |
| Verbindung abgelehnt oder Container meldet `unhealthy` | Prüfe im Terminal, ob der Build abgebrochen ist. Nutze bei Compose `docker compose -f compose.dart.yaml ps` und `docker compose -f compose.dart.yaml logs --tail=50 dashboard`. Beim Pi-Paket hilft `./pi status` auf dem Pi. |
| `Address already in use` | Prüfe, ob der gewünschte Dienst bereits läuft. Für einen getrennten Test ergänze den Startbefehl aus dem [Schnellstart](#schnellstart) um `--ephemeral` und wähle ein eigenes Datenverzeichnis. Öffne die angezeigte Adresse. Lass dabei `--port` weg. |
| `Multiple databases found` oder unerwartet leeres Board | Stoppe den Starter. Suche den gewünschten Ordner mit `board.sqlite3` und übergib ihn mit `--state`. Diese Option hat Vorrang vor `FACTORY_STATE`. Prüfe bei Compose Projekt und Volume, bevor du Konten anlegst. |
| Die API antwortet, aber die Seite bleibt leer oder veraltet | Öffne die beim Start angezeigte Adresse und lade die Seite neu. Stoppe nach lokalen Quellcodeänderungen den Starter und ergänze denselben Befehl um `--rebuild`. Prüfe beim Zugriff von einem anderen Rechner den [SSH-Tunnel](#zugriff-auf-den-raspberry-pi). |

### Probleme im Betrieb

| Symptom | So gehst du vor |
| --- | --- |
| Die Anmeldung meldet ein Problem mit der GitHub-Client-ID | Falls du `FACTORY_GITHUB_CLIENT_ID` gesetzt hast, prüfe den Wert und aktiviere **Device Flow** in deiner [GitHub App](#anmeldung-mit-github). Oder entferne die Variable, dann gilt die enthaltene App. Starte danach den Server neu. Versionen vor rc.15 brauchen eine eigene Client-ID. |
| Dieses Profil hat bereits ein lokales Konto | [Verknüpfe das Konto](docs/github-login.md#existing-profiles) einmalig im Terminal. |
| Nach der Anmeldung fehlt ein Repository | Öffne **Projekte → GitHub-Sync** und wiederhole die Suche. Das Flutter-Repository muss deinem Konto gehören und darf kein Fork sein. Für private Repositories installierst du die GitHub App und wählst sie aus. |
| Die Anmeldung erscheint erneut | [Sitzungen enden nach acht Stunden](#sitzungsdauer) und bei einem Neustart des Servers. Kopiere ungespeicherte Eingaben vor der erneuten Anmeldung. |
| Eine Karte hat sich vor dem Speichern geändert | Öffne bei [gleichzeitigen Änderungen](#gleichzeitige-änderungen) die Karte erneut, vergleiche die aktuelle Fassung und übernimm gezielt deine Änderungen. |
| Die Sprache springt zurück | Prüfe den Browserspeicher für genau diese Adresse und diesen Port oder die Schreibrechte für die [Windows-Einstellungsdatei](#sprache-und-design). Lass die Board-Datenbank unverändert. |
| Repository wird nicht erkannt | Vergleiche Git-Remote, Projektordner, Manifest und Projektschlüssel mit [projects.yaml](config/projects.yaml). |
| GitHub oder Suche bleibt leer | Prüfe Projektberechtigungen, Serverfreigabe und indizierten Commit. Nutzt der Dienst die GitHub CLI, führe unter seinem Benutzerkonto `gh auth status` aus. |
| n8n meldet HTTP 403 | Prüfe Dienstadresse, freigegebenes Projekt und [Header Auth](docs/n8n.md). Der Header `X-Factory-Automation` enthält den Schlüssel. **Projekte → Automatisierung** zeigt abgelehnte Anrufe und erstellt einen neuen Schlüssel. |
| n8n meldet Erfolg, das Ergebnis lautet aber `blocked` | Öffne **Projekte → Automatisierung**. Vergleiche Pfad, Branch und Commit des gespeicherten Ergebnisses mit der Arbeitskopie. Ohne den [Flutter-Container](docs/project-overview.md#flutter-checks-in-docker) enthält das Image kein Flutter. Für neue Läufe siehe [automatische Flutter-Prüfungen](#automatische-flutter-prüfungen). |
| Die Prüfung der Testabdeckung blockiert | Kontrolliere `git status --short` sowie Zeitstempel und Summen in LCOV. Schreibe Berichte außerhalb des Projekts und [wiederhole die Prüfung](#testabdeckung-in-dart-prüfen). |
| Wiederherstellung oder Upgrade scheitert | Stoppe den neuen Prozess. Bewahre beide Kopien auf und teste die ursprüngliche Version mit einem getrennten Backup. Prüfe vor dem Wechsel Konten, Karten und Berichte. Lass bei `down` die Option `-v` weg, damit [Volumes erhalten bleiben](#volumes-und-datensicherung). |

**Problem noch offen?** Nenne im Issue Betriebssystem, Architektur, Installationsart, Version oder Commit, die erste Fehlermeldung und das Ergebnis der API-Prüfung. Entferne Passwörter, Tokens, Cookies und private Pfade aus den Protokollen.

[Zum Inhaltsverzeichnis](#inhaltsverzeichnis) · [Roadmap](ROADMAP.md) · [Mitwirkende](#contributors-) · [Änderungsprotokoll](CHANGELOG.md)

---

## Contributors ✨

Jonas Ermert directs the project. OpenAI Codex is an AI coding assistant. The [All Contributors key](https://allcontributors.org/emoji-key/) explains the roles below. Read [how to contribute](CONTRIBUTING.md) and [how to report a vulnerability](SECURITY.md).

Jonas Ermert leitet das Projekt. OpenAI Codex unterstützt als KI-Assistent bei Entwicklung, Tests und Dokumentation. Der [Rollenschlüssel](https://allcontributors.org/emoji-key/) erklärt die Beiträge. Lies vorher, [wie du mitmachen](CONTRIBUTING.md#deutsch) und [eine Sicherheitslücke melden](SECURITY.md#deutsch) kannst.

<!-- ALL-CONTRIBUTORS-LIST:START - Do not remove or modify this section -->
<!-- prettier-ignore-start -->
<!-- markdownlint-disable -->
<table>
  <tbody>
    <tr>
      <td align="center" valign="top" width="50%"><a href="https://github.com/jonasermert"><img src="https://avatars.githubusercontent.com/u/1409808?v=4&size=72" width="72px" height="72px" alt="Jonas Ermert"/><br /><sub><b>Jonas Ermert</b></sub></a><br /><a href="#ideas-jonasermert" title="Ideas, Planning, & Feedback">🤔</a> <a href="#projectManagement-jonasermert" title="Project Management">📆</a> <a href="#maintenance-jonasermert" title="Maintenance">🚧</a></td>
      <td align="center" valign="top" width="50%"><a href="https://github.com/codex"><img src="https://avatars.githubusercontent.com/u/267193182?v=4&size=72" width="72px" height="72px" alt="OpenAI Codex"/><br /><sub><b>OpenAI Codex</b></sub></a><br /><a href="https://github.com/codex" title="Code">💻</a> <a href="https://github.com/codex" title="Tests">⚠️</a> <a href="https://github.com/codex" title="Documentation">📖</a></td>
    </tr>
  </tbody>
</table>

<!-- markdownlint-restore -->
<!-- prettier-ignore-end -->

<!-- ALL-CONTRIBUTORS-LIST:END -->

## License · Lizenz

Copyright 2026 Jonas Ermert. Software Factory is available under the [Apache License 2.0](LICENSE). You may use, change and share it, including commercially, if you keep the license and mark your changes. Material from other projects keeps its own terms, listed in the [third-party notices](THIRD_PARTY_NOTICES.md).

Die Software Factory steht unter der [Apache-Lizenz 2.0](LICENSE). Du darfst sie nutzen, ändern und weitergeben, auch kommerziell, wenn du die Lizenz beilegst und Änderungen kennzeichnest. Für Teile aus anderen Projekten gelten die Bedingungen in den [Hinweisen zu Drittanbietern](THIRD_PARTY_NOTICES.md). Verbindlich ist der englische Lizenztext.

## Project history and attribution · Herkunft und Beiträge

Jonas Ermert directs the project and makes release decisions. [OpenAI Codex](https://github.com/codex) contributed code, tests and documentation, including the Pure Dart migration, the LCOV consistency checks, the account refresh fix and the English migration.

The [closeout report](docs/closeout/2026-12-20.md) distinguishes completed objectives from deferred work. Review the [changelog](CHANGELOG.md) for later changes. A closed issue alone does not authorize a release.

Software Factory builds on [Warp Factory Examples](https://github.com/warpdotdev/warp-factory-examples), particularly [Product Change Implementation](https://github.com/warpdotdev/warp-factory-examples/tree/main/examples/product-change-implementation) and [SDLC Issue to PR](https://github.com/warpdotdev/warp-factory-examples/tree/main/examples/sdlc-issue-to-pr). See the [third-party notices](THIRD_PARTY_NOTICES.md).

Jonas Ermert entscheidet über Veröffentlichungen. Codex hat unter anderem an Dart-Migration, LCOV-Prüfungen, Kontoaktualisierung und Sprachunterstützung mitgewirkt. Der [Abschlussbericht](docs/closeout/2026-12-20.md) und das [Änderungsprotokoll](CHANGELOG.md) dokumentieren Ergebnisse und offene Punkte. Ein geschlossenes Issue ist keine Release-Freigabe. Grundlage sind die oben verlinkten Warp-Beispiele. Beachte die [Hinweise zu Drittanbietern](THIRD_PARTY_NOTICES.md).

[Nach oben](#software-factory) · [Back to top](#software-factory) · [Local status](http://127.0.0.1:8765/status) · [Status guide](docs/status.md)
