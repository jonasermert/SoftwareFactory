# Check projects automatically

**Projects → Monitoring** shows the results of your Flutter projects to administrators. Nothing runs on its own until you set a schedule. The pictures use example data.

![Monitoring on the web](../previews/web-monitor.png)

## Set a schedule

1. Connect the folder, on [the web](../projects/project-overview.md#connect-a-project) or on [Windows](../platforms/windows.md#local-checkouts). On the web, the server also needs [permission to run Flutter](../projects/project-overview.md#allow-flutter-checks). Install the packages with `flutter pub get`.
2. Choose **Setting up timetable**. Check the folder and branch. Only use projects you trust, because checks run their code with the rights of the server or Windows account, uncommitted changes included.
3. Choose analysis, tests or both, and an interval of 15 or 30 minutes, 1, 3, 6 or 12 hours, or a day. The first check runs after one interval.
4. **Check for new local commit** also starts a check when the commit in the folder changes, for example after a pull or reset. Software Factory never fetches or pulls. If several commits arrive at once, the last one counts.
5. Choose **Activate schedule**. **Deactivate schedule** ends it. A running check stops under **Examinations & Packages**.

![Monitoring in Windows](../previews/windows-monitor.png)

## How checks run

- Schedules are looked at about every 30 seconds. Manual and automatic checks take turns, so a long check can delay the next.
- With both chosen, tests run after the analysis even if it found errors. If you cancel the analysis, the tests are skipped.
- Each command may take 30 minutes.
- A different repository, package, path or branch blocks the check. Confirm the schedule again after a wanted change.
- Checks run directly in your folder, not in a sandbox. [Docker](../projects/project-overview.md#flutter-checks-in-docker) uses a separate container.

## Messages and numbers

New failures appear under the bell on the next refresh. A click opens the project. The first view after sign-in stays quiet. There are no emails or push messages.

The success rate counts passed against failed checks. Cancelled checks and package queries do not count. It uses up to 50 checks per project and the last 100 CLI reports. **Error** also shows earlier failures in this range.

## Package versions

**Examinations & Packages → Checking packages** runs `flutter pub outdated --json` and may contact your package servers. It lists installed, resolvable and latest versions and changes nothing. **Package updates** filters projects with updates. See [Update packages](../projects/dependency-manager.md).

## Stored data

Schedules are in `windows-monitor.sqlite3` or `web-monitor.sqlite3` in the profile folder, results in `flutter-checks.sqlite3`. Close the app before copying the folder. If you use Windows and the web, schedule a folder in only one of them.
