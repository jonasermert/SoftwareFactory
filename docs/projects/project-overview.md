# Project overview for Web and Windows

Opening **Projects → Project overview**. Both surfaces use the same Flutter screen. It shows the Flutter projects visible for the account. Errors are at the top. Search by project, key or branch and select a filter. The number on the filter counts projects, the number on the map counts open operations.

![Web view with sample data](../previews/web-overview.png)

## What the Cards Mean

| Display | Significance |
|---|---|
| Error | The last analysis, test or CLI report contains an error, blockage or timeout. |
| Check revision | The checkout contains changes, the run had local changes or the commit no longer fits the result. |
| Passed | Analysis and tests are successful. If a local status is available, it must fit both results. |
| Action needed | At least one error, change, deviant status, access issue, open PR or open issue. |
| Unchecked | There is no audit or report. Lack of results is not a success. |
| Last known state | A GitHub call failed. The displayed numbers come from the displayed time. The cache is valid until the engine or server restarts. |

Each call reads the last known run per command from the local test history and up to 100 Recent CLI reports. Over **Refresh** Git status and GitHub numbers are also requested. GitHub provides the total numbers for open operations. **Opening GitHub** changes to the detailed view with the respective 20 Latest entries. **Tasks** and **Runs** Open the project filter.

## Windows

[Assign working copies](../platforms/windows.md#local-checkouts) and, if necessary [Connect GitHub](../platforms/windows.md#github-sync). Administrators can open the associated checkout directly in IntelliJ IDEA or cursor and can [Flutter tests](../platforms/windows.md#flutter-tests) Starting. If the origin is incorrect or if the package is missing, the start will remain blocked.

![Windows view with sample data](../previews/windows-overview.png)

## Web on the development computer

For an overview with CLI reports, an updated dashboard is enough. GitHub, local working copies and tool starts can be independently shared. The web app uses the working copies, the Flutter SDK and the graphical session of the dashboard machine. In an SSH tunnel, this is the remote computer. The browser does not get access to the visitor's folders.

### Connect a project

1. Sign in as an administrator and open **Projects → Checkouts**. While nothing is connected, **Connect project** in the project overview leads there.
2. Select **Scan folders** and choose a repository or the folder that contains your projects. The dialog shows the folders of the computer that runs Software Factory. You can also enter an absolute path.
3. The factory searches up to two levels deep. It recognizes projects by Git origin and package name. After [signing in with GitHub](github-login.md) this includes your own projects.
4. Select **Link checkout**. The folder itself remains unchanged. **Unlink checkout** removes only the connection.

The connections are stored in `web-checkouts.json` in the profile and survive a restart. They are separate from the folders of the Windows app.

If a project is not recognized, compare `git remote -v` with the repository shown under **Projects → Repositories**.

### Clone a project

Use this when a project is on GitHub but not yet on the computer that runs Software Factory. Git must be installed there.

1. Open **Projects → Checkouts** and select **Clone project**.
2. Choose one of your Flutter projects. Projects that are already connected are not listed.
3. Choose a folder and select **Clone here**. The project gets its own folder inside it, named after the repository.

The factory checks the project after the download and connects it. If [Flutter checks are allowed](#allow-flutter-checks), it also runs `flutter pub get`. If only this last step fails, the project stays connected and you can run the command yourself.

- **Private projects** use your GitHub sign-in. The token goes to this one Git command and is not stored in the new folder. For later `git pull` or `git push`, set up Git as usual.
- **Existing folders** are never overwritten. After a failure or **Cancel**, the partial download is removed.
- **Submodules and Git LFS files** are not downloaded. Run `git submodule update --init` or `git lfs pull` in the folder if the project needs them.
- **No access** usually means that the GitHub App is not installed for this repository. With local sign-in, only public projects can be cloned.

### Search project sources

1. [Connect](#connect-a-project) or [clone](#clone-a-project) the project.
2. Open **Knowledge** as an administrator, choose the project and select **Switch on source search**. The page updates by itself once the sources are read.
3. Search for a term. Each hit names the file and its lines. The link to GitHub works once the commit has been pushed.

After a new commit, the next look at the page builds the index again. Until then no hits are shown.

- **Who sees it** · Everyone with access to the project, including viewers.
- **What is read** · Committed Dart, Python and Markdown files in `lib`, `bin`, `src`, `packages`, `apps`, `scripts` and `docs`, plus the README, roadmap and changelog. Tests, uncommitted changes, generated files, private keys and files with `secret` or `credential` in their name stay out. Other files are not checked for passwords.
- **Where it is stored** · Unencrypted under `knowledge` in the profile. Nothing is sent to other services. **Switch off source search** deletes the index.
- **Limits** · Up to 1,000 files and 4 MB for code and the same for documents. Single files over 256 KB are skipped.

If the operator names a project in `FACTORY_KNOWLEDGE`, the dashboard does not change its search. Its index is then built with `factory knowledge index KEY`.

To test the search in a real image, run `dart run tools/containers/container_knowledge.dart IMAGE`. It uses an invented project and removes its container afterwards.

### Projects in Docker

The Docker image contains Git and keeps projects in the `projects` volume, which appears as `/projects`. The folder dialog opens there. Cloned projects survive a restart and an update of the image. `docker compose -f compose/compose.yaml down -v` deletes them.

To use a folder of the host instead, save this as `projects.yaml` in the directory where you run Docker Compose and insert your path:

```yaml
services:
  dashboard:
    volumes:
      - /srv/projects:/projects
```

```sh
docker compose -f compose/compose.yaml -f projects.yaml up -d --wait
```

Software Factory runs as user 10001 in the container. On Linux, the project folders must belong to this user. Otherwise Git refuses to read them and the dashboard names the reason. Use separate copies of your projects for this, because `sudo chown -R 10001:10001 /srv/projects` takes away your own write access.

The image does not contain Flutter. Checks are therefore off and the [setup guide](setup-check.md#setup-guide) leads directly from the connected project to the first order.

### Flutter checks in Docker

Checks run code from your projects. Add the Flutter container only if you trust them. Run this in the folder with the Compose file:

```sh
docker compose -f compose/compose.yaml -f compose/compose.flutter.yaml build
docker compose -f compose/compose.yaml -f compose/compose.flutter.yaml up -d --wait
```

In a checkout of this repository, use `compose/compose.dart.yaml` in place of `compose/compose.yaml`. The first build downloads Flutter 3.50.4 and takes a few minutes. The image needs about 2 GB. Name both files in every later command. If you start without `compose/compose.flutter.yaml`, checks are off again.

**Analyze**, **Test**, **Coverage** and the package check then work as they do outside Docker. Cloning installs the packages. For a folder you connected yourself, the setup guide shows the command.

```mermaid
flowchart LR
  D["Dashboard<br/>board, keys, sign-ins"] -->|"folder and command"| F["Flutter container<br/>SDK, no dashboard data"]
  D --- P[("projects")]
  F --- P
```

| The Flutter container | |
|---|---|
| can read and change | all folders in the `projects` volume and its own package cache |
| cannot see | the board, n8n keys, GitHub sign-ins and reports |
| runs only | `flutter analyze`, `flutter test`, `flutter pub` and `flutter --version` |
| has no | administrator rights, open ports or shared network with the dashboard and n8n |

It can reach the internet, because packages are downloaded there. Project code can therefore send away what it reads in the `projects` volume. Keep secrets out of these folders. On Docker Desktop, project code may also reach services on your computer. Each command ends after 30 minutes at the latest.

Release builds, emulators and connected devices are not part of this container. If you mount your own project folder, [replace the volume](#projects-in-docker) for both services:

```yaml
services:
  dashboard:
    volumes:
      - /srv/projects:/projects
  flutter:
    volumes:
      - /srv/projects:/projects
```

| Problem | Solution |
|---|---|
| The check says that the Flutter container does not answer | Run `docker compose -f compose/compose.yaml -f compose/compose.flutter.yaml ps` and start the service again. |
| The check says that the container cannot read the folder | Mount the same folder for both services. |
| The SDK does not match your project | Set `FLUTTER_VERSION` and `FLUTTER_REVISION` in [the Dockerfile](../../infrastructure/flutter/Dockerfile) and build again. |

A further file lets an [agent](../automation/agent-runs.md) carry out work orders in closed containers.

### Allow Flutter checks

A connected folder is readable only. **Flutter tests**, **IntelliJ IDEA** and **Cursor** run programs on the server. Stop the server and restart it from the repository root with this permission:

```sh
FACTORY_WEB_TOOLS=1 sh start.sh
```

In PowerShell, use `$env:FACTORY_WEB_TOOLS = '1'; dart run tools/start.dart`. Administrators can then run code from every folder they connect.

### Fix the folders on the server

Operators can define the folders in a JSON file instead. Use the project keys and the absolute path of each repository root, even when the app is in a subfolder.

```json
{
  "demomeals": "/Users/you/projects/demomeals",
  "demobooks": "/Users/you/projects/demobooks"
}
```

```sh
export FACTORY_WEB_CHECKOUTS="$HOME/.softwarefactory/checkouts.json"
```

The file is read at server start. While the variable is set, the dashboard can neither browse nor change folders. Use this on shared machines and in containers.

Share only trusted working copies and administrators. Flutter executes code with the rights of the server account. Install Git, Flutter and the required package dependencies beforehand. The web server accepts two fixed test modes and re-checks project identifier, Git origin, manifest and destination folder before starting. Users without administrator rights see no local paths or console output and cannot start anything. On macOS, editors open by their app name. On Linux, `idea` or `cursor` must be on the PATH. On Windows, the [usual folders](../platforms/windows.md#local-checkouts) are searched.

## GitHub and Docker

Without GitHub sign-in, the server uses the signed-in GitHub CLI. Or let `FACTORY_GITHUB_TOKEN_FILE` point to a protected file with a read-only token. The file contains only the token. For the counts, the connection needs read access to repository metadata, issues and pull requests, and for the commit view, additional content. Do not write access data into the repository.

With [Docker](../../infrastructure/README.md), the tools run in the container. The default image contains Git but neither Flutter nor graphical editors. [Add the Flutter container](#flutter-checks-in-docker) for checks. For editor starts, start the web server directly on this computer.
