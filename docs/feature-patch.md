# From local Flutter project to patch

In the Factory directory for a trusted app, specify a feature, issue number and new destination outside of the project.

```sh
dart run packages/factory_cli/bin/factory.dart feature-patch ../my_app Inbox 42 ../entwurf
git -C ../my_app apply --check ../entwurf/feature.patch
```

The output contains feature.patch and report.json. The report links task, git commit, generated tree, file list and SHA-256. The generator uses only checked-in files. For a local revision --edits add a JSON file that maps selected generated dart paths to their full new content. Use a new destination folder for each revision.

A second clone checks application and withdrawal. This confirms the reproducibility of the diff. Integration into the app, SDK tests and professional approval remain separate steps.
