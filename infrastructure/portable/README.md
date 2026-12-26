# Start Software Factory with a command

## Native trial on Linux and macOS

Use Flutter 3.50.4 and Dart 3.14.4 on the build host. From the repository root, build a matching native bundle for your OS and CPU.

```sh
sh start.sh --rebuild --build-only
dart tools/check_portable.dart
sh start.sh --offline --no-browser --port 8790
```

Copy the entire printed `.factory/SoftwareFactory-Dart-*` directory with executable permissions. Start `./bin/factory_server portable --offline --no-browser` inside the copy. The bundle includes the Flutter web application, native SQLite library, Dart AOT runtime and project configuration. A separate SDK and Python are unnecessary on the target. Treat the bundle as internal software. It contains project and worker metadata.

`--ephemeral` lets the native launcher select an available loopback port and print its URL. The portable check compares the Flutter manifest with the package version and, for a clean build, the engine and launcher revisions. It verifies the served asset checksums and reopens a saved test card after restarting the relocated bundle with a disposable profile.

The trial searches for `.factory-dart` in checkouts and `~/.softwarefactory-dart` elsewhere. Multiple databases require an explicit choice. An explicit `--state` or `FACTORY_STATE` overrides the trial defaults and may trigger database migration. Use a disposable directory or a backup copy. The first launch prompts for a password on an interactive terminal. The printed SSH command forwards loopback for another computer. The offline switch skips pilot refresh. It is not a network sandbox.

Both build paths now use a Dart launcher and a fresh Flutter output directory per build. Dart is the default. Use `--reference` to build or launch the Python archive below. Keep its Python runtime until parity is established. Use --rebuild for changes since the latest commit.

## Reference build on the development computer

In the project folder under macOS or Linux with Git, Flutter (tested with 3.50.4) and Python 3.12 Includes SQLite, scrypt and venv launch.

```sh
sh start.sh --reference
```

The first call creates the Flutter web dashboard and bundles it with the local server and PyYAML as a `.factory/SoftwareFactory.pyz`. Lack of dependencies requires Internet access. The next time you call the same git revision, the existing package starts directly. After a commit, rebuild the script. For uncommitted changes use `sh start.sh --reference --rebuild`.

## On another computer

For one **eigenes Dashboard** Only copy the generated file in downloads. With Python 3.12 Starting.

```sh
python3 ~/Downloads/SoftwareFactory.pyz
```

The package does not contain accounts or reports. Without checkout, it stores the data in `~/.softwarefactory`. For an update, replace the file with the new build after it has been terminated.

For **same data** Run the dashboard on the first computer. When SSH access is set up, execute the SSH command output in the terminal on the second computer. If the hostname is not resolved, use the reachable address of the host. Dort [Opening the Dashboard](http://127.0.0.1:8765). Leave the SSH terminal open. The application itself only listens 127.0.0.1.

## Accounts and data

- Before the first change, stop the old server and back up the data folder. Only one server per database.
- The start detects checkouts in the current directory, under FACTORY_ROOT, ~/IdeaProjects/softwarefactory, ~/IdeaProjects/SoftwareFactory and ~/softwarefactory. For several databases, the folder explicitly with `--state /pfad/zur/.factory` Selection. This parameter takes precedence over FACTORY_STATE and the automatic search.
- [Sign in with GitHub](../../docs/github-login.md) in the dashboard. The first person on an empty profile becomes its administrator. Link an existing password account in the terminal first.
- With registered GitHub CLI, the pilot stand is called up in the background at the start. `--offline` skips this call. No releases are given, warp orders are started or PRs merged.
- `--no-browser` suppresses the browser launch. With `--port 8790` Choose another port. Ctrl+C terminates the server.
- The startup file contains the dashboard. For development commands such as `factory run` the following shall apply [CLI instructions](../../README.md).

## English

Run `sh start.sh --reference` from the checkout with Git, Flutter and Python 3.12. The launcher caches the build per Git revision. Use `sh start.sh --reference --rebuild` for uncommitted changes. Copy `.factory/SoftwareFactory.pyz` to another machine and run `python3 SoftwareFactory.pyz` for an independent dashboard. For shared accounts and tasks, leave the original server running and use the printed SSH tunnel command on the client. The host must accept SSH connections.

Back up your data before switching versions. Use `--state PATH` to select an existing data directory. New installations use [GitHub sign-in](../../docs/github-login.md). Use `--offline` to skip the optional GitHub pilot refresh and `--no-browser` for headless operation.
