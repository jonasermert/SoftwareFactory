# Guides

Start with the [main README](../README.md). This page lists the guides by what you want to do. Labels in the dashboard may be shown in German, depending on your language. The [roadmap](../ROADMAP.md) shows what is planned next.

## Get started

| I want to … | Guide |
|---|---|
| sign in with GitHub | [GitHub sign-in](github-login.md) |
| connect or clone a project, on my computer or with Docker | [Project overview](project-overview.md) |
| find out why something is missing | [Setup check and setup guide](setup-check.md) |
| create my first work order | [First work order](first-run.md) |
| use the Windows app | [Windows](windows.md) · [Checklist for a Windows PC (German)](windows-checkliste.md) |

## Plan work

| I want to … | Guide |
|---|---|
| turn a GitHub issue into a card | [Issue links](issue-links.md) |
| make a card wait for another | [Dependencies](task-dependencies.md) |
| plan a sprint | [Milestones](milestones.md) |
| save my own list | [Personal views](board-views.md) |
| describe a change so that it can be tested | [Work orders](work-orders.md) · [Plan preview](order-plan.md) |
| have an order approved | [Approval center](approvals.md) |
| let an AI agent carry out an order | [Agent runs](agent-runs.md) |
| run checks for approved orders or use a second computer | [Operations](operations.md) |

## Check projects

| I want to … | Guide |
|---|---|
| run checks on a schedule | [Monitoring](monitoring.md) |
| find the cause of an error | [Diagnosis](diagnostics.md) · [Repair suggestions](repair-bench.md) |
| compare projects | [Quality dashboard](quality-dashboard.md) |
| find unreliable tests | [Factory Bench](factory-bench.md) · [Benchmark Center](benchmark-center.md) |
| update packages | [Packages](dependency-manager.md) · [Security](security-center.md) |
| build and publish a version | [Release manager](release-manager.md) |
| use the terminal in the dashboard | [Project terminal](project-terminal.md) |
| check a project without the dashboard | [Local Flutter project](local-flutter.md) |

## Connect and run

| I want to … | Guide |
|---|---|
| start n8n workflows | [n8n](n8n.md) · [n8n Cloud](n8n-cloud.md) · [Issue drafts with a local AI model](n8n-local-model.md) |
| back up or restore the board | [Board backup](board-backups.md) |
| see whether everything is running | [System status](status.md) |
| practice with a second person | [Practice manual](handbook.md) |

## Behind the scenes

These pages are not needed for daily use. They document how Software Factory was built and which experiments exist. Many describe a single test and its limits. Some parts were translated automatically.

Numbers of issues and pull requests in these pages, in the change log and in the app belong to the private repository in which Software Factory was built. They do not match the issues here. Test records mentioned without a link stayed there as well.

| Area | Pages |
|---|---|
| History | [Changes](../CHANGELOG.md) · [Closeout report](closeout/2026-12-20.md) |
| Move to Dart | [Migration](pure-dart-migration.md) · [Evidence](pure-dart-progress.md) |
| Features by phase | `phase-52.md` to `phase-70.md`, for example [Assignments](phase-68.md) |
| Experiments | [Overview of phases 221–500](lab-coverage.md) with `lab-*.md` and `cases-*.md` · [Evidence overview](evidence-overview.md) |
| Acceptance | [Web and Windows](platform-acceptance.md) · [Local web](local-acceptance.md) |

Every other file in this folder covers one `factory` command. Run `factory help` for the list of commands.
