# Agent runs

An agent run hands a stored [work order](work-orders.md) to Claude Code. Claude Code works on a copy of your project in a closed container. A second container tests the change. You get a branch and can turn it into a draft pull request.

You need the [Docker installation](project-overview.md), a connected Flutter project, an Anthropic API key and an administrator account. API usage is billed by Anthropic.

## Set up

Put the key into a file named `.env` next to the Compose file:

```sh
ANTHROPIC_API_KEY=YOUR_KEY
```

`.env` is ignored by Git in this repository. Keep it out of backups that others can read. Then build both images and start:

```sh
docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml build flutter
docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml build
docker compose -f compose.yaml -f compose.flutter.yaml -f compose.agent.yaml up -d --wait
```

In a checkout of this repository, use `compose.dart.yaml` in place of `compose.yaml`. Name all files in every later command. The first build downloads Flutter and Claude Code. The images need about 3 GB. Each run may use up to 6 GB of memory.

The run uses `claude-opus-5-6`. This model needs an Anthropic organization with 30 days of data retention.

## Run an order

1. Open the card, choose **Work order** and export a version.
2. Open the work order again and select that version.
3. Enter a cost limit and choose **Start agent**.
4. Read the output and the check results. Compare the branch with the command shown.
5. Choose **Create draft pull request** if you want the change on GitHub. This is a separate step with its own confirmation.

```mermaid
flowchart LR
  O["Work order"] --> A["Agent container<br/>writes the change"]
  A --> C["Check container<br/>analyze and test"]
  C -->|"failed, up to 3 attempts"| A
  C -->|passed| B["Local branch"]
  B -->|"your click"| P["Draft pull request"]
```

If the checks still fail after the third attempt, the branch stays in your project for you to continue. Your open files, the current branch and `main` never change. Merging is always up to you.

## What the agent can reach

| | Agent container | Check container |
|---|---|---|
| Project | a copy at the commit of the order, without Git history | a copy with the change |
| Board, reports, GitHub sign-in, other projects | no | no |
| API key | no, only a token for this run | no |
| Internet | Anthropic through the gateway and `pub.dev` | `pub.dev` |
| After the run | container and files are discarded | container and files are discarded |

The gateway is the only way out. It holds the key, allows one model and refuses server tools such as web search.

Files that Git tracks are part of the copy. Do not commit secrets, because the agent can read them and send them to Anthropic.

A run is refused if it changes `.github`, `.gitattributes`, `.gitmodules`, symbolic links or submodules. These decide what runs on GitHub or on your computer. Read changes to build files such as `android/` and `ios/` with the same care. They run when you build the app.

## Costs

The gateway counts tokens at list price and stops a run before the next answer could exceed the limit. An answer that was interrupted is estimated. The invoice from Anthropic is what counts.

Runs are booked in **Operations → Budgets** in US dollars. A project limit in US dollars there applies to agent runs as well. The full limit is reserved while a run is active.

## Draft pull requests

You must be signed in with GitHub. The [GitHub App](github-login.md) needs write access to **Contents** and **Pull requests**, and GitHub must already know the commit of the order. Software Factory pushes the one new branch and opens a draft. It never merges and never overwrites a branch.

## If something goes wrong

| Message | What to do |
|---|---|
| The agent containers do not answer | `docker compose … ps` shows which container is missing. Start it again with `up -d --wait`. |
| The gateway has no API key | Check `.env` and run `up -d --wait` again. |
| Claude Code ended with an error | Open **Output**. A wrong key or missing credit is shown there. |
| Stopped at the cost limit | A change that was already written is on the branch, without complete checks. |
| The order has changed | Export a new version of the order. |
