# Software Factory with Docker

## Dart Compose

Run the commands below from the repository root. The [Compose files](../compose/) use paths relative to their own directory. Keep local overrides and `.env` in the directory where you run the commands. The Docker ZIP also includes top-level Compose files for existing installations. Use one layout consistently when combining files.

The defaults in `compose/` and `infrastructure/` build the Dart image from prepared inputs. For a local Compose build, run the web build below, replace the `container` command with `dart run tools/dart_distribution.dart prepare-container "$FACTORY_ARCH"`, then run `docker compose -f compose/compose.yaml build dashboard` at the root on the target architecture. The preparation step works without a Docker daemon. Use the same clean Git revision for the web build, preparation and packaging. Set `FACTORY_ARCH` to match the target. For another host, transfer the ZIP described below instead.

### Using a local image

The [Dart Compose configuration](../compose/compose.dart.yaml) uses the local native image and the separate `softwarefactory-dart` project. It exposes port 8765 on loopback only. Stop any previous listener on that port before starting the trial. Keep the existing board volume and take a verified backup before trying an upgrade.

Run from the root of a clean Linux checkout with Docker Compose v2, Buildx and Flutter 3.50.4 installed. On ARM64 use `arm64` in the export.

```sh
export FACTORY_ARCH=amd64
flutter pub get --enforce-lockfile
(cd apps/factory_dashboard && flutter build web --output=build/dart-web --release --no-pub --no-web-resources-cdn)
dart run tools/dart_distribution.dart container "$FACTORY_ARCH"
docker compose -f compose/compose.dart.yaml config --quiet
docker compose -f compose/compose.dart.yaml up -d --wait
docker compose -f compose/compose.dart.yaml ps
```

Open the dashboard and [sign in with GitHub](../docs/projects/github-login.md). The first person on an empty profile becomes its administrator.

Visit [the local dashboard](http://127.0.0.1:8765). The health command checks only the loopback API and ignores proxy settings. The filesystem is read-only except for the board volume and the `projects` volume, which holds [cloned and connected projects](../docs/projects/project-overview.md#projects-in-docker). The existing report mount is read-only. When UID 10001 cannot list it, the dashboard still opens and displays no runs. Grant the service read access only to the intended reports. Check directory access with `docker compose -f compose/compose.dart.yaml exec -T dashboard test -r /reports`. Stop with `docker compose -f compose/compose.dart.yaml down` to retain trial data. To roll back, start the original service with its original Compose file and volume. Never attach both services to the same live database.

### Dart Compose ZIP

Use a fresh Flutter output directory for each revision. If `version.json` already contains a commit or asset hashes from an earlier acceptance run, preparation verifies both against the checkout and all current assets. A mismatch stops the build. Rebuild the dashboard in a clean checkout and repeat preparation. Keep the original manifest with its build for rollback. Raw Flutter output has no source revision, so the operator must still ensure it came from the same checkout.

Preparation also writes `.factory/server-<architecture>/inputs-<architecture>.sha256`. Keep it with the matching libraries, revision marker, web output and runtime files. The ZIP builder checks both libraries, project and policy configuration, GitHub IDs, the campaign files, factory definition and worker instructions against this inventory. Docker reconstructs the complete inventory including the revision marker and staged dashboard before copying files into the final image. Changes to these files require fresh preparation. Keep private settings and local workers outside the transfer package. If an older build lacks the list or the comparison fails, repeat preparation from trusted inputs. Keep the last working package intact for rollback. These checks detect mixed or damaged files. They do not authenticate the publisher.

The Dart archive includes [the optional n8n setup](../docs/automation/n8n.md), the Compose overlay and eight inactive templates. It also contains the [n8n Cloud guide](../docs/automation/n8n-cloud.md) with its overlay and workflow. Start the dashboard as described below, then follow the n8n guide inside the extracted folder. Keep header credentials, the encryption key and local n8n exports outside the archive.

To transfer the prepared build, run `dart run tools/containers/docker_bundle.dart "$FACTORY_ARCH"` in the same clean Git checkout immediately after preparing the Dart inputs or building the Dart container. Use the architecture of the receiving Linux host. The command checks the server revision, library architecture and Flutter asset hashes. It also checks the reviewed Compose templates, including the n8n overlay. Keep operator overrides outside the ZIP. To change a template, review the entire diff (especially ports, mounts, privileges, network access and placeholders), run Compose configuration checks and update the matching SHA-256 in `tools/containers/docker_bundle.dart` in the same change. Hash the UTF-8 file with LF line endings. Run `dart test tools/test/containers/docker_bundle_test.dart tools/test/containers/n8n_profile_test.dart` before repackaging. It creates a new `.factory/SoftwareFactory-Docker-Dart-<architecture>-<version>.zip` and refuses to replace an existing file.

Extract a trusted archive and enter its `softwarefactory` directory. Docker Compose v2 downloads the base images on first use. The recipient does not need Flutter or Dart on the host. The archive uses the same trial volume and Compose project as the Dart checkout. For an empty profile use the following commands.

```sh
docker compose config --quiet
docker compose build dashboard
docker compose up -d --wait
```

The archive excludes operator data, reports, checkouts and private keys. Run `docker compose down` to stop without deleting the data.

## GitHub Container Registry

[Setting up and first launch](../README.md) · [Compose file without build](../compose/compose.ghcr.yaml) · [Workflow](../.github/workflows/ghcr.yml)

### Native images and version selection

The workflow builds Flutter web with local resources, then builds and starts the Dart server for Linux AMD64 and ARM64. Each smoke test uses temporary storage and checks authenticated boundaries, the health command and the web assets. The workflow runs only when it is started by hand. Started on main, it can publish the two tested image IDs. Started on a release tag that matches `VERSION`, it also assigns the version as a tag. A release does not start it. The Dart publisher checks their commit labels, architectures, uploaded digests and revision index before assigning `latest` and the version tag.

Use a verified Dart tag from the package registry. For example, set `FACTORY_TAG` to `sha-` followed by the full commit hash of a published Dart build. Images built from a release tag also carry the version. There is no published image for 2.0.0 and 2.1.0. `latest` is the build that was published last. Earlier Python images do not implement the native entry point.

```sh
docker compose -f compose/compose.ghcr.yaml config --quiet
docker compose -f compose/compose.ghcr.yaml pull
docker compose -f compose/compose.ghcr.yaml up -d --wait
docker compose -f compose/compose.ghcr.yaml ps
```

The pull-only stack shares the Dart project's `dart-board` volume with the local Dart deployment. Stop one service before switching. Back up the volume first. A previous Python deployment's `board` remains separate. Never mount that live database into this service. Import a [backup](../docs/architecture/pure-dart-migration.md#take-over-an-old-board) instead.

### Portainer and remote access

For a private package, configure a registry for `ghcr.io` with package read permission. Use [compose/compose.ghcr.yaml](../compose/compose.ghcr.yaml) with the verified tag and a dedicated Dart project. The dashboard binds to loopback. Use an SSH tunnel to reach it remotely.

| Symptom | Check |
|---|---|
| denied / unauthorized | Repeat login with docker login ghcr.io. Check package permission and read:packages. |
| manifest unknown | Check successful workflow and existing tag in GitHub Packages. |
| Empty registration after moving | Check the project name and volume before creating a new account. |
| Port 8765 verified | Stop previous dashboard process or container. |

## Volumes of the earlier Python version

The Python service stored its data in the volume `board`, the Dart service uses `dart-board`. Removing the old version from the repository does not touch the old volume. Never use `down -v` while you still need it. To move the data, follow [how to take over an old board](../docs/architecture/pure-dart-migration.md#take-over-an-old-board).

## Remote access

Only place intended reports in `.factory/runs`. Port 8765 stays on IPv4 loopback. To use one instance from another computer, open an SSH tunnel to its host.

```sh
ssh -NT -L 127.0.0.1:8765:127.0.0.1:8765 USER@HOST
```

## Native builds

On a trusted Mac with Xcode, Flutter and Dart:

```sh
sh infrastructure/mac-check.sh PROJECT PATH ios
sh infrastructure/mac-check.sh PROJECT PATH macos
```

The script checks the registered checkout, platform directory and clean Git stand. Subsequently, analysis, tests and a debug build are carried out.

## Project overview in the browser

The dashboard shows below **Projects → Project overview** even without GitHub connection, the available test reports. For the optional GitHub numbers and the local Git status, read rights can be set up in a targeted manner. The default configuration remains without GitHub access data. Example of an additional file `compose.override.yaml` neben `compose/compose.yaml` with a specially provided checkout.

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

Leave the token file outside the repository. For the Git status without GitHub, omit the two GitHub variables and the two secrets entries. UID 10001 Needed Read Access. Git checks the owner of the checkout. If Git rejects the folder, use a dedicated checkout for the service account. The example leaves tool starts deactivated. To launch an editor or run Flutter locally, follow the [Web guide](../docs/projects/project-overview.md#web-on-the-development-computer).
