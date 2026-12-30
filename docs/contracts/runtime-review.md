# Runtime reference review

Review of the paths that `dart tools/migration_audit.dart` reports after the removal of the Python and React version. A match can identify a call to an outside program, a historical value or a folder name. It does not mean that Software Factory needs the program.

| Area | Matched paths | Why it stays |
| --- | --- | --- |
| Starting and packaging | [tools/check_portable.dart](../../tools/check_portable.dart), [tools/start.dart](../../tools/start.dart) | The package check rejects files of the old version. The launcher explains that `--reference` no longer exists. |
| Environment records | [packages/factory_server/lib/src/acceptance.dart](../../packages/factory_server/lib/src/acceptance.dart), [packages/factory_server/lib/src/evidence.dart](../../packages/factory_server/lib/src/evidence.dart), [packages/factory_server/lib/src/node_client.dart](../../packages/factory_server/lib/src/node_client.dart), [packages/factory_server/lib/src/nodes.dart](../../packages/factory_server/lib/src/nodes.dart), [packages/factory_server/lib/src/reference_run.dart](../../packages/factory_server/lib/src/reference_run.dart), [extensions/factory_reports/lib/src/machines.dart](../../extensions/factory_reports/lib/src/machines.dart) | Reads and records the version of an installed interpreter in reports, and reads reports of the old version. Software Factory does not need the interpreter. |
| Stored history | [packages/factory_core/lib/src/history.dart](../../packages/factory_core/lib/src/history.dart), [packages/factory_server/lib/src/rehearsal.dart](../../packages/factory_server/lib/src/rehearsal.dart), [packages/factory_server/lib/src/soak.dart](../../packages/factory_server/lib/src/soak.dart) | Old command names, file digests and memory units identify historical data. |
| File recognition | [packages/factory_server/lib/src/portable.dart](../../packages/factory_server/lib/src/portable.dart), [packages/factory_server/lib/src/retrieval.dart](../../packages/factory_server/lib/src/retrieval.dart) | Finds the data folder of an old checkout and indexes source files of connected projects. |
| Environment filtering | [packages/factory_core/lib/src/process.dart](../../packages/factory_core/lib/src/process.dart) | Removes interpreter settings from child processes. |
| n8n storage | [compose.n8n.yaml](../../compose.n8n.yaml), [infrastructure/pi/compose.yaml](../../infrastructure/pi/compose.yaml) | The matched name is part of the data path of the n8n container. |

## How to verify a change

1. Run `dart tools/migration_audit.dart --json` from the repository root for current paths and line numbers.
2. Add new paths to the table and check changed lines in existing paths.
3. For packages, follow the [platform procedure](../platform-acceptance.md) on the intended architecture. Reading the source cannot establish what an image contains.

The scanner is heuristic. It can identify direct process calls with literal executable names, including multiline calls. It cannot resolve arbitrary computed commands, downloaded tools or every form of embedded code.
