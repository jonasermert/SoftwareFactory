# n8n automation

The optional n8n service owns schedules and HTTP credentials. The Dart Shelf server decides which project can run, which evidence is trustworthy and what an administrator may see. The eight [workflow exports](../../infrastructure/n8n/workflows) use built-in manual, schedule and HTTP Request nodes. They contain no scripts, embedded credentials or active schedules.

## Choose a deployment

| Deployment | What runs |
|---|---|
| [Raspberry Pi package](../../infrastructure/pi/README.md) | Native Linux ARM64 launcher, local-only ports, automatic import for new profiles, explicit adoption for existing data. |
| Dart Compose trial with the overlay | Health and project-scoped requests. Without a connected project and the [Flutter container](../projects/project-overview.md#flutter-checks-in-docker), evidence-dependent jobs report `blocked`. |
| [n8n Cloud](n8n-cloud.md) | n8n runs at n8n.io. A tunnel reaches only the health probe and the scoped routes. Uses one combined workflow. |
| Dart server and n8n on the same host | Change each HTTP URL from `dashboard` to `127.0.0.1`. Trusted checkouts, GitHub access and Flutter tools are opt-in. |
| Windows Dart desktop | The same Flutter panel evaluates local evidence over its private session. There is no HTTP listener. To schedule jobs, run a separate Dart web service with its own profile. |

A local n8n administrator can edit requests and credentials. Only grant editor access to trusted operators.

## Test persistence without touching the live board

After building the Dart dashboard image and loading a reviewed n8n image into the local Docker engine, set `N8N_IMAGE` to that image. Set `FACTORY_ARCH=arm64` for the ARM64 bundle. From a trusted checkout, run the following command with Docker Compose v2.40.3 or a compatible version.

```sh
dart tools/checks/check_n8n.dart
```

The check creates a random Compose project on the local Docker context. It removes both port mappings, uses an internal network and supplies a disposable encryption key. It copies only the two Compose files and the eight workflow exports. A stable ID is assigned to the temporary copy of the health workflow. The first CLI container imports all eight inactive workflows. A second CLI container reads the persisted workflow from the volume and calls the dashboard. The check requires a completed execution and the exact health response. It removes the temporary project and its volumes even when the check fails.

No credentials or workflow results are printed. A failure can indicate a missing local image, a different n8n CLI output format or a failed health check. This exercises the internal HTTP path and database persistence. Verify editor access, the real credential and the schedule separately.

## Start with health

1. Build the image and initialize an administrator as described in the [Dart Compose trial](../../infrastructure/README.md#dart-compose). Keep the board backup and the existing project name.
2. Select a reviewed [n8n image](https://docs.n8n.io/hosting/installation/docker/) and set `N8N_IMAGE` to its full tag or digest. Set `N8N_ENCRYPTION_KEY` to a persistent random secret in your secret manager. Retain the same key on every restart. The key protects n8n credentials and is independent of the Factory header secret.
3. From the repository root, validate the merged configuration and start both services.

```sh
docker compose -f compose/compose.dart.yaml -f compose/compose.n8n.yaml --profile automation config --quiet
docker compose -f compose/compose.dart.yaml -f compose/compose.n8n.yaml --profile automation up -d --wait
docker compose -f compose/compose.dart.yaml -f compose/compose.n8n.yaml --profile automation ps
```

Open [n8n](http://localhost:5678) and finish local owner setup. Import [factory-health.json](../../infrastructure/n8n/workflows/factory-health.json) from disk. Run **Manual Trigger** and check for HTTP 200 and `{"status":"ok"}`. The overlay enables the internal Host header only for the health probe and the scoped routes. The editor and dashboard ports bind to loopback. Keep them private.

## Connect a project

Sign in as an administrator, open **Projects → Automation**, choose the project and select **Create key**. Copy the key at once, because it is shown only once. The server keeps only its SHA-256 digest. Store the key in an n8n **Header Auth** credential. Set the header name to `X-Factory-Automation` and the value to the exact key.

Every project has its own key. Use one credential and one copy of the workflows per project. A key starts the checks of its own project only. The page shows the address for n8n, the last call and rejected calls with a wrong key.

### Set the key on the server instead

You can still define one project through `FACTORY_N8N_PROJECT` and the digest of its key through `FACTORY_N8N_SHA256`. These values win over a key from the dashboard. The Raspberry Pi package works this way. The following example reads an existing key silently and hashes it without a newline.

```bash
read -rsp 'Factory header key: ' key
export FACTORY_N8N_SHA256="$(printf '%s' "$key" | openssl dgst -sha256 -r | cut -d' ' -f1)"
unset key
export FACTORY_N8N_PROJECT=softwarefactory
docker compose -f compose/compose.dart.yaml -f compose/compose.n8n.yaml --profile automation up -d --wait
```

### Import the workflows

Import the other JSON files from [workflows](../../infrastructure/n8n/workflows). In each HTTP Request node select the header credential under **Generic Credential Type → Header Auth**. Check the URL before attaching it. Keep redirects off. Test the workflow manually, review **Projects → Automation** as an administrator, then publish only the schedules you want. The read-only workflow mount does not auto-import files. The panel reports access configuration even if the scheduler is stopped. Use the source and time of the latest run to check delivery.

## What each schedule does

| File | Interval when published | Result and operator action |
|---|---|---|
| `factory-health.json` | 15 min | GET /api/health. Connection and HTTP errors appear in n8n execution history. |
| `factory-issues.json` | 15 min | Find open issues without a matching repository ID and issue number on the board. Review imports in GitHub. |
| `factory-pulls.json` | 15 min | List open non-draft PRs still awaiting approval with their review state and short head SHA. |
| `factory-quality.json` | 2 h | Check analysis and test evidence for the clean revision, or run the approved checks described below. |
| `factory-dependencies.json` | Daily at 08:00 | Report version changes from the Flutter outdated check. Review upgrades in Packages. |
| `factory-release.json` | 1 h | Check the latest ready artifact against the current clean checkout, hash, metadata and offline proof. Publication stays in Releases. |
| `factory-agents.json` | 15 min | Route one eligible task per available worker, highest priority first, then oldest ID. Unassigned tasks go to the foreman for review. Blocked, archived and in-progress tasks stay out of the queue. |
| `factory-notifications.json` | 5 min | Collect outstanding review, blocked and error results in the local inbox. Marking a digest as read persists until its contents change. |

An active task with no explicit worker occupies the foreman slot. Agent suggestions skip that slot until the active task moves on.

Compose uses Europe/Berlin. The GitHub adapter reads the latest 20 updated entries per type. It suppresses stale results. This is a review queue, so the existing import confirmation, work order, merge and publication decisions stay with the operator. Notifications remain inside the project.

### GitHub and Flutter on a trusted host

- Set `FACTORY_GITHUB` to the registered project keys, separated by commas. Configure the existing authenticated GitHub CLI or point `FACTORY_GITHUB_TOKEN_FILE` at a private, read-only token file on the **dashboard** host. n8n receives neither the token nor issue text.
- [Connect the project](../projects/project-overview.md#connect-a-project) under **Projects → Checkouts**, or set `FACTORY_WEB_CHECKOUTS` to the absolute path of a JSON file mapping project keys to absolute local checkout paths. Fresh checks only run for the project in `FACTORY_N8N_PROJECT`. Set it to a registered Flutter project such as `demoexpenses`. Other connected projects report stored evidence. Confirm that Git origin and package name match the registry.
- By default both check workflows inspect existing evidence for the same branch, commit and directory. Switching branches at an identical commit requires new evidence. To authorize execution on the trusted server, set `FACTORY_WEB_TOOLS=1` and `FACTORY_N8N_COMMIT` to the reviewed full 40-character lowercase Git SHA. Restart the server. Keep the checkout isolated from untrusted writers. Only the scheduled or manually triggered n8n requests can use this opt-in. Panel buttons always inspect evidence.
- The allowed commands are `flutter analyze --no-pub`, `flutter test --no-pub --reporter expanded` and `flutter pub outdated --json`. A dirty or changed checkout blocks the result. Review a new commit before updating the pin. The default Compose configuration supplies no checkout, pin, GitHub credential or Docker socket.

## Request contract and recovery

```mermaid
sequenceDiagram
  participant N as n8n
  participant S as Shelf
  participant P as Project services
  participant D as Drift
  participant U as Flutter admin
  N->>S: POST /api/n8n/agents
  alt Invalid credential or request
    S-->>N: 403
  else Allowed project and workflow
    S->>P: Evaluate fixed operation
    P-->>S: Outcome and local details
    S->>D: Deduplicate and retain latest 50 items
    S-->>N: Status, count, time and change flag
    U->>S: Authenticated list or read action
    S->>D: Load project history
    S-->>U: Local details
  end
```

Machine POSTs have an empty body, no query string, no Origin or cookies and the header credential. The suffix is one of `issues`, `pulls`, `quality`, `dependencies`, `release`, `agents` or `notifications`. The caller cannot select a project, URL, command, path or revision. Concurrent requests for the same project and job return 409. An evaluation error returns 502. A successful response may report `blocked` or `review`. Inspect the dashboard before treating a green n8n execution as a passing check.

A 403 usually means the wrong host, credential or digest. If the editor shows connection refused, check that the dashboard is listening before retrying. To revoke access, select **Disconnect n8n** under **Projects → Automation**. For a key set on the server, clear `FACTORY_N8N_SHA256` and restart the dashboard. Stop the optional editor with `docker compose -f compose/compose.dart.yaml -f compose/compose.n8n.yaml --profile automation stop n8n`. Back up the n8n volume and encryption key separately. Keep the Factory board backup independent.

## Build the Raspberry Pi package

Use a clean Linux checkout with the repository's Flutter and Dart SDKs. The browser assets and the server must identify the same source revision. Run these commands from the repository root.

```bash
flutter pub get
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --release --no-pub --no-web-resources-cdn --no-wasm-dry-run)
dart run tools/dart_distribution.dart prepare-container arm64
dart run tools/pi/pi_bundle.dart
```

The output is `.factory/SoftwareFactory-n8n-Pi-arm64.zip`. The builder refuses to overwrite a file. It also accepts a separate clean application checkout and a new ZIP path as two positional arguments. It reuses the Docker bundle allowlist and adds the launcher, Compose overlays, checksums and operator guide. Share the printed digest separately. Application sources, local profiles, runner caches and tokens stay outside the package.

```mermaid
flowchart TD
  A["Verify archive and Docker host"] --> B{"Existing volumes?"}
  B -->|No| C["Create local key and volumes"]
  B -->|Yes| D["Stop old services and back up"]
  D --> E{"Existing n8n data?"}
  E -->|Yes| F["Keep credentials and schedules"]
  E -->|No| C
  C --> G["Import inactive workflows"]
  G --> H["Check authenticated delivery"]
  F --> I["Check both HTTP services"]
  H --> I
```

Use the [Pi guide](../../infrastructure/pi/README.md) for deployment. On an existing profile, `./pi connect` explicitly adds a set of workflows after a separate stopped backup. Validate old workflows first to avoid duplicate schedules.
