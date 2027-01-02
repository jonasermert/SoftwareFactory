# Project terminal for Flutter and Dart

On the web you open as an admin **Terminal** In navigation. Under Windows is located **Terminal** In the header. Select a linked checkout and start with `cli info`. The session shows output, duration and exit code. With the arrow keys ↑ and ↓ you scroll through the last ten orders of the selected project.

The terminal will run one shared CLI command per call. Interactive menus, password inputs, shell commands, device IDs and freely selected directories are not accepted. The two surfaces address the same factory interface. The browser starts the program on the server. The Windows app uses its local engine.

## End of session

When logging out, changing passwords, changing account rights or revoking, the engine removes the associated orders from the visible history and requests the process cancellation. As long as orders are available, it also checks expired sessions once per second. Another session of the same account remains active in case of a targeted withdrawal. Files already written are preserved.

## 1 · CLI prepare

Software Factory does not include a project CLI. You need the source of your own Dart CLI that supports the [commands below](#2--trying-commands) and prints its name and version for `--version`, for example `mycli 1.2.0`. Run the first commands in its checkout and use the Dart SDK from its pubspec. Replace `bin/cli.dart` with its entry point. The program must fit the operating system and the architecture of the factory. Put it outside of managed projects.

### Windows with PowerShell

```powershell
dart pub get
New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\FactoryTools"
dart compile exe bin/cli.dart -o "$env:LOCALAPPDATA\FactoryTools\cli.exe"
$env:FACTORY_CLI = "$env:LOCALAPPDATA\FactoryTools\cli.exe"
& $env:FACTORY_CLI --version
[Environment]::SetEnvironmentVariable("FACTORY_CLI", $env:FACTORY_CLI, "User")
```

Start the updated factory with the new environment. Linked under **Projects** the registered repository. The Windows app requires a version with an integrated terminal. An existing installer only gets the function through a new build.

### Web on Linux or macOS

```sh
dart pub get
mkdir -p "$HOME/.local/bin"
dart compile exe bin/cli.dart -o "$HOME/.local/bin/cli"
export FACTORY_CLI="$HOME/.local/bin/cli"
"$FACTORY_CLI" --version
export FACTORY_WEB_CHECKOUTS="$HOME/factory-checkouts.json"
```

The JSON file arranges keys `config/projects.yaml` absolute repository roots on the host. Example of own local checkout

```json
{"demoexpenses":"/home/you/projects/demoexpenses"}
```

Restart the Web service with these variables. Docker requires the CLI, checkouts, JSON file and required SDKs **In containers** available. Use Linux paths and a suitable Linux binary file there. Do not include access data or Docker sockets for the terminal. The private CLI is not part of the public image.

## Start test

When opened and each project change, both clients show the status of the CLI file, the checked Git commit, and the releases for generators and test runs. **Start-up ready** means that the file and the folder exist. Only `cli --version` tests the program itself. Select **Reload** after changing the host. Each start checks the checkout again.

## 2 · Trying commands

| Target | Command |
|---|---|
| Version and Help | `cli --version`, `cli --help` |
| Package and configuration | `cli info`, `cli config validate` |
| Build goals and assets | `cli build list`, `cli assets check` |
| Explaining Packet Dependency | `cli deps why collection` |
| Inspect the workspace | `cli workspace list --format json` |
| See scope of the test | `cli workspace check --changed --dry-run` |
| Show new files in advance | `cli generate feature login --dry-run` |

Link the expected Git origin for retrieval and push. The factory checks the project allocation at every start. A registered package subfolder is used as a working directory. The browser cannot specify another program file.

## 3 · Extended rights optionally activate

Both lists contain project keys separated by commas without spaces. By default, they are empty. Changes require restarting the host.

| Variable | Effects |
|---|---|
| `FACTORY_CLI_WRITE` | `generate model`, `provider`, `feature` and `module` without dry run in a temporary directory and confirm individually |
| `FACTORY_CLI_TRUSTED` | `check`, `check --profile strict`, `flutter check`, `dart check`, `workspace check --changed` and `deps get --offline` Directly executed |

Example of Generator Sharing in PowerShell

```powershell
$env:FACTORY_CLI_WRITE = "demoexpenses"
[Environment]::SetEnvironmentVariable("FACTORY_CLI_WRITE", $env:FACTORY_CLI_WRITE, "User")
```

For the web service set analog `export FACTORY_CLI_WRITE=demoexpenses`. Only share your own verified working copies. The programs run with the file rights of the factory process. SDKs and tests can run project code and modify files. Use your own restricted operating system user and also check the local CLI configuration. The command catalog is not an operating system sandbox. The output may contain local paths and project data.

For `cli generate model user_profile` the terminal shows the new files first. Only the button **Apply preview in …** copies them into the project. Allowed up to 32 New Dart files under `lib/` and `test/` together not more than 24.000 Byte. The plan expires after five minutes. Re-check with a changed package configuration, a new HEAD or existing destination file. Also check unversioned files with `git status --short`. Takeover generates neither a git commit nor a push.

## Protection of terminal output

Both surfaces receive only completed lines or the rest at the end of the process. The service replaces typical token, password and authorization lines with `[redacted]`. Oversized lines above 64 KiB are discarded. If a generator preview contains a recognized secret, it cannot be adopted.

The patterns recognize known formats. Freely worded confidential texts may still be visible. Do not enter secrets as a command argument and check the output before sharing.

## 4 · Acceptance and diagnosis

Run the terminal suite inside `packages/factory_server`, then use the Dart operator with an absolute path to the trusted CLI binary.

```sh
dart test test/desktop/terminal_test.dart
factory cli-smoke "$FACTORY_CLI"
```

Under PowerShell, the second call is `factory cli-smoke $env:FACTORY_CLI`. The test uses a temporary project with local Git repository and new profile. The version, package info, dry-run, preview and confirmation of a model are tested. The test data is then removed. The test with the real CLI must be carried out separately from the test program.

- **Web** · Build the dashboard and run the [browser checks](../architecture/pure-dart-migration.md#compiled-dashboard-checks).
- **Windows** · In `apps/factory_windows` with `flutter test test/dashboard/projects/project_terminal_test.dart` check. Then the Windows build [Instructions](../platforms/windows.md) Create.
- **CLI missing** · Check the absolute path and execution rights of the service account. Do not use a global batch file as a replacement for the EXE.
- **Working copy missing** · Linking, Git origin, commit, package name and pubspec.yaml check.
- **Time limit** · A maximum of 10 minutes shall be given to the order. Cancels the process, but does not reset already changed files. Closing the view alone does not cancel the order.
- **History** · The engine holds a maximum per order 32.768 Sign back. After ten minutes, completed orders are discarded on the next access. The audit entry contains account, project, task ID and command category, not a full output.

## Structured diagnosis (521–530)

`cli --version` in the factory terminal and after completion **Reload** Selection. The factory assigns successful commands of the same session, project and program file to the observed version. The assignment compares file metadata. For a binding check of the file also set `FACTORY_CLI_SHA256`. Observations are made with jobs. You do not extend permissions.

The API delivers in the catalogue `capabilities` in the order of `commands`. The arguments describe fixed values, options, package names and generator names. Each order shall bear the schedule `softwarefactory.cli.v1`, an ID, an audit counter for output and state changes, the argument profile, the exit code and a action indication.

| effect | Effects |
|---|---|
| inspect | Read project information or diagnoses |
| dry-run | Showing the scheduled sequence |
| staged | Run the generator in the temporary directory and confirm the takeover separately |
| toolchain | Launch shared local tools that can modify files or caches |

An example of the evaluation of an already known exit code in the local terminal is

```sh
dart run packages/factory_server/bin/factory_server.dart cli-contract demoexpenses "cli check --dry-run" --exit-code 64
```

The command checks the allowed syntax and explains the passed code. It does not run the CLI. **Reload** Shows the current course of your own session. After a change of session, the start and end of the process can be assigned via the complete order ID in the admin audit. There, it is `cli.finish` the project with ID, process status and code. A later takeover continues to generate `cli.apply`. In the event of a host crash, the termination may be missing. Expenditure and previews are limited to the original session.

## Propose a data source contract

In the Dart dashboard terminal, select an authorized project and run `cli generate feature notes_contract --dry-run`. The catalog invokes the regular CLI feature generator. On success the factory adds a proposal with a `NotesSource` interface, a map-backed fake, a local JSON adapter and the same two tests for each implementation. No files are installed by the dry run.

On a host with write permission for that project, omit `--dry-run` to see the complete staged result. Inspect the feature files and both proposed files under `lib/notes_contract/` and `test/notes_contract/`. Existing targets or generator collisions block the preview. Confirm only after reviewing the diff. The terminal does not edit dependencies. The target needs `package:test` as a development dependency.

Run `dart run test:test test/notes_contract/source_test.dart` in the target checkout. Both implementations must preserve Unicode and distinguish a blank title from a missing record. The [HTTP example](../../examples/http_contract/README.md) extends the pattern with retries and validation errors.
