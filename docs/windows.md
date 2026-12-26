# Software Factory for Windows

To work through the open Windows checks on a test PC, follow the [Windows checklist](windows-checkliste.md) (German).

## Local Dart builds

Use Flutter 3.50.4, Visual Studio with Desktop development with C++ and the Windows SDK on Windows x64. From a trusted checkout, run `./scripts/build-windows.ps1 -TestWindow` for the Dart ZIP under `.factory/dart-windows/portable`. Run `./scripts/package-windows.ps1` with Inno Setup 6 for the ZIP, installer and checksums under `.factory/dart-windows`. Both packages use the same Flutter views and a private Dart engine pipe. The installer uses a separate application identity and the default profile is `%LOCALAPPDATA%\SoftwareFactory-Dart`. An explicit FACTORY_STATE takes precedence. Test on a copy before opening existing profiles.

The Dart installer and portable ZIP use the same [engine resource list](../tools/windows_resources.dart). When adding a worker or skill, review its contents and update the list before packaging. The build rejects missing, empty or linked resources. Keep operator settings outside the checkout. Local changes to a listed file would be copied into a local build.

Add `-Reference` to either build command to reproduce the older Windows package. The release path builds Dart and retains the three existing public asset names. Complete native acceptance before publishing.


[Local build without GitHub Actions](#building-on-windows-yourself) · [Data and updates](#data-updates-and-backup)

[Project overview for Windows and Web](project-overview.md) · Check status, branch, changes, open pull requests and issues filter by project.

## Flutter tests

Open **Projects → Checkouts** and select **Flutter tests** on a linked project card. This feature requires administrator access to the Windows app. Opening the panel only loads local history.

![Flutter tests with sample data for demomeals](previews/windows-checks.png)

### Preparation and start

1. Add Git and Flutter to the Windows account’s PATH. Restart Software Factory and run `flutter --version` in PowerShell to verify the SDK.
2. Use a trusted project. Tests can run code, write files and access the network with your account permissions. If dependencies are missing, run `flutter pub get` in the package directory first.
3. Check the path and select **flutter analyze** or **flutter test**. The engine verifies the Git origin, package and working directory. If the app is in a subfolder such as `app`, select that folder.

| Button | Command |
|---|---|
| flutter analyze | `flutter analyze --no-pub` |
| flutter test | `flutter test --no-pub --reporter expanded` |

### Output, cancelling and history

One check runs at a time. You see the time, progress and console output, and you can pause scrolling. The check goes on when you close the dialog. Open it again and choose **Cancel** to stop the check and everything it started. The limit is 30 minutes. Closing the app cancels a running check.

The history keeps 50 finished runs with time, duration, branch, commit, folder, result and exit code. It also notes whether there were uncommitted changes at the start. Click a run to read its output. Search by commit, branch, `analyze` or `test`. If the project folder is missing, you can still read the history but not start a check.

The last 24,000 characters of each run are stored in `flutter-checks.sqlite3` in the profile folder. Common token formats are masked, but other confidential text can remain. Read the output before sharing it. A board backup does not contain this file. Close the app and copy the profile folder for a full backup.

## Local checkouts

Open **Projects → Checkouts** as an administrator. Git for Windows must be on the PATH. The search works offline with the known projects. For new ones, run [GitHub Sync](#github-sync) first.

![Local working copies with sample data from the Flutter test](previews/windows-checkouts.png)

1. **Scan folders** and choose a folder such as `C:\Users\You\projects` or one repository. Two levels of subfolders and up to 2,000 folders are searched. Choose a smaller folder for anything deeper.
2. Check path and branch of each match. The Git address `origin` on github.com must belong to one of your projects, by HTTPS or SSH. The name and the Flutter dependency in `pubspec.yaml` must match too. Nothing is cloned or changed.
3. Save the folder. Each project has one. When switching to another copy, compare both paths before you confirm. **Unlink checkout** only removes the entry. The files stay.
4. **Refresh status** reads the branch and the number of changes. Search by project, path or branch. The number counts Git entries: an untracked folder can be one entry, a rename two. Submodules and ignored files are left out. External Git filters are off, so the number can differ with Git LFS. Without a branch, the short commit is shown.
5. **IntelliJ IDEA** or **Cursor** opens the Flutter folder. Origin and package are checked before every start. The app looks in the usual folders and on the PATH for `idea64.exe` or `Cursor.exe`. For another location, add its folder to the PATH and restart Software Factory.

| Project | Folder that opens |
|---|---|
| demobooks | `projects\demobooks` |
| demomeals | `projects\demomeals` |
| demonested | `projects\demonested\app` |

If there is an error, run `git remote get-url origin` in the repository. The output can contain credentials. After renaming a repository, run GitHub Sync and update the address. If a drive is missing, the entry stays. `checkouts.json` in the profile holds absolute paths and is not part of board backups. Link the folders again on another computer.

## Version and Updates

Choose **Updates** as an administrator. The dialog shows the installed version and does not contact GitHub by itself.

![Flutter Preview with a simulated update from RC 11 RC 12](previews/windows-updates.png)

1. Sign in with GitHub, or connect it under **Projects → GitHub-Sync**. To look yourself, choose **All releases**.
2. **Include pre-versions** is on if you run a release candidate. The setting lasts until you close the dialog.
3. **Search for updates** looks for tags such as `windows-v2.0.0` and `windows-v2.0.0-rc.12`. A stable version is newer than all its release candidates. Docker tags, drafts and releases without all Windows files are ignored.
4. **Opening the release** opens the page on GitHub. Download and install it yourself. Back up the profile and quit the app first. Afterwards, check the version and your tasks.

A missing download, missing rights and network problems each have their own message. The app also works offline.

## Windows Download and Release

Look for a tag starting with `windows-v` in the [GitHub releases](https://github.com/jonasermert/softwarefactory/releases). If there are only Docker versions, no Windows download exists yet. A Windows release has three files.

| File | Use |
|---|---|
| SoftwareFactory-Setup-x64.exe | Installs the app for your account with a Start menu entry. Close the app first. |
| SoftwareFactory-Windows-x64.zip | Unpack everything, then open SoftwareFactory.exe. |
| SHA256SUMS.txt | Compare it with `Get-FileHash .\SoftwareFactory-Setup-x64.exe` in PowerShell. |

The setup is not signed. It installs to `%LOCALAPPDATA%\Programs\SoftwareFactory-Dart`. Your data stays in the separate Dart profile. Back it up before updates.

### Publication for Maintainers

The Windows workflow builds the Dart engine and Flutter runner with read-only permissions. It checks the compiled engine, installer, reinstall and removal before preparing release downloads. A push only verifies. Publication requires an explicit manual dispatch on main with the RC option selected.

After a native build, `dart run tools/windows_stage.dart` requires a clean checkout and a new `.factory/dart-windows/release` directory. It verifies both original hashes, the packaged commit, the Flutter runner and Dart engine paths. It refuses archives containing the compatibility engine. It then copies both files under the public asset names and writes checksums for those names. This step does not publish.

If GitHub Actions is blocked, a maintainer can publish the pre-release **after the merge**. This needs PowerShell 7, Git, a signed-in GitHub CLI and write access to releases.

```powershell
./scripts/publish-windows.ps1
```

The command loads main into a temporary folder, builds the packages, publishes all three files on GitHub and removes the folder.

![Flutter Desktop Preview with Sample Data](previews/windows-desktop.png)

## Launching the desktop app

1. Open a successful [Windows workflow run](https://github.com/jonasermert/softwarefactory/actions/workflows/windows.yml) and download **SoftwareFactory-Windows-x64** under **Artifacts** within 14 days. GitHub may wrap the package in an additional ZIP file.
2. Unpack all ZIP levels. Keep `SoftwareFactory.exe`, the DLLs and the folders `data` and `engine` together.
3. Start `SoftwareFactory.exe` and [sign in with GitHub](github-login.md). Then the overview opens.
4. Under **Projects → Repositories** search for one of your projects. Tasks are still there at the next start.

The portable app for Windows 10 and 11 x64 is not signed. If Windows reports a missing Visual C++ DLL, install the [Microsoft Visual C++ Redistributable for x64](https://aka.ms/vs/17/release/vc_redist.x64.exe). Only use packages that you built or that come from your own workflow.

Run `./SoftwareFactory.exe --task /tasks/42` from the application folder to
open task 42 in a new window. Sign in in that window. The task opens only when
it is available to the signed-in account in the active profile. After signing
out or changing profiles, the next sign-in opens the overview.

## Surface and system integration

Windows and Web use the same [FactoryApp](../apps/factory_dashboard/lib/main.dart) and the same [Theme](../apps/factory_dashboard/lib/design.dart). Flutter bundles Geist, Geist Mono and their OFL license from the shared dashboard package. Both Windows packaging paths check the registered font families and files before creating an installer. Layout and navigation adapt to the window width.

- The window shows overview, projects, tasks, agents, runs, GitHub, analysis and knowledge.
- GitHub links open in your browser. Exports use the Windows save dialog.
- The engine runs as a child process of the app and talks to it through a private pipe. It opens no network port and ends with the app.
- Knowledge search needs an index and `FACTORY_KNOWLEDGE`. Flutter and other build tools are not included.

## GitHub-Sync

Open **Projects → GitHub-Sync** as an administrator. It loads your Flutter projects from GitHub. Without it, the included project list is used.

![GitHub Sync in Flutter Test with Sample Data](previews/windows-github-sync.png)

### Setting up the connection

- **GitHub CLI**: run `gh auth login --hostname github.com --web` in PowerShell once. Then choose **Use the signed-in GitHub CLI**. Software Factory never reads the token.
- **Your own GitHub App**: turn on [device flow](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-user-access-token-for-a-github-app) and install the app for your repositories. It needs read access to metadata and contents, and to issues and pull requests for details. Enter the public client ID and confirm the code on `github.com/login/device`. Check the name of the app there. Never enter a client secret.

The first sync starts at once, later ones once per app start after an administrator signs in. A switch turns this off. **Now synchronize** starts a sync by hand. If the connection has expired, disconnect and connect again. Disconnecting removes the app token or stops using the CLI, but does not sign the CLI out. Revoke the app separately on GitHub.

### Results

The default branch of your own public and private repositories is searched. Forks are skipped. Flutter projects are recognized by `pubspec.yaml`, also in subfolders, with one main project per repository. Nothing is cloned or run, and GitHub is not changed.

The last 20 syncs are listed. A renamed repository keeps its project. **Not available** can mean missing rights, a deleted repository or no Flutter project. Tasks stay. If a sync is cancelled or fails, the last complete result stays.

`github-catalog.json` in the profile contains project names, folders, history and cache, including private names. Board backups do not contain it, so close the app and copy the whole profile. The app token is in the Windows Credential Manager and belongs to this profile path. Connect again on a new computer.

## Window and start

After signing in, open **Window and start** at the top. The web version does not have it.

![Flutter Preview of Windows Options with Sample Data](previews/windows-settings.png)

| Option | Effect |
|---|---|
| **Minimize in the info area** | Off by default. Hides the window when you minimize it. Windows remembers this for your account. |
| **Always in the foreground** | Keeps the window above others until you turn it off or quit. |
| **Starting with Windows** | Off by default. Starts this copy of the app when you sign in to Windows. You still sign in to the app. |
| **Hide** | Hides the window now. You stay signed in, so sign out or lock the computer to protect your data. |

Click the golden icon next to the clock to bring the window back. It may be behind the arrow for hidden icons. A right click opens a German menu to show, hide (**Ausblenden**) or quit (**Beenden**) the app. The X also quits the app. Without the icon, minimizing uses the taskbar as usual.

**Starting with Windows** applies to your Windows account, whoever uses Software Factory. It writes the entry `JonasErmert.SoftwareFactory` to `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`. Turn it off before moving or deleting a portable copy. If Windows blocks it, check the startup apps in the Windows settings.

### Windows test

`./scripts/build-windows.ps1 -TestWindow` checks before packaging that the window appears with a temporary profile, the engine creates its database and the window closes normally. It does not change the startup entry.

To check it yourself, hide the window, bring it back with the icon and quit it from the menu. After a restart, minimizing must be remembered and **Always in the foreground** must be off. The [Windows checklist](windows-checkliste.md) lists all steps.

## Data and backups

After signing in, open **Data & backups** at the top. It is for administrators of the desktop app. The web has [its own backups](board-backups.md).

![Flutter Preview of Data Management with Sample Data](previews/windows-storage.png)

You see folder, size, versions, number of tasks and how often the engine restarted. **Refresh** checks the database again.

### What backups are created?

Backups are in the folder `backups` of the profile. They contain accounts with password check values, tasks, history and pilot data, but no sessions. They are not encrypted, so protect them and copy important ones to another drive. Back up reports, knowledge index and project folders separately.

| File starts with | Created | Kept |
|---|---|---|
| daily | On the first use each day | The last seven days |
| manual | With **Secure now** | Until you delete it |
| before-restore | Before an import or restore | Until you delete it |
| migration | Before an old board is changed from format 0 to 1 | In the original format, separately |

The daily backup lacks later changes of the same day. Choose **Secure now** before big changes. The app uses format 1 and refuses newer ones. A migration copy is not in the list. To try again, put it into a new folder as `board.sqlite3` and choose that folder as the profile.

### Recovery

1. Choose the clock icon next to a backup. Check the file name and that you can sign in to an account from that time.
2. Confirm. The backup is checked, the current board is saved and the data is replaced in one step. An error changes nothing.
3. Sign in again. To undo it, restore the matching `before-restore` file. If you cannot sign in, copy that file into a new profile as `board.sqlite3` and start the app with `FACTORY_STATE`.

### Take over Docker data

Only import your own SQLite files. The import replaces the data of the active profile. To try it first, choose an empty folder with **Change the folder**.

For the Python reference service, use the original project name in place of PROJECT. Confirm the board volume before export. Use a new filename to avoid overwriting an earlier backup. For the Dart service, use the dashboard backup and download controls.

```sh
docker compose -p PROJECT -f compose.reference.yaml exec dashboard python -c "import sqlite3,pathlib; p=pathlib.Path('/data/desktop-export.sqlite3'); p.touch(exist_ok=False); src=sqlite3.connect('file:/data/board.sqlite3?mode=ro',uri=True); dst=sqlite3.connect(p); src.backup(dst); dst.close(); src.close()"
docker compose -p PROJECT -f compose.reference.yaml cp dashboard:/data/desktop-export.sqlite3 ./desktop-export.sqlite3
```

Copy the file to the Windows PC. Choose **Data & backups → Import SQLite**, select it and confirm. The Docker database does not change, and the two installations do not synchronize. Delete the copy afterwards or keep it protected.

### Folder and restart

**Change the folder** opens a separate profile and moves no files. Choose the folder in the Windows dialog. The app remembers the selection in `%LOCALAPPDATA%\SoftwareFactory-Dart\selected-folder.txt`. If the drive is missing, connect the disk or rename this text file when the app is closed. A set environment variable `FACTORY_STATE` has priority and deactivates the folder selection.

After an unexpected process end, the app restarts the engine at most three times per minute. Waiting times are one, two and three seconds. Then choose **Retry**. You have to sign in again, and unsaved changes are not sent a second time. Check the last saved state first.

## Data, Updates and Backup

An installation built with Dart stores its data in `%LOCALAPPDATA%\SoftwareFactory-Dart`. Older packages used `%LOCALAPPDATA%\SoftwareFactory`. Reports are in the subfolder `runs`. Set `FACTORY_STATE` to use another local folder. Docker data and accounts of an earlier installation are not taken over.

To update, close the app and copy the whole data folder. Unpack the new ZIP into its own folder and start the new app. Your data is outside the program folder. Never copy a database while the app is running.

## Building on Windows Yourself

Use PowerShell 7, Flutter 3.50.4, Visual Studio with **Desktop development with C++** and a Windows SDK. The first build needs internet access. Install Inno Setup 6 to create an installer.

To verify the Windows asset bundle independently of the C++ runner, run these commands from the repository root with the locked workspace resolved. This checks font registration and the license. A native Windows build and a visual check remain necessary.

```powershell
Push-Location apps/factory_windows
flutter build bundle --no-pub --target-platform=windows-x64
Pop-Location
$env:FACTORY_WINDOWS_ASSETS = "apps/factory_windows/build/flutter_assets"
dart run test:test tools/test/windows_fonts_test.dart
Remove-Item Env:FACTORY_WINDOWS_ASSETS
```

For the Dart trial, run these commands from a clean checkout.

```powershell
flutter pub get --enforce-lockfile
dart run tools/dart_distribution.dart windows
```

The trial writes the portable ZIP, installer and checksums to `.factory/dart-windows`. It has a separate application ID and profile. The packaging check starts the staged GUI against a temporary profile, waits for a visible window and the database, and asks that process to close. Never point a trial at your only copy of production data.

The compatibility build requires Python 3.12 x64 for PyInstaller. The PowerShell entry points forward to Dart. Run `./scripts/build-windows.ps1 -Reference` for the portable ZIP or `./scripts/package-windows.ps1 -Reference` for the full installer from the exact ZIP contents. The latter runs the window check and writes `SHA256SUMS.txt` alongside both binaries in `.factory/windows-build`. The unpacked app includes its engine. Publication remains an explicit, separate command.

The [Workflow](../.github/workflows/windows.yml) runs on matching pull requests, on changes to the RC-11-Release note on main and manually over **Run workflow**. It uploads Setup, ZIP and checksums as an action artifact. For Windows RC 11 In addition, the above-described publication procedure applies.

## English

Administrators can start **Flutter tests** on a linked worktree. Install Flutter on PATH and resolve dependencies first. Run only trusted projects. The local console supports cancellation and keeps the last 50 results per project, including commit, duration and a limited log. The file flutter-checks.sqlite3 is separate from the board backup.

On Windows, administrators can use **Projects → Checkouts** to scan a folder for existing Flutter worktrees. Install Git for Windows and select a trusted folder. Confirm each match to save its path in the local profile. Refresh branch and change counts on demand or open the verified Flutter package in IntelliJ IDEA or Cursor. Disconnecting leaves the files intact.

Windows administrators can connect an authenticated GitHub CLI or use their own device-enabled GitHub App under **Projects → GitHub-Sync**. The first sync runs immediately. Later scans can run automatically after admin sign-in or on demand. The desktop catalog tracks owned Flutter repositories by ID, excludes forks and preserves unavailable entries. Back up github-catalog.json with the profile. App credentials stay in Windows Credential Manager. Reconnect on a new PC.

**Data and recovery.** Administrators can use **Data & backups** to inspect the local database, save snapshots and import trusted SQLite copies. A restore replaces accounts, tasks and pilot data and signs users out. Sign in with credentials from the imported database. Seven daily backups are retained. Profile changes do not move files. A crashed engine is restarted up to three times per minute without replaying writes.

**Window preferences.** Open **Window and start** to control minimize-to-tray, session-only always-on-top and optional sign-in startup. Click the tray icon to restore the window. Closing the window exits the app. Disable startup before moving or deleting a portable installation.

Download **SoftwareFactory-Windows-x64** from a successful Windows Desktop workflow run. Extract the complete archive and launch **SoftwareFactory.exe**. [Sign in with GitHub](github-login.md) on first use. Windows and web share one Flutter theme and widget tree. The bundled engine runs locally without Docker or an HTTP listener. Back up the entire data directory under `%LOCALAPPDATA%\SoftwareFactory` with the app closed. Run `./scripts/build-windows.ps1 -Reference` from the checkout in PowerShell 7 to build the unsigned portable ZIP.

## Measuring installation

For a fresh, disposable Windows x64 account, start `dart run tools/windows_acceptance.dart --mode hardware` from the exact clean revision before installing the Dart build. The observer expects `%LOCALAPPDATA%\Programs\SoftwareFactory-Dart\engine\bin\factory_server.exe`. Use `--reference --mode hardware` for the separate compatibility build. Choose `vm` or `emulated` for those environments. The observer never installs or removes software. Complete the interactive setup in its default folder without starting the app, then confirm in the terminal. The test checks the registry version, runs an offline Flutter test in a new local fixture, reopens a temporary profile and probes a backup after writing another task.

On a fresh GitHub-hosted Windows runner, the workflow uses `dart run tools/check_distribution.dart windows-compatibility` or `dart run tools/check_distribution.dart windows` for silent install, reinstall and removal checks. Both refuse existing installations and compare the temporary profile inventory across reinstall and removal. The comparison covers file contents, relative names and directories, including earlier backups and reports. The Dart check also removes the application between a verified detached backup and a fresh install. It restores into a new disposable profile and checks the original files again after two cold starts. Compatibility reports go to `.factory/platform`, trial reports to `.factory/dart-platform`. Check the commit and target before importing either report.

For a packaged engine alone, run `dart run tools/windows_probe.dart legacy PATH_TO_FACTORYENGINE_EXE` or `dart run tools/windows_probe.dart trial PATH_TO_FACTORY_SERVER_EXE`. This opens a fresh temporary profile twice and checks setup, login, backups, history, version, projects, task persistence and logout. It never runs the installer.

### Recovery without setup

Run `dart run tools/desktop_recovery.dart "C:\path to\engine\bin\factory_server.exe" 12` on a complete Dart package with its config and factory directories. Choose 1–20 cold starts. The probe creates two disposable profiles, compares the restored tasks, comments, milestone membership and personal startup view with the snapshot, checks login and integrity after each restart and removes its temporary data. An invalid database or missing confirmation must leave the new profile unchanged. Importing the valid backup must revoke access and restore the original account.

This command never runs an installer. Record the OS, package revision and restart count separately. Only the clean Windows runner performs the additional uninstall and install between export and recovery. The recovery probe does not measure long-term resource consumption.

### Upgrade and return to the previous engine

Keep two independently verified packages in separate directories. Each launcher must have its own engine directory, configuration and `factory-commit.txt` from the build. Use a disposable test account. The following example requests two cold starts after recovery.

```powershell
dart run tools/desktop_recovery.dart upgrade "C:\Trial\previous\engine\bin\factory_server.exe" "C:\Trial\candidate\engine\bin\factory_server.exe" 2
```

The previous engine creates a temporary profile and saves two snapshots outside it. A second card blocked by the first separates the first recovery point from the last state before upgrade. The probe identifies each new manual backup by comparing inventories and checks the file size and SHA-256 before copying it. The candidate opens that profile, writes a revision, restarts and rejects both a stale edit and a closeout based on the old milestone token. For rollback, the previous engine imports the earlier snapshot into a fresh profile. It never opens the upgraded database. The probe checks the account, task history, file digests and database integrity. A missing or repeated build identifier stops the run before launch.

After the first import, the probe restarts and checks that an unconfirmed restore leaves the board intact. It then uses the automatic safety copy to undo the import and the next safety copy to redo it. Each reversal verifies the checksum, sign-out, rejection of the replaced password and the exact task history, milestone and view filters. The final import restores the second snapshot. Every cold start must show both original cards, their dependency and their history without the candidate-only edit. The probe checks that the original database and both external copies retain their byte digests. All profiles are disposable.

The probe also checks the SQLite files beside each recovery point. A nonempty write-ahead log or rollback journal can contain changes outside the main file's SHA-256. The probe refuses to count such a file as an independent snapshot. It also rejects links and directories in place of SQLite side files. With a matching checksum on a disposable copy, the candidate must reject both journal cases while preserving the original board, checksum and journal contents. Keep the affected files together for diagnosis. Do not remove journals to force a recovery check to pass.

This exercises the engine and its data format. Run the separate [installation and platform checks](platform-acceptance.md) on Windows as well.

### Compare the desktop engine with the React reference

Build the retained reference with `npm run build` in `apps/web`. In a clean terminal without operator settings, run the following from the repository root with a trusted Dart engine. Replace the executable path with the installed location.

```powershell
$env:DART_TEST_DESKTOP_BINARY = "$env:LOCALAPPDATA\Programs\SoftwareFactory-Dart\engine\bin\factory_server.exe"
$env:FACTORY_BROWSER = 'chromium'
Set-Location packages/factory_browser
dart test -r expanded test/desktop_comparison_test.dart
```

Repeat with `firefox` and `webkit` using the respective Playwright browsers. Their uppercase environment variables may select explicit executable paths. The test replays the React client’s task mutations over a private desktop pipe. It also compares API refusals for a dependency cycle, blocked moves and archiving an unfinished prerequisite. The desktop process uses the repository configuration and a disposable database. It never receives web cookies. The comparison covers task data, conflict handling and restart. It saves and renames a personal startup view, rejects edits and deletion using outdated revisions, then reloads the board. The browser and the restarted desktop must agree on the view, event history and the dependent card. Reset must reveal its prerequisite again. Window behavior and installer packaging have separate checks.
