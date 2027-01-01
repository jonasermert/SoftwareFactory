# Connect an n8n Cloud account

Use this guide if n8n runs at [n8n.io](https://n8n.io/) and you do not want to operate your own n8n server. For n8n on your own computer or a Raspberry Pi, follow the [self-hosted guide](n8n.md).

Software Factory stays on your computer and listens only there. A tunnel gives it a public HTTPS address. The server answers that address on two routes only. The dashboard, the sign-in page and the board stay unreachable through it.

```mermaid
flowchart LR
  C["n8n Cloud"] -->|"HTTPS + header key"| T["Tunnel"]
  T --> F{"Software Factory"}
  F -->|"/api/n8n/… · correct key"| A["Run a fixed check"]
  F -->|"/api/health"| H["status: ok"]
  F -->|"anything else"| X["403"]
```

## What you need

- A running Software Factory from the [quick start](../manual.md#quick-start) or [Docker Compose](../manual.md#docker-compose), on a version that contains this guide. The Windows app has no web service and cannot be connected.
- An n8n Cloud account.
- A tunnel. [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/get-started/create-remote-tunnel/) needs a domain managed by Cloudflare. [Tailscale Funnel](https://tailscale.com/docs/features/tailscale-funnel) provides a `ts.net` name without a domain of your own and is in beta.

The computer, Software Factory and the tunnel must be running whenever n8n calls.

## 1. Create a key

1. Sign in to the dashboard as an administrator and open **Projects → Automation**.
2. Choose your project and select **Create key**.
3. Copy the key at once and put it in your password manager. It is shown only once. Never commit it or send it by chat.

Software Factory stores only the SHA-256 digest of the key in `n8n.json` next to the board. Every project has its own key, so you can connect several projects. Each key starts the checks of its own project only.

With Docker Compose, add the [Cloud overlay](../../compose/compose.n8n-cloud.yaml) if the tunnel should run in a container too. It replaces `compose/compose.n8n.yaml` and starts no n8n container:

```bash
docker compose -f compose/compose.dart.yaml -f compose/compose.n8n-cloud.yaml up -d --wait
```

Add your `github-client.yaml` with another `-f` if you use one.

## 2. Open the tunnel

**Cloudflare on the same computer.** In the Cloudflare dashboard open **Networking → Tunnels → Create a tunnel** and run the installation command it shows. Under **Routes** add a **Published application** with your subdomain and domain. The service URL is `http://localhost:8765`. Leave the HTTP Host Header setting empty.

**Cloudflare in Docker Compose.** Create the same tunnel, but use the service URL `http://dashboard:8765`. The installation command contains a long token. Set it as `CLOUDFLARE_TUNNEL_TOKEN` and start the prepared connector:

```bash
docker compose -f compose/compose.dart.yaml -f compose/compose.n8n-cloud.yaml --profile cloudflare up -d --wait
```

**Tailscale.** On the computer that runs Software Factory:

```bash
tailscale funnel --bg 8765
```

## 3. Enter the address

1. Enter the public name of your tunnel under **Projects → Automation → Public address for n8n Cloud**, such as `factory.example.com`. It applies to all projects.
2. Select **Save address**, then **Check address**.

The check calls the address from your computer. It passes only if this Software Factory answers and the dashboard stays closed there. If it says that the address shows more than the n8n routes, stop the tunnel. The tunnel then rewrites the Host header and opens the whole dashboard. Remove that setting, such as `httpHostHeader` in Cloudflare Tunnel, and check again.

Do not put Cloudflare Access or another login in front of the address unless you also give n8n the matching header.

## 4. Import the workflow

1. Download [factory-cloud.json](../../infrastructure/n8n/cloud/factory-cloud.json).
2. In n8n Cloud create a workflow. Open the three-dot menu and choose **Import JSON** (older versions: **Import from File**).
3. Open **Your settings** and replace `https://factory.example.com` with your address. Do not add a slash at the end.
4. Open **Ask Software Factory**. Under **Header Auth** create a credential with the name `X-Factory-Automation` and the key from step 1 as its value.
5. Run the workflow manually. **Projects → Automation** then shows the time of the last call and the result.
6. Replace **Add your message here** with a node such as Slack or email if you want a message.
7. Publish the workflow to start the hourly schedule.

Only new results that need attention reach the message step. n8n receives the name of the check, its status, a count, the time and whether it changed. Task titles, code and GitHub tokens stay on your computer.

Ready-made workflows for chat, mail, GitHub events and outages are in the [n8n examples](../manual.md#n8n-examples).

For another project, create its own key and a copy of the workflow with its own credential.

## Executions and time limits

n8n Cloud counts every workflow run once, however many steps it has. The [plans](https://n8n.io/pricing/) listed 2,500 runs a month and 5 minutes per run for Starter, 10,000 runs and 40 minutes for Pro on 25 December 2026.

| Setup | Runs in 31 days |
|---|---|
| `factory-cloud.json`, hourly | 744 |
| `factory-cloud.json`, every 30 minutes | 1,488 |
| All eight self-hosted templates with their original schedules | 21,979 |

This is why the Cloud workflow bundles its checks. The self-hosted templates also point to `http://dashboard:8765`, which n8n Cloud cannot reach.

The list `jobs` in **Your settings** starts with `issues`, `pulls`, `agents` and `notifications`. You can add `quality`, `dependencies` and `release`. They read stored evidence and need a [linked checkout](n8n.md#github-and-flutter-on-a-trusted-host). If you allow fresh Flutter runs, raise the timeout in **Ask Software Factory** and keep it below the limit of your plan. Keep `notifications` last so it sees the other results.

Schedules follow the time zone in the Cloud console under **Instance settings → Runtime**.

## GitHub without a signed-in person

The checks `issues` and `pulls` use the GitHub connection of a signed-in administrator. That connection ends when the server restarts, and both checks then report `blocked`. For permanent access, set `FACTORY_GITHUB` to the project keys, separated by commas, and give the server a read-only token through `FACTORY_GITHUB_TOKEN_FILE`, or sign in with the GitHub CLI on that computer. Keep the token on the server. n8n does not need it.

## Problems

| What you see | What to check |
|---|---|
| **Factory not reachable** in n8n | Open the error output of **Ask Software Factory**. It names the HTTP status. |
| **Check address** says that Software Factory refuses the address | The saved name differs from the public name, or the tunnel sends another Host header. |
| The address is fine, the workflow gets 403 | Header name or key. The dashboard shows when a call with a wrong key was rejected. Create a new key if you lost it. |
| 409 | The same check is still running. |
| 502 or 530 | The tunnel cannot reach Software Factory, or a check failed. Look at **Projects → Automation**. |
| `blocked` for issues or pull requests | Sign in to the dashboard again or configure a read-only token as described above. |
| The server stops with a message about `FACTORY_N8N_HOST` | Remove `https://`, the port and the path. |

## Disconnect

Select **Disconnect n8n** for the project. The key stops working at once. Unpublish the workflow and stop the tunnel. Clear the public address if no project uses n8n Cloud any more. To replace a key, select **Replace key** and enter the new one in n8n.

## Set the values on the server instead

You can still define one project, its digest and the public name through `FACTORY_N8N_PROJECT`, `FACTORY_N8N_SHA256` and `FACTORY_N8N_HOST`. These values win and the dashboard then shows them without offering changes. The digest is the SHA-256 of the key in its 64-character form. This suits installations whose configuration is managed elsewhere. Restart the server after a change.

## What was tested

The workflow ran in n8n 2.50.20 against a local HTTPS proxy with a separate host name. It covered new, unchanged and rejected requests. A real n8n Cloud account, Cloudflare Tunnel and Tailscale Funnel were not part of this test. With keys from the dashboard, the workflow also ran for two projects in n8n 3.7.6 on 25 December 2026.
