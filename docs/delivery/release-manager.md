# Build and publish a release

As an administrator, open **Projects → Releases** and choose a trusted Flutter project. Tools run on your computer on Windows and on the server on the web, where [checks must be allowed](../projects/project-overview.md#allow-flutter-checks).

![Release Manager with version proposal, changelog, build and release](../previews/release-manager.png)

*Example data. The version shown was not published.*

## 1. Version and changelog

The proposal starts from the highest stable Git tag, `v1.2.3` or `1.2.3`, in your folder. Fetch tags first. Without a tag, the version in `pubspec.yaml` counts. Merge commits are ignored.

| Commit since v1.2.3 | Proposal |
|---|---|
| `fix: fix rounding` | 1.2.4 |
| `feat(filter): add search field` | 1.3.0 |
| `feat!: change data format` or `BREAKING CHANGE:` | 2.0.0 |

The biggest change decides. A build number grows by one, and a version that is already high enough stays. Only stable versions such as `X.Y.Z` or `X.Y.Z+N` are supported. The tag has no build number.

**Prepare version** shows the change and **Write version** writes the line in `pubspec.yaml`. Commit and push it yourself, then choose **Reload the release**.

The changelog is a draft from your commit titles. Remove internal details and add migration notes. Reloading creates a new draft. The changelog file in your project does not change.

## 2. Build

Choose a target and confirm **Starting the build**. Tracked files are copied to a temporary folder, then analysis, tests with coverage and the build run there with your account's rights.

| Target | Result | Needs |
|---|---|---|
| Web | ZIP of `build/web` | Folder `web` |
| Android | Release APK | Android SDK and folder `android` |
| Windows | ZIP of the x64 release folder | Windows with the Flutter desktop tools |
| Flutter package | ZIP with `lib`, manifest and accompanying files | A registered Flutter package |

Apps need a tracked `pubspec.lock`. Untracked files, packages outside the folder and your own signing setup can prevent a build. Coverage must be measured but has no minimum. Nothing is sent to pub.dev, Google Play or the Microsoft Store.

Results are in `release-builds/<build ID>/` in the profile. The last 15 are listed, older files stay on disk. On the web, choose **Download build**. Compare the checksum with `Get-FileHash -Algorithm SHA256` on Windows or `shasum -a 256` on macOS. Check signature and contents as well.

### Proof file

A `proof.json` is written next to each package. Check it with the downloaded file and the 40-character commit you expect:

```sh
factory proof MANIFEST ARTIFACT COMMIT
```

A matching checksum does not prove who built the file, so confirm commit and origin separately. `factory.artifact.v1` needs the Python version it names. `factory.artifact.v2` is written when Python is missing or `FACTORY_DART_SELF_CHECK=1` is set. It records the Dart runtime and ties every packaged file to a checksum. Both need the Flutter version, the file and passed checks for the same commit.

## 3. Publish on GitHub

Your account needs write access and the commit must be on GitHub. Without GitHub sign-in, the operator enables the project in `FACTORY_GITHUB` on the web.

1. Check changelog, file, checksum and target and tick the three points. Changing the text clears them.
2. Choose **Approve GitHub release**. Check the commit and type repository and tag exactly, for example `sample_apps/demoexpenses@v1.1.0`.
3. **Publishing now** writes to GitHub. This is tied to your session, build and checksum. Start again after a restart or a new build.
4. Software Factory checks repository, account and commit, creates a draft, uploads the file, compares its checksum, creates the tag and publishes. Existing tags are never moved. A new tag can start GitHub Actions.

**If publishing stops**, a draft, file or tag may remain, or the release may already be public. Look at releases and tags on GitHub before trying again. Nothing is deleted automatically.

[GitHub releases API](https://docs.github.com/en/rest/releases/releases) · [Release files API](https://docs.github.com/en/rest/releases/assets)
