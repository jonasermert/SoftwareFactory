# Update packages

As an administrator, open **Projects → Packages**. It lists the packages of your connected projects.

## Compare versions

1. Search for a package or project. **Version differences** shows packages with different versions in at least two projects. **Dev** shows development packages only.
2. Choose **Opening the package check → Checking packages** in a project. Flutter asks the package server. Close the dialog. **Updates** now shows newer versions, as long as the lock file has not changed since.
3. Compare the range in `pubspec.yaml` with the version in `pubspec.lock`. A resolvable version may need a wider range, which you change yourself. No update shown does not prove that a package is current.

Direct and development packages with simple version ranges can be updated. SDK, Git, path and other special sources cannot. A lock file is required.

## Update one package

Analysis and tests run project code with your account's rights. The copy protects your files, but it is not a sandbox. Only use trusted projects.

1. Commit your changes and check branch and folder. Choose **Checking for updates** on the package. You can limit it to the local package cache.
2. **Starting test** copies the tracked files and the lock file to a temporary folder. One update runs at a time and you can stop it.
3. These commands run in the copy. An error or an unchanged version stops the update.

   ```sh
   flutter pub upgrade --no-example PACKAGE
   flutter analyze --no-pub
   flutter test --no-pub --reporter expanded
   ```

4. Check all version changes, including indirect packages. Only **Take over the lock file** changes `pubspec.lock` in your folder. The preview is valid for 15 minutes in your session. Project, commit and lock file are checked again.
5. Then `flutter pub get --offline --enforce-lockfile --no-example` runs. If it fails, the new lock file stays and the error is shown. Check the package cache.

`pubspec.yaml` is never changed and no commit is created.

Untracked source files, links, submodules, local overrides and path packages outside the folder can prevent an update. The copy may have 512 MB, the lock file 256 KiB and 4,000 lines.
