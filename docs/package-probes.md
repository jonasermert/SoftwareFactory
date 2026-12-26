# Check a Dart package at a fixed commit

From the factory root, use a trusted package with a clean Git working tree. Supply the exact installed Dart version. The package must have a root `pubspec.yaml` and all dependencies must be available in the local pub cache.

```sh
factory package-check ../my_package 3.14.4 snippets --trusted
```

The command creates a detached local clone at the verified commit, checks the SDK and runs `dart pub get --offline`. The process runs with local user rights. Review the project before granting trust.

| Action | Check |
| --- | --- |
| `snippets` | Format and analyze complete Markdown blocks tagged `dart check` in the root README. |
| `doc` | Create temporary API documentation, check for the HTML index and collect unresolved or unreferenced documentation warnings. |
| `generate` | Run build_runner and list changes visible to Git, including new files. Git-ignored output stays outside the report. |
| `publish-preview` | Run only `dart pub publish --dry-run` and report warning and error lines. This can make network requests. |

The JSON result includes the commit, SDK version, selected action, findings and pass status. Exit code 0 means the check passed, 1 means the command found a problem and 2 means the engine could not run the check. The operator requires `--trusted` before starting the engine. Each invocation removes its temporary clone on completion.

Use `factory package-probe ROOT SDK TASK --trusted` to check a copy of the current working tree, including local edits. That command takes the path to the Dart executable and reports command logs and changed files.
