# Start Software Factory with a command

## Build on Linux and macOS

Use Flutter 3.50.4 and Dart 3.14.4 on the build host. From the repository root, build a matching native bundle for your OS and CPU.

```sh
sh start.sh --rebuild --build-only
dart tools/checks/check_portable.dart
sh start.sh --offline --no-browser --port 8790
```

Copy the entire printed `.factory/SoftwareFactory-Dart-*` directory with executable permissions. Start `./bin/factory_server portable --offline --no-browser` inside the copy. The bundle includes the Flutter web application, native SQLite library, Dart AOT runtime and project configuration. The target needs no separate SDK. Treat the bundle as internal software. It contains project and worker metadata.

`--ephemeral` lets the native launcher select an available loopback port and print its URL. The portable check compares the Flutter manifest with the package version and, for a clean build, the engine and launcher revisions. It verifies the served asset checksums and reopens a saved test card after restarting the relocated bundle with a disposable profile.

The trial searches for `.factory-dart` in checkouts and `~/.softwarefactory-dart` elsewhere. Multiple databases require an explicit choice. An explicit `--state` or `FACTORY_STATE` overrides the trial defaults and may trigger database migration. Use a disposable directory or a backup copy. The first launch prompts for a password on an interactive terminal. The printed SSH command forwards loopback for another computer. The offline switch skips pilot refresh. It is not a network sandbox.

Every build uses a fresh Flutter output directory. Use `--rebuild` for changes since the latest commit. The earlier `.pyz` package is no longer built.

## Accounts and data

- Before the first change, stop the old server and back up the data folder. Only one server per database.
- The start detects checkouts in the current directory, under FACTORY_ROOT, ~/IdeaProjects/softwarefactory, ~/IdeaProjects/SoftwareFactory and ~/softwarefactory. For several databases, the folder explicitly with `--state /pfad/zur/.factory` Selection. This parameter takes precedence over FACTORY_STATE and the automatic search.
- [Sign in with GitHub](../../docs/projects/github-login.md) in the dashboard. The first person on an empty profile becomes its administrator. Link an existing password account in the terminal first.
- With registered GitHub CLI, the pilot stand is called up in the background at the start. `--offline` skips this call. No releases are given, warp orders are started or PRs merged.
- `--no-browser` suppresses the browser launch. With `--port 8790` Choose another port. Ctrl+C terminates the server.
- The startup file contains the dashboard. For development commands such as `factory run` the following shall apply [CLI instructions](../../README.md).

## English

Run `sh start.sh` from the checkout with Git and Flutter. The launcher caches the build per Git revision. For shared accounts and tasks, leave the original server running and use the printed SSH tunnel command on the client. The host must accept SSH connections.

Back up your data before switching versions. Use `--state PATH` to select an existing data directory. New installations use [GitHub sign-in](../../docs/projects/github-login.md). Use `--offline` to skip the optional GitHub pilot refresh and `--no-browser` for headless operation.
