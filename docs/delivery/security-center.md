# Find packages with known vulnerabilities

As an administrator, open **Projects → Security**. It compares the packages of your connected projects with the public OSV database.

## Read the findings

1. Check **Test scope** and the date. If a lock file is missing, connect the folder and create `pubspec.lock`.
2. Search by project, package, CVE or GHSA. **With CVE** shows findings with a CVE number, **Indirect** packages that another package brought in.
3. Compare the installed with the fixed version. The OSV address leads to details. The same finding in two projects counts twice.
4. Check whether your app uses the affected part. The risk level comes from the report. **Unknown** means it has none. Software Factory cannot tell whether the code runs in your app.

The bell shows up to 50 findings to administrators, the most severe first, and later only new ones. The public [status page](../status.md) never shows them.

## Install a security update

Choose **Checking security update** for a direct package. It uses the [package manager](../projects/dependency-manager.md) and needs [permission to run checks](../projects/project-overview.md#allow-flutter-checks) and a folder without uncommitted changes.

- The newer version is resolved in a temporary copy, within your version limits.
- It stops if the package still has a known finding or a new one appears.
- After analysis and tests pass, you see all changes, including indirect packages.
- Only **Take over the lock file** writes the file. The versions are compared with OSV again first. Changed files, another commit or an old preview block it.
- Findings in other packages can remain.

For an indirect package, find the package that brings it in with `flutter pub deps` and update that one. Version limits and special package sources are never changed for you.

## Data and limits

The [OSV export for pub](https://osv-vulnerabilities.storage.googleapis.com/Pub/all.zip) is downloaded over HTTPS, see the [OSV documentation](https://google.github.io/osv.dev/data/). Your package list and paths stay on the computer. An update can contact your package server unless you use the local cache.

The data is stored as `osv-pub.zip`, checked about every ten minutes and downloaded again after 24 hours. **Refresh OSV** does it now. Without a connection, the old data is used with a warning. Without valid data, the risk is unknown. Updates need data from the last 24 hours.

Direct, indirect and development packages from pub.dev are covered. SDK, Git, path and private packages, Gradle, CocoaPods and system packages are not. An empty list is no guarantee.
