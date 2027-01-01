# Issue drafts with a local AI model

[issue-drafts.json](../../infrastructure/n8n/examples/issue-drafts.json) reads new issues from GitHub and lets an AI model on your own computer prepare them. For each issue you get a chat message with:

- the kind: bug, feature, docs or question
- a suggested urgency: high, normal or low
- a summary, a goal and up to three checks for the finished work
- facts that are missing in the issue

The workflow only reads from GitHub. It does not write to the board, label issues or answer anyone. You read the draft and decide.

## What you need

- Your own n8n from the [setup guide](n8n.md). n8n Cloud cannot reach a model on your computer. Do not make Ollama public for it, because Ollama has no login.
- About 3 GB of disk space for the model and 5 GB of free memory.
- An incoming webhook of Slack or Mattermost. Discord expects `content` instead of `text`.

You need no API key, and a run costs nothing except electricity.

## Set it up

1. Choose a reviewed [Ollama image](https://hub.docker.com/r/ollama/ollama/tags) and start it next to n8n. Use the `N8N_IMAGE` and `N8N_ENCRYPTION_KEY` you already have.

   ```sh
   export OLLAMA_IMAGE=ollama/ollama:0.40.26
   docker compose -f compose/compose.dart.yaml -f compose/compose.n8n.yaml -f compose/compose.ollama.yaml --profile automation up -d --wait
   ```

2. Download the model once:

   ```sh
   docker compose -f compose/compose.dart.yaml -f compose/compose.n8n.yaml -f compose/compose.ollama.yaml --profile automation exec ollama ollama pull qwen3:4b-instruct
   ```

3. Import `issue-drafts.json` in n8n and open **Your settings**.

   | Field | Value |
   |---|---|
   | `repository` | Your repository as `owner/name` |
   | `ollama` | `http://ollama:11434` for the container above |
   | `model` | `qwen3:4b-instruct` or another model you have pulled |
   | `language` | Language of the drafts, for example `German` |
   | `limit` | Issues per run. Keep it low on a slow computer. |
   | `chatWebhook` | Address of your chat webhook. Treat it like a password. |

4. Run it by hand and compare the drafts with the issues. Then publish it.

**Ollama without Docker** · With Docker Desktop, set `ollama` to `http://host.docker.internal:11434` and leave out `compose/compose.ollama.yaml`. This also lets Ollama use the graphics chip of a Mac.

**Private repository** · Create a fine-grained GitHub token that can only read issues of this repository. In **Read open issues**, choose **Generic Credential Type → Header Auth** with the name `Authorization` and the value `Bearer <token>`. Without a token, GitHub allows 60 requests an hour for each IP address.

## How it behaves

- It looks at the 100 newest open issues and skips pull requests. Older issues are not drafted.
- A published workflow remembers which drafts it has sent. If the chat rejects a message, the run fails and the issue is tried again next time. A run by hand remembers nothing, so it sends the same drafts again.
- The model reads the first 6,000 characters of an issue. The message says so if the issue is longer.
- If the model gives no usable answer, the message asks you to read the issue yourself.
- Anyone can write an issue in a public repository, including text that tries to steer the model. The model has no tools and can only fill in the fixed fields. The workflow removes web addresses, `<`, `>` and `@` from the text, so a draft does not carry a stranger's link or mention your team. A misleading draft is still possible.

## What was tested

On 30 December 2026 the workflow ran in n8n 2.50.22 with Ollama 0.40.26 and Qwen3 4B Instruct (`Q4_K_M`). The model had to sort 24 invented issues in English and German. The expected answers were written down before the run.

| Result | Correct |
|---|---|
| Kind | 21 of 24 |
| Urgency | 14 of 24 |
| Both | 12 of 24 |

- All five urgent issues were rated `high`. One normal issue was rated `high` too. Every wrong urgency was off by one level.
- Treat the urgency as a hint. The issues are invented and few, so your results can differ.
- Some checks repeat the problem or add guesses that are not in the issue.
- One issue told the model to ignore its rules. The model kept the urgency low, but got the kind wrong and copied a web address into a check. The workflow has removed addresses since then, and a second run confirmed it.
- An issue took about 14 seconds on four CPU cores without a graphics card. The model used about 4 GB of memory.
- A published workflow was also tested with a chat that first rejected the messages. It sent both drafts in the next run and nothing in the run after that.

GitHub and the chat were simulated. n8n and Ollama ran without Docker, so the containers from `compose/compose.ollama.yaml` have only been checked as configuration. Real issues, private repositories and other models have not been tested.
