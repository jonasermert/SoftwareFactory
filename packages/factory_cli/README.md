# Factory CLI

Run from the repository root with the pinned Flutter SDK and Git on PATH.

```bash
export FACTORY_ROOT="$PWD"
flutter pub get --enforce-lockfile
dart analyze packages
dart run packages/factory_cli/bin/factory.dart doctor
dart run packages/factory_cli/test/smoke.dart
```

The smoke test clones the current local commit into a temporary directory. It exercises the native plan offline and needs a complete checkout and a populated Pub cache. It leaves remote branches untouched.

The CLI shares `factory_core` through the root Pub workspace. Doctor, the dashboard and Factory plans use Dart by default. Pass `--reference` to compare with the older engine. Install Python 3.12 and `requirements-dev.txt` for reference runs. Set `FACTORY_STATE` to a separate directory for trials.

[Operation, installation and examples](../../README.md)

## Local Flutter preview

From the repository root, preview a nested Flutter app or package without registering it or creating a Git repository.

```bash
dart run packages/factory_cli/bin/factory.dart plan --local /path/to/checkout --member apps/demo
```

The preview reads the selected manifest and validates Factory policy. It lists commands with status `skipped` and creates no profile or run history. The explicit `FACTORY_ROOT` may point to a policy directory containing only `config/settings.yaml` for this read-only operation. Automatic root discovery, registered projects and actual runs still require the regular Factory installation. Run the package tests with `(cd packages/factory_cli && dart test)`.

## Offline reports

Resolve the workspace once with the pinned Flutter SDK. Run `dart run packages/factory_cli/bin/factory.dart COMMAND FILE.json` at the repository root or use the compiled `factory` with its matching server bundle. Each of the following commands reads a JSON object and emits a JSON report. Invalid inputs return exit code 2. A successful evaluation can still report blockers. These commands do not call providers or publish changes.

| Subject | Commands |
| --- | --- |
| API and journeys | `api-compatibility`, `journey-criteria`, [`journey-demo`](../../docs/journey-criteria.md), [`journey-run`](../../docs/journey-parity.md), `journey-parity`, `route-replay` |
| Design and performance | `frame-budgets`, `semantics-review`, `theme-tokens` |
| Project operations | `component-status`, `error-groups`, `github-review-state`, `integration-waves`, `worker-scope` |
| Testing and rollout | `device-reservations`, `flutter-selection`, `golden-regions`, `layout-session`, `library-map`, `staged-distribution`, `suite-stability` |

For each former `scripts.module_name` in this table the command name uses hyphens in place of underscores. The input schema is unchanged. For example, use the `request` of `api_compatibility` in [the API fixture](../../extensions/factory_reports/test/api_cases.json) as the file contents for `factory api-compatibility FILE.json`.

A separate [worker bundle command](../../docs/worker-bundle.md) stages committed files in a new directory. Check the revision and the full plan before approving its digest.

## Diagnostics, storage and planning

`factory android-rehearsal PLAN --avd NAME --trusted [--rounds N] [--port NUMBER]` is new in Dart. See the [Android rehearsal](../../docs/android-rehearsal.md).

| Previous Python module under `scripts` | Dart invocation |
| --- | --- |
| `adb_profile` | [`factory device adb-profile --approved-test-device SERIAL --screen compact`](../../docs/adb-profile.md) |
| `analyzer_diff` | `factory analyzer-diff BASE.json HEAD.json` |
| `arb_review` | `factory arb-review FILE` |
| `automation_costs` | [`factory automation-costs EXPORT`](../../docs/automation-costs.md) |
| `git_pages` | `factory git-pages ROOT [--cursor CURSOR] [--limit N]` |
| `order_sizes` | [`factory order-sizes BOARD`](../../docs/profile-drill.md) |
| `patch_cost` | [`factory patch-cost FOLDER OBSERVATIONS`](../../docs/pilot-cost-report.md) |
| `phase_queue` | [`factory phase-queue EXPORT`](../../docs/phase-queue.md) |
| `portfolio_plan` | [`factory portfolio-plan SNAPSHOT ROLE PLATFORM`](../../docs/portfolio-plan.md) |
| `profile_drill` | [`factory profile-drill BACKUP SHA256 [--live BOARD]`](../../docs/profile-drill.md) |
| `sqlite_reader_probe` | [`factory sqlite-reader DATABASE PLAN`](../../docs/sqlite-reader.md) |
| `verify_closeout` | [`factory verify-closeout EXPORT [--register CSV]`](../../docs/closeout/README.md) |

Use only an explicitly approved test device. Preserve the existing local key when comparing aliases. Check a backup against its independently recorded digest before rehearsal. Keep the original profile untouched.

## Development tools

Use trusted checkouts for builds and tests. The Flutter isolation commands require an explicit SDK directory. Keep an existing host baseline when moving to the Dart command. For signed delivery, device access and release evidence, use the appropriate platform-specific acceptance procedure.

| Previous Python module under `scripts` | Dart invocation |
| --- | --- |
| `apple_evidence` | `factory apple-evidence resolve ROOT [--scheme NAME]`<br>`factory apple-evidence failures TREE MAPPING` |
| `apple_probe` | `factory apple-probe ROOT RUNTIME DEVICE [--scheme NAME] [--language CODE] [--region CODE] [--test PATH]` |
| `archive_cache` | `factory archive-cache CACHE ENTRY [--allow-host HOST]` |
| `browser_journey` | [`dart run packages/factory_browser/bin/journey.dart BEFORE AFTER PLAN`](../../docs/browser-journey.md) |
| `candidate_clones` | `factory candidate-clones ROOT BASE HEAD... [--test]` |
| `dev_cycle` | `factory dev-cycle ROOT [--run FLUTTER_SDK] [--debounce-ms N]` |
| `emulator_test` | `factory emulator-test ROOT --avd NAME --snapshot NAME --test PATH [--port NUMBER]` |
| `feature_patch` | `factory feature-patch ROOT TERM ISSUE NEW_DIRECTORY [--edits FILE]` |
| `flutter_container` | `factory flutter-container PACKAGE IMAGE@sha256:DIGEST [--cores N] [--memory MIB] [--seconds N] [--run]` |
| `flutter_host` | `factory flutter-host LABEL PACKAGE... --out FILE [--baseline FILE] [--allow-pub-download]` |
| `generate_dart_client` | `factory generate-dart-client SPEC TRUSTED_JAR NEW_DIR --version VERSION --sha SHA256 [--baseline DIR]` |
| `golden_patch` | `factory golden-patch ROOT NEW_PATCH PNG...` |
| `local_test_run` | `factory local-test-run PACKAGE OUTPUT [--seconds N] [--cpu-seconds N --memory-mib N]` |
| `monorepo_workers` | `factory monorepo-workers ROOT PLAN --sdk FLUTTER_SDK [--workers N]` |
| `mutation_check` | `factory mutation-check ROOT SOURCE LINE... --sdk FLUTTER_SDK` |
| `open_diagnostic` | `factory open-diagnostic ROOT REPORT [--editor cursor|code]` |
| `repeat_flutter` | `factory repeat-flutter ROOT PLAN --sdk FLUTTER_SDK` |
| `template_history` | `factory template-history record PROJECT BASE`<br>`factory template-history export PROJECT BASE NEXT... --out NEW_DIR [--interactive]` |
| `toolchain` | `factory toolchain --sdk ORIGIN=ABS_PATH --lock FILE [--cache DIR] [--host-origins FILE] [--build] A B` |
| `variant_build` | `factory variant-build ROOT PLAN ROLE TARGET [--run FLUTTER_SDK]` |
| `workspace_review` | `factory workspace-review ROOT PLAN` |
