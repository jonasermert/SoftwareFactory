# Inspect a local Flutter project

From the SoftwareFactory root, preview the quality checks for an app or a member of a monorepo. A local plan requires neither GitHub credentials nor a registered project.

```sh
dart run packages/factory_cli/bin/factory.dart plan --local ~/IdeaProjects/meine_app
dart run packages/factory_cli/bin/factory.dart plan --local ~/IdeaProjects/mein_monorepo --member apps/mobile
```

Inspect the selected package, working directories and commands in the plan. Packages with an example app and example tests may have separate checks for the example.

Only execute checks on a trusted, clean checkout. They can install dependencies and run project code with your account's permissions.

```sh
dart run packages/factory_cli/bin/factory.dart run --local ~/IdeaProjects/meine_app
```

Local mode does not grant GitHub, worker or publishing rights. Use a registered key and checkout to select a project-specific profile.
