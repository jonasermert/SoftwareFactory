# Repeat the test selection

For a trustworthy project with local Flutter and pre-warmed pub cache `dart run packages/factory_cli/bin/factory.dart repeat-flutter ../app plan.json --sdk /opt/flutter`. The checks shall use the checked-in status.

The plan includes project, seed, minimum (2 until 20 Repetitions), paths as assignment of test identifiers to test files and selection from the Dart test selection report. Under selection, additionally enter the corresponding project key as a project. The tool compares the commit ID to HEAD and checks that all repetitions use the same lock file.

The last runs repeat the same selection first with identical seed and once with the next seed. In case of open risks, critical changes or missing assignment, the full test suite starts. The report records the actual seeds and exit codes used.
