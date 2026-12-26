# Try the factory with a disposable project

From the repository root, create a practice board with two cards for SoftwareFactory. Use a new directory outside the checkout.

```sh
dart run packages/factory_cli/bin/factory.dart first-run ../factory-demo --project softwarefactory
```

Omit `--project` for the default project or use another available key from `config/projects.yaml`. The command checks the project before creating the directory and refuses to replace an existing directory. It does not open GitHub issues or change the target project's source code.
