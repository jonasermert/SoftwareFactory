# Agent runs

An agent run hands a stored [work order](../projects/work-orders.md) to Claude Code. Claude Code works on a copy of your project in a closed container. A second container tests the change. You get a branch and can turn it into a draft pull request.

You need the [Docker installation](../projects/project-overview.md), a connected Flutter project, an administrator account and one of these:

- **An Anthropic API key.** It can be your own, connected in your profile, or one that the operator sets for the whole server. Anthropic bills the usage to the owner of the key.
- **A [local model](#use-a-local-model)** on your own computer. It needs no key and costs nothing, but only suits small orders.

## Set up

Build both images and start:

```sh
docker compose -f compose/compose.yaml -f compose/compose.flutter.yaml -f compose/compose.agent.yaml build flutter
docker compose -f compose/compose.yaml -f compose/compose.flutter.yaml -f compose/compose.agent.yaml build
docker compose -f compose/compose.yaml -f compose/compose.flutter.yaml -f compose/compose.agent.yaml up -d --wait
```

In a checkout of this repository, use `compose/compose.dart.yaml` in place of `compose/compose.yaml`. Name all files in every later command. The first build downloads Flutter and Claude Code. The images need about 3 GB. Each run may use up to 6 GB of memory.

With a key, the run uses `claude-opus-5-6`. This model needs an Anthropic organization with 30 days of data retention.

## Connect your own key

1. Create a separate key with a spending limit at [Anthropic](https://platform.claude.com/settings/keys).
2. Open **My account → Profile → Anthropic API** and choose **Connect Anthropic**.
3. Paste the key and choose **Check and connect**.

The server asks Anthropic for the description of the model. That shows whether the key works and sends no model request. A key that is refused is not saved.

**Disconnect** deletes the key here and stops your running agent. The key stays valid until you delete it at Anthropic.

You have to connect again after your local password changes, after your account is linked to another GitHub user, or after the `agent-control` volume is deleted. This way nobody who takes over an account gets its key.

### Where the key is

The key is stored encrypted with AES-256-GCM in `anthropic-connections.json` in the board folder. The secret that opens it is in the separate `agent-control` volume. Board backups contain neither. The dashboard, logs and the audit log never show the key. During a run, the gateway holds it in memory.

Whoever controls the server or Docker can reach both parts and could read the key. Only connect a key on a server whose operator you trust.

## Set a key for the server

This is optional. Every administrator can then start runs that the owner of this key pays for. Put it into a file named `.env` in the directory where you run Docker Compose and run `up -d --wait` again:

```sh
ANTHROPIC_API_KEY=YOUR_KEY
```

`.env` is ignored by Git in this repository. Keep it out of backups that others can read.

## Use a local model

Claude Code can work with an open model on your own computer. Nothing the agent reads goes to Anthropic, and there is no cost limit because nothing is billed. The containers, checks and refusals are the same as with a key.

You need a model server with the Anthropic Messages API, such as [Ollama](https://docs.ollama.com/integrations/claude-code), and enough memory for the model in addition to the agent containers. In the test, Qwen 3.5 9B took about 9 GB and gpt-oss 20B about 12 GB.

1. Install [Ollama](https://ollama.com/download) on the computer that runs Docker. Outside Docker it can use the graphics chip of a Mac.
2. Download a model, for example:

   ```sh
   ollama pull qwen3.5:9b
   ```

3. Raise the context length to 64000 in the settings of Ollama, or start it with `OLLAMA_CONTEXT_LENGTH=64000 ollama serve`. The [default is often 4,000 tokens](https://docs.ollama.com/context-length). That is too little, because Claude Code already needs about 6,000 before it reads a file. `ollama ps` shows the value in use.
4. Add the name of the model to `.env` in the directory where you run Docker Compose and run `up -d --wait` again:

   ```sh
   AGENT_LOCAL_MODEL=qwen3.5:9b
   ```

5. Open the work order and choose **Local model · free**. Without a key it is already selected.

`AGENT_LOCAL_URL` selects another server. It defaults to `http://host.docker.internal:11434`. With Docker on Linux, Ollama has to listen on the Docker network, for example with `OLLAMA_HOST=172.17.0.1`. Ollama has no login, so do not open it to other networks.

A run never switches between the local model and a key. If the model server is off, the run fails.

### What to expect

On 30 December 2026, three small orders ran in a Flutter sample project with the real Claude Code, the gateway, the agent and the checks. Hidden tests, written before the runs, then checked the result. There was no graphics card, only four CPU cores, and the context length was 40,960 tokens. Qwen ran in Ollama 0.40.26, gpt-oss directly in the llama.cpp server that Ollama contains.

| Order | Qwen 3.5 9B | gpt-oss 20B |
|---|---|---|
| Fix a wrong total and the format of negative amounts | passed in 15 minutes | passed in 16 minutes |
| Add a function that sums amounts per category and month | passed in 17 minutes | passed in 22 minutes |
| Add filter chips and a hint to a page | stopped after 90 minutes, the filter worked the wrong way round and the last version did not compile | stopped after 90 minutes, the code did not compile |

All four successful runs needed one attempt. Six runs are too few for a success rate, but the pattern is clear: use a local model for one function or one bug, not for work on the interface.

- Keep orders small and name the exact functions, texts and values you expect.
- Read the change. Passing checks only prove what the tests cover.
- Long orders can exceed the context of the model. It then forgets the beginning.
- With a graphics chip, runs should be much faster. This was not measured.

The first runs exposed the hang that is fixed now. Only the last two Qwen runs used the finished gateway. The agent and the checks ran without Docker, so the new settings in `compose/compose.agent.yaml` have only been checked as configuration.

## Run an order

1. Open the card, choose **Work order** and export a version.
2. Open the work order again and select that version.
3. Check whose key pays, enter a cost limit and choose **Start agent**. A local model has no limit.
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
| Internet | the model through the gateway and `pub.dev` | `pub.dev` |
| After the run | container and files are discarded | container and files are discarded |

The gateway is the only way out. It holds the key of the server, gets a personal key only for the length of a run, allows one model and refuses server tools such as web search.

Files that Git tracks are part of the copy. Do not commit secrets, because the agent can read them and send them to the model.

A run is refused if it changes `.github`, `.gitattributes`, `.gitmodules`, symbolic links or submodules. These decide what runs on GitHub or on your computer. Read changes to build files such as `android/` and `ios/` with the same care. They run when you build the app.

## Costs

A run uses exactly one key, and you see which one before you confirm. With both keys available, yours is selected first. Only you can start runs with your key. If it is missing or refused, the run fails. It never switches to the key of the server or the other way round. The run and the audit log record which kind of key was used.

The gateway counts tokens at list price and stops a run before the next answer could exceed the limit. An answer that was interrupted is estimated. The invoice from Anthropic is what counts.

Runs are booked in **Operations → Budgets** in US dollars. A project limit in US dollars there applies to agent runs as well. The full limit is reserved while a run is active.

## Draft pull requests

You must be signed in with GitHub. The [GitHub App](../projects/github-login.md) needs write access to **Contents** and **Pull requests**, and GitHub must already know the commit of the order. Software Factory pushes the one new branch and opens a draft. It never merges and never overwrites a branch.

## If something goes wrong

| Message | What to do |
|---|---|
| The agent containers do not answer | `docker compose … ps` shows which container is missing. Start it again with `up -d --wait`. |
| The server has no API key | Connect your own key, or check `.env` and run `up -d --wait` again. |
| Your Anthropic key is missing | Connect it again in your profile. |
| The local model does not answer | Start the model server. Check `AGENT_LOCAL_MODEL` and `AGENT_LOCAL_URL` in `.env`, then run `up -d --wait` again. |
| The gateway is too old for this choice | Build the agent image again and run `up -d --wait`. |
| Claude Code ended with an error | Open **Output**. A wrong key, missing credit or a local model that was not downloaded is shown there. |
| Stopped at the cost limit | A change that was already written is on the branch, without complete checks. |
| The order has changed | Export a new version of the order. |
