# Runtime reference review

Review of the paths that `dart tools/checks/migration_audit.dart` reports after the removal of the Python and React version. A match can identify a call to an outside program, a historical value or a folder name. It does not mean that Software Factory needs the program.

| Area | Matched paths | Why it stays |
| --- | --- | --- |
| Starting and packaging | [tools/checks/check_portable.dart](../../tools/checks/check_portable.dart), [tools/start.dart](../../tools/start.dart) | The package check rejects files of the old version. The launcher explains that `--reference` no longer exists. |
| Environment records | [packages/factory_server/lib/src/operations/acceptance.dart](../../packages/factory_server/lib/src/operations/acceptance.dart), [packages/factory_server/lib/src/release/evidence.dart](../../packages/factory_server/lib/src/release/evidence.dart), [packages/factory_server/lib/src/automation/node_client.dart](../../packages/factory_server/lib/src/automation/node_client.dart), [packages/factory_server/lib/src/automation/nodes.dart](../../packages/factory_server/lib/src/automation/nodes.dart), [packages/factory_server/lib/src/release/reference_run.dart](../../packages/factory_server/lib/src/release/reference_run.dart), [extensions/factory_reports/lib/src/analysis/machines.dart](../../extensions/factory_reports/lib/src/analysis/machines.dart) | Reads and records the version of an installed interpreter in reports, and reads reports of the old version. Software Factory does not need the interpreter. |
| Stored history | [packages/factory_core/lib/src/history.dart](../../packages/factory_core/lib/src/history.dart), [packages/factory_server/lib/src/tooling/rehearsal.dart](../../packages/factory_server/lib/src/tooling/rehearsal.dart), [packages/factory_server/lib/src/runtime/soak.dart](../../packages/factory_server/lib/src/runtime/soak.dart) | Old command names, file digests and memory units identify historical data. |
| File recognition | [packages/factory_server/lib/src/tooling/portable.dart](../../packages/factory_server/lib/src/tooling/portable.dart), [packages/factory_server/lib/src/knowledge/retrieval.dart](../../packages/factory_server/lib/src/knowledge/retrieval.dart) | Finds the data folder of an old checkout and indexes source files of connected projects. |
| Environment filtering | [packages/factory_core/lib/src/process.dart](../../packages/factory_core/lib/src/process.dart) | Removes interpreter settings from child processes. |
| n8n storage | [compose/compose.n8n.yaml](../../compose/compose.n8n.yaml), [infrastructure/pi/compose.yaml](../../infrastructure/pi/compose.yaml) | The matched name is part of the data path of the n8n container. |

## How to verify a change

1. Run `dart tools/checks/migration_audit.dart --json` from the repository root for current paths and line numbers.
2. Add new paths to the table and check changed lines in existing paths.
3. For packages, follow the [platform procedure](../platforms/platform-acceptance.md) on the intended architecture. Reading the source cannot establish what an image contains.

The scanner is heuristic. It can identify direct process calls with literal executable names, including multiline calls. It cannot resolve arbitrary computed commands, downloaded tools or every form of embedded code.
