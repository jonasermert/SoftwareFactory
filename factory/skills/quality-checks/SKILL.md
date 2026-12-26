---
name: quality-checks
description: Use during implementation, independent review and handoff to record evidence for one HEAD.
---
# Local tests

Before each call, check the project mapping, the diff and the available tools.
Only use an isolated checkout without production access. Executing commands individually.
Stop in case of errors, note follow-up steps as skipped.

| Project | Order of the project master |
|---|---|
| Factory | `flutter pub get --enforce-lockfile`, `dart run packages/factory_cli/bin/factory.dart doctor`, `dart run packages/factory_cli/bin/factory.dart plan softwarefactory .`, then `dart run packages/factory_cli/bin/factory.dart run softwarefactory .` on a clean trusted commit. Keep reference checks separate for release review. |
| Flutter | `flutter --version`, `flutter pub get`, `dart format --output=none --set-exit-if-changed .`, `flutter analyze --fatal-infos`, `flutter test --coverage` |
| Dart | `dart --version`, `dart pub get`, `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos`, `dart test` |

Complete the tests from project routing. No publication, no signing.
Report per step List, command, exit code, time and the tested SHA.
Capture missing SDKs as a blockade. Re-check with changed head.
The reviewer compares the report to the diff and does not name repeated examinations.

Apply evidence-policy for agreed suites, coverage and security. For failed
checks report a redacted signature, attempt count and the first failing
command. Apply repair-policy only on a dispatched retry. For an approved
Markdown-only edit, check links, headings, examples and scope without SDK builds.
