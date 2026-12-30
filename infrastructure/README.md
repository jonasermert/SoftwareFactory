# Software Factory with Docker

## Dart Compose

The root and infrastructure defaults build the Dart image from prepared inputs. For a local Compose build, run the web build below, replace the `container` command with `dart run tools/dart_distribution.dart prepare-container "$FACTORY_ARCH"`, then run `docker compose build dashboard` at the root on the target architecture. The preparation step works without a Docker daemon. Use the same clean Git revision for the web build, preparation and packaging. Set `FACTORY_ARCH` to match the target. For another host, transfer the ZIP described below instead.

### Using a local image

The [Dart Compose configuration](../compose.dart.yaml) uses the local native image and the separate `softwarefactory-dart` project. It exposes port 8765 on loopback only. Stop any previous listener on that port before starting the trial. Keep the existing board volume and take a verified backup before trying an upgrade.

Run from the root of a clean Linux checkout with Docker Compose v2, Buildx and Flutter 3.50.4 installed. On ARM64 use `arm64` in the export.

```sh
export FACTORY_ARCH=amd64
flutter pub get --enforce-lockfile
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --release --no-pub --no-web-resources-cdn)
dart run tools/dart_distribution.dart container "$FACTORY_ARCH"
docker compose -f compose.dart.yaml config --quiet
docker compose -f compose.dart.yaml up -d --wait
docker compose -f compose.dart.yaml ps
```

Open the dashboard and [sign in with GitHub](../docs/github-login.md). The first person on an empty profile becomes its administrator.

Visit [the local dashboard](http://127.0.0.1:8765). The health command checks only the loopback API and ignores proxy settings. The filesystem is read-only except for the board volume and the `projects` volume, which holds [cloned and connected projects](../docs/project-overview.md#projects-in-docker). The existing report mount is read-only. When UID 10001 cannot list it, the dashboard still opens and displays no runs. Grant the service read access only to the intended reports. Check directory access with `docker compose -f compose.dart.yaml exec -T dashboard test -r /reports`. Stop with `docker compose -f compose.dart.yaml down` to retain trial data. To roll back, start the original service with its original Compose file and volume. Never attach both services to the same live database.

### Dart Compose ZIP

Use a fresh Flutter output directory for each revision. If `version.json` already contains a commit or asset hashes from an earlier acceptance run, preparation verifies both against the checkout and all current assets. A mismatch stops the build. Rebuild the dashboard in a clean checkout and repeat preparation. Keep the original manifest with its build for rollback. Raw Flutter output has no source revision, so the operator must still ensure it came from the same checkout.

Preparation also writes `.factory/server-<architecture>/inputs-<architecture>.sha256`. Keep it with the matching libraries, revision marker, web output and runtime files. The ZIP builder checks both libraries, project and policy configuration, GitHub IDs, the campaign files, factory definition and worker instructions against this inventory. Docker reconstructs the complete inventory including the revision marker and staged dashboard before copying files into the final image. Changes to these files require fresh preparation. Keep private settings and local workers outside the transfer package. If an older build lacks the list or the comparison fails, repeat preparation from trusted inputs. Keep the last working package intact for rollback. These checks detect mixed or damaged files. They do not authenticate the publisher.

The Dart archive includes [the optional n8n setup](../docs/n8n.md), the Compose overlay and eight inactive templates. It also contains the [n8n Cloud guide](../docs/n8n-cloud.md) with its overlay and workflow. Start the dashboard as described below, then follow the n8n guide inside the extracted folder. Keep header credentials, the encryption key and local n8n exports outside the archive. The reference archive excludes the integration.

To transfer the prepared build, run `dart run tools/docker_bundle.dart "$FACTORY_ARCH"` in the same clean Git checkout immediately after preparing the Dart inputs or building the Dart container. Use the architecture of the receiving Linux host. The command checks the server revision, library architecture and Flutter asset hashes. It also checks the reviewed Compose template for each distribution and the n8n overlay included with Dart. Keep operator overrides outside the ZIP. To change a template, review the entire diff (especially ports, mounts, privileges, network access and placeholders), run Compose configuration checks and update the matching SHA-256 in `tools/docker_bundle.dart` in the same change. Hash the UTF-8 file with LF line endings. Run `dart test tools/test/docker_bundle_test.dart tools/test/n8n_profile_test.dart` before repackaging. It creates a new `.factory/SoftwareFactory-Docker-Dart-<architecture>-<version>.zip` and refuses to replace an existing file.

Extract a trusted archive and enter its `softwarefactory` directory. Docker Compose v2 downloads the base images on first use. The recipient does not need Flutter, Dart, Python or Node on the host. The archive uses the same trial volume and Compose project as the Dart checkout. For an empty profile use the following commands.

```sh
docker compose config --quiet
docker compose build dashboard
docker compose up -d --wait
```

The archive excludes operator data, reports, checkouts, private keys and source code for the reference service. Keep the original board volume separate. Run `docker compose down` to stop without deleting the data.

## GitHub Container Registry

[Setting up and first launch](../README.md) · [Compose file without build](../compose.ghcr.yaml) · [Workflow](../.github/workflows/ghcr.yml)

### Native images and version selection

The workflow builds Flutter web with local resources, then builds and starts the Dart server for Linux AMD64 and ARM64. Each smoke test uses temporary storage and checks authenticated boundaries, the health command and the web assets. The workflow runs only when it is started by hand. Started on main, it can publish the two tested image IDs. Started on a release tag that matches `VERSION`, it also assigns the version as a tag. A release does not start it. The Dart publisher checks their commit labels, architectures, uploaded digests and revision index before assigning `latest` and the version tag.

Use a verified Dart tag from the package registry. For example, set `FACTORY_TAG` to `sha-` followed by the full commit hash of a published Dart build. Images built from a release tag also carry the version. There is no published image for 2.0.0 and 2.1.0. `latest` is the build that was published last. Earlier Python images do not implement the native entry point.

```sh
docker compose -f compose.ghcr.yaml config --quiet
docker compose -f compose.ghcr.yaml pull
docker compose -f compose.ghcr.yaml up -d --wait
docker compose -f compose.ghcr.yaml ps
```

The pull-only stack shares the Dart project's `dart-board` volume with the local Dart deployment. Stop one service before switching. Back up the volume first. A previous Python deployment's `board` remains separate. For rollback, retain its original Compose file, project name, volume and pinned image digest. Never mount that live database into a trial service.

### Portainer and remote access

For a private package, configure a registry for `ghcr.io` with package read permission. Use [compose.ghcr.yaml](../compose.ghcr.yaml) with the verified tag and a dedicated Dart project. The dashboard binds to loopback. Use an SSH tunnel to reach it remotely.

| Symptom | Check |
|---|---|
| denied / unauthorized | Repeat login with docker login ghcr.io. Check package permission and read:packages. |
| manifest unknown | Check successful workflow and existing tag in GitHub Packages. |
| Empty registration after moving | Check the project name and volume before creating a new account. |
| Port 8765 verified | Stop previous dashboard process or container. |

## Reference service and rollback

Stop the Dart stack with `docker compose down` from the repository root. Keep its `dart-board` volume. The old service still uses `board`. A fresh Dart profile does not copy an existing database or synchronize later edits back to the old profile. Preserve verified backups of both profiles. Never run two writers against the same database or use `down -v` during a switch.

For an existing deployment, select the same directory and project name used originally. Substitute the original name for PROJECT below. If you started under `infrastructure/`, use `-f infrastructure/compose.reference.yaml` from the root. Check the volume name before starting. An unexpected first-run prompt can mean you selected the wrong project.

```sh
docker compose -p PROJECT -f compose.reference.yaml config --volumes
docker volume inspect PROJECT_board
docker compose -p PROJECT -f compose.reference.yaml up -d --build --wait
docker compose -p PROJECT -f compose.reference.yaml logs --tail 50 dashboard
```

For a new isolated reference installation use `docker compose -f compose.reference.yaml run --build --rm --service-ports dashboard` and enter the initial administrator password twice. Docker builds the React client and Python server. For a reference ZIP run `npm ci && npm run build` in `apps/web`, then `dart run tools/docker_bundle.dart --reference` at the root. The ZIP provides its own `compose.yaml`.

Only place intended reports in `.factory/runs`. Port 8765 stays on IPv4 loopback. To use one instance from another computer, open an SSH tunnel to its host.

```sh
ssh -NT -L 127.0.0.1:8765:127.0.0.1:8765 USER@HOST
```

## Native builds

On a trusted Mac with Xcode and Python environment enabled:

```sh
sh infrastructure/mac-check.sh PROJECT PATH ios
sh infrastructure/mac-check.sh PROJECT PATH macos
```

The script checks the registered checkout, platform directory and clean Git stand. Subsequently, analysis, tests and a debug build are carried out.

## Project overview in the browser

The dashboard shows below **Projects → Project overview** even without GitHub connection, the available test reports. For the optional GitHub numbers and the local Git status, read rights can be set up in a targeted manner. The default configuration remains without GitHub access data. Example of an additional file `compose.override.yaml` neben `compose.yaml` with a specially provided checkout.

```yaml
services:
  dashboard:
    environment:
      FACTORY_GITHUB: demomeals
      FACTORY_GITHUB_TOKEN_FILE: /run/secrets/factory_github
      FACTORY_WEB_CHECKOUTS: /config/checkouts.json
    secrets:
      - factory_github
    volumes:
      - ./local/checkouts.json:/config/checkouts.json:ro
      - ../demomeals:/work/demomeals:ro
secrets:
  factory_github:
    file: ../factory-secrets/github-token
```

In `local/checkouts.json` Enter the path in the container.

```json
{"demomeals": "/work/demomeals"}
```

Leave the token file outside the repository. For the Git status without GitHub, omit the two GitHub variables and the two secrets entries. UID 10001 Needed Read Access. Git checks the owner of the checkout. If Git rejects the folder, use a dedicated checkout for the service account. The example leaves tool starts deactivated. To launch an editor or run Flutter locally, follow the [Web guide](../docs/project-overview.md#web-on-the-development-computer).
