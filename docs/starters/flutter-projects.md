# Flutter projects

Software Factory ships without anybody's projects. [Sign in with GitHub](../projects/github-login.md) and it finds your Flutter projects and those of your organizations.

## Your projects in the app

Under **Projects → GitHub-Sync** follow the scan or repeat it. Under **Projects → Repositories** search by repository, key or package. The search ignores capitalization, spaces, hyphens and underscores. Other people on the same installation do not see your projects. Its administrators can.

The scan reads repositories that you own and repositories of [your organizations](../projects/github-login.md#organizations) that you can write to. It skips forks and repositories other people invited you to. A project counts as Flutter when a `pubspec.yaml` contains `dependencies.flutter.sdk: flutter`. Apps have a `lib/main.dart`, packages do not. The factory takes one main project per repository and prefers one outside `example/` folders. The [GitHub-Sync guide](../platforms/windows.md#github-sync) explains results and errors.

The scan does not clone repositories, run project code or grant GitHub rights.

## Your projects on the command line

The CLI checks any local Flutter folder without registration:

```sh
dart run packages/factory_cli/bin/factory.dart plan --local ../my_app
```

See [local Flutter projects](../platforms/local-flutter.md) for monorepos and running the checks.

## The bundled catalog

[config/projects.yaml](../../config/projects.yaml) lists the factory itself and invented samples of the account `sample_apps`. Tests and guides use them, and the repositories do not exist. A key such as `demoexpenses` in a guide stands for your own project.

To give the CLI and Warp fixed targets, replace the samples in your fork with your own repositories. Each entry needs `repository`, `name`, `type` and `scope`, and `directory` when the package is in a subfolder. Then update the generated configuration:

```sh
dart run packages/factory_cli/bin/factory.dart sync --write
```
