# Setup check for web and Windows

[Local acceptance](../delivery/local-acceptance.md) · [Public system status](../status.md)

Sign up as an administrator and open **Projects → Setup**. The check starts when you open. Fix reported problems on the affected computer and then select **Check again**. If the PATH or an environment variable has changed, restart the factory beforehand.

## What environment does the factory check?

| Environment | Check | What You Can Do With a Note |
|---|---|---|
| Server and Windows host | Write sample in profile, access to the task table, permission of the database file and readable report folder | Control free storage, access rights and integrated directories. The report folder shall be legible for the course. |
| Browser | Accessibility of the logged-in session, local file selection for JSON reports and support for blob downloads | If there is a restriction, update the browser and re-check the required function. |
| Windows-Host | Access to the security folder or the authorization to create it in the profile | Check location and access rights under data and backups. |
| Local projects | Accessibility of the associated folders and availability of Git | Check the folders under **Projects → Checkouts**. If the operator sets `FACTORY_WEB_CHECKOUTS`, check that file. |
| Flutter tests | Findability of the Flutter SDK via the same search path as at start | The SDK must be present on the executing host. On web servers, this check only appears for local tools activated. |
| GitHub | Depending on the configuration, the GitHub CLI can be found or the attached access file exists, readable and not empty | Check the configured access method. The diagnosis does not test the registration or the repository rights with the provider. |

A web server without local tools and working copies does not need Git or Flutter for the board. Also, a missing GitHub CLI does not block local tasks. In dialogue **Flutter tests** previous results remain legible if Git or the SDK is missing. After the correction with **Reload** on the web or **Refresh** Check again under Windows.

## Results and export

- **Ready** means that the individual sample was successful. A found tool can still have an inappropriate SDK or missing project dependencies.
- **Check** indicates problems with the profile or database. Check the data backup first before making changes.
- **Restricted** concerns an optional function. For example, a missing report folder prevents the loading of previous running reports.

**Export diagnostics** creates `factory-setup.json` in the format `softwarefactory.setup.v1` with UTC time, environment and the result of each check. Web reports also contain the browser checks. Names, paths, accounts, error messages, tokens and free text are left out.

The diagnosis requires a functioning registration. In the event of a start error which already prevents the opening of the profile, it cannot be reached. The writing sample creates a temporary file and removes it again. The check does not install anything, does not change any configuration and does not start any external programs. Public status does not receive additional fields.

## Evidence

- [Server tests](../../packages/factory_server/test/desktop/setup_check_test.dart) Check roles, missing SDK, read-only directories, working profiles and handling GitHub access files.
- [Browser-Tests](../../packages/factory_browser/test/flutter_planning_test.dart) Check the read permission, a narrow view, the actual download and the re-check in the Flutter dialogue.
- [Flutter-Tests](../../apps/factory_dashboard/test/setup/setup_check_panel_test.dart) check the export fields and the release of the start buttons after re-checking.

## Tool diagnosis (513–516)

The joint diagnosis in Web and Windows checks the reported write rights of linked project folders without creating files there. ACLs, free memory and an actual write operation may differ. When set `FLUTTER_ROOT` Compare the Flutter version with the first executable SDK in PATH. For different installations, both metadata files must be readable.

The display includes the logical size of the hosted cache under `PUB_CACHE` Or the standard location. After 20.000 Entries shall be indicated as a lower limit. An existing cache does not guarantee complete dependencies. The size value remains excluded from export.

You can set `FACTORY_CLI_SHA256` to the checksum of your compiled CLI. Get it with `shasum -a 256 "$FACTORY_CLI"` on macOS or `(Get-FileHash -Algorithm SHA256 $env:FACTORY_CLI).Hash` in PowerShell and compare it with the published one. A different value blocks the terminal. Update it with every new version. Keep the file where others cannot write, because the check and the start are separate steps.

## Setup guide

Administrators see **Set up Software Factory** on the start page until the first order exists. It leads through five steps.

1. **Sign in.**
2. **Connect a project.** Choose a folder or [clone a project](project-overview.md#clone-a-project).
3. **Run the first check.** If checks are off or the packages are missing, the guide shows the command to run.
4. **Understand the result.** The guide explains whether the check passed, found problems in the code or could not finish.
5. **Create the first order.** Start with a task, then open its factory job.

In Docker, steps 3 and 4 only appear with the [Flutter container](project-overview.md#flutter-checks-in-docker).

The steps follow what really exists. You can stop at any time and continue later. **Hide guide** applies to all administrators of this installation. **Projects → Setup → Show setup guide** brings it back while there is no order yet.
