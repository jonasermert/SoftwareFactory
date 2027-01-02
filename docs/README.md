# Guides

**[Full guide in English](manual.md#english) · [Handbuch auf Deutsch](manual.md#deutsch)**

The full guide includes [architecture diagrams](manual.md#architecture), [dashboard mockups](manual.md#wireframes-and-ui-mockups) and [n8n workflows](manual.md#n8n-automation).

Start with the [main README](../README.md). This page lists the guides by what you want to do. Labels in the dashboard may be shown in German, depending on your language. The [roadmap](ROADMAP.md) shows what is planned next.

## Get started

| I want to … | Guide |
|---|---|
| sign in with GitHub | [GitHub sign-in](projects/github-login.md) |
| connect or clone a project, on my computer or with Docker | [Project overview](projects/project-overview.md) |
| find out why something is missing | [Setup check and setup guide](projects/setup-check.md) |
| create my first work order | [First work order](projects/first-run.md) |
| use the Windows app | [Windows](platforms/windows.md) · [Checklist for a Windows PC (German)](platforms/windows-checkliste.md) |

## Plan work

| I want to … | Guide |
|---|---|
| turn a GitHub issue into a card | [Issue links](projects/issue-links.md) |
| make a card wait for another | [Dependencies](automation/task-dependencies.md) |
| plan a sprint | [Milestones](projects/milestones.md) |
| save my own list | [Personal views](projects/board-views.md) |
| describe a change so that it can be tested | [Work orders](projects/work-orders.md) · [Plan preview](projects/order-plan.md) |
| have an order approved | [Approval center](projects/approvals.md) |
| let an AI agent carry out an order | [Agent runs](automation/agent-runs.md) |
| run checks for approved orders or use a second computer | [Operations](operations.md) |

## Check projects

| I want to … | Guide |
|---|---|
| run checks on a schedule | [Monitoring](delivery/monitoring.md) |
| find the cause of an error | [Diagnosis](testing/diagnostics.md) · [Repair suggestions](testing/repair-bench.md) |
| compare projects | [Quality dashboard](delivery/quality-dashboard.md) |
| find unreliable tests | [Factory Bench](testing/factory-bench.md) · [Benchmark Center](testing/benchmark-center.md) |
| update packages | [Packages](projects/dependency-manager.md) · [Security](delivery/security-center.md) |
| build and publish a version | [Release manager](delivery/release-manager.md) |
| use the terminal in the dashboard | [Project terminal](projects/project-terminal.md) |
| check a project without the dashboard | [Local Flutter project](platforms/local-flutter.md) |

## Connect and run

| I want to … | Guide |
|---|---|
| start n8n workflows | [n8n](automation/n8n.md) · [n8n Cloud](automation/n8n-cloud.md) · [Issue drafts with a local AI model](automation/n8n-local-model.md) |
| back up or restore the board | [Board backup](projects/board-backups.md) |
| see whether everything is running | [System status](status.md) |
| practice with a second person | [Practice manual](handbook.md) |

## Behind the scenes

These pages are not needed for daily use. They document how Software Factory was built and which experiments exist. Many describe a single test and its limits. Some parts were translated automatically.

Numbers of issues and pull requests in these pages, in the change log and in the app belong to the private repository in which Software Factory was built. They do not match the issues here. Test records mentioned without a link stayed there as well.

| Area | Pages |
|---|---|
| History | [Changes](CHANGELOG.md) · [Closeout report](closeout/2026-12-20.md) |
| Move to Dart | [Migration](architecture/pure-dart-migration.md) · [Evidence](architecture/pure-dart-progress.md) |
| Features by phase | [Phases 52–70](history/phases/), for example [Assignments](history/phases/phase-68.md) |
| Experiments | [Overview of phases 221–500](testing/lab-coverage.md) with [lab guides](history/labs/) and [case studies](history/cases/) · [Evidence overview](delivery/evidence-overview.md) |
| Acceptance | [Web and Windows](platforms/platform-acceptance.md) · [Local web](delivery/local-acceptance.md) |

## Find code and tests

| Area | Source | Tests |
| --- | --- | --- |
| Web dashboard · Jaspr | [App entry point](../apps/factory_dashboard/web/main.dart) · [Features](../apps/factory_dashboard/lib/) | [Component tests](../apps/factory_dashboard/test/) · [Browser tests](../packages/factory_browser/test/) |
| Windows dashboard · Flutter | [Features](../apps/factory_windows/lib/dashboard/) | [Widget tests](../apps/factory_windows/test/) |
| Server | [Server modules](../packages/factory_server/lib/src/) | [Server tests](../packages/factory_server/test/) |
| Reports | [Report generators](../extensions/factory_reports/lib/src/) | [Report tests](../extensions/factory_reports/test/) |
| Tools | [Checks](../tools/checks/) · [Containers](../tools/containers/) · [Releases](../tools/release/) · [Web](../tools/web/) · [Windows](../tools/windows/) · [Raspberry Pi](../tools/pi/) | [Tool tests](../tools/test/) |

For CLI commands, run `factory help` or see the [operator guide](manual.md#dart-operator-cli).
