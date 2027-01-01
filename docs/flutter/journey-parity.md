# Compare user journeys on Flutter targets

## Dispatch a new run

From the repository root, use a trusted adapter executable for each target you can run. Supply every agreed target in the plan even if a device is offline.

```sh
dart run packages/factory_cli/bin/factory.dart journey-run plan.json fixture.bin \
  web=/opt/qa/browser-adapter android=/opt/qa/android-bridge
```

Start from the example below. Remove `runs`, set the full 40-character lowercase Git revision and set `fixture` to the lowercase SHA-256 of the exact fixture bytes. Use matching target labels in the plan, actions and assignments. Give each target its own synthetic account. Labels start with a letter or digit and use at most 96 ASCII letters, digits, dots, underscores or hyphens. The limit is 12 targets, 100 steps and 1 MiB per input file.

Each executable receives one absolute argument, the path to `request.json`. Its working directory contains `fixture.bin`. The request contains `api`, `commit`, `target`, `nonce`, `fixture`, `account` and an ordered `steps` list of objects with `name` and `action`. The adapter must independently verify the running revision, API, target and fixture, execute the actions and return only the five matching scope fields plus `steps` on stdout as one JSON object. Return observed states in order, for example `"steps":[["open","ready"]]`. Exit zero on a valid observation, including a different state. Exit nonzero on adapter failure. Output over 64 KiB, timeout after five minutes, a different binding or a changed local copy invalidate the observation.

Only supply trusted local executables and non-sensitive fixtures. The per-target working directory and restricted environment do not sandbox code. A bridge must authenticate its own remote runner and verify device identity. A matching nonce alone cannot prove hardware execution. The [test adapter](../../packages/factory_server/test/fixtures/journey.dart) exercises this protocol locally.

- Exit 0 means every requested target produced the expected states.
- Exit 1 leaves incomplete or divergent targets open. Inspect `dispatch`, `targets` and `retry`. Add missing action mappings for unsupported targets before retrying.
- Exit 2 reports invalid inputs or setup. Check the digest, account separation and absolute executable paths.

## Compare existing attempts

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart journey-parity input.json
```

Use a different test account identifier per destination. The output does not contain account names. The order of the tests must be ascending per platform. Only stable synthetic state identifiers can be transmitted as results. retry lists targeted missing or deviant runs. This comparison reads saved attempts only. Human acceptance remains separate.

Example of input.json

```json
{
  "api": "v2",
  "commit": "abc",
  "fixture": "sample",
  "targets": {
    "android": {
      "account": "test-a"
    },
    "web": {
      "account": "test-b"
    }
  },
  "steps": [
    {
      "name": "open",
      "actions": {
        "web": "click",
        "android": "tap"
      },
      "expected": "ready"
    }
  ],
  "runs": {
    "web": [
      {
        "number": 1,
        "api": "v2",
        "fixture": "sample",
        "commit": "abc",
        "steps": [
          [
            "open",
            "error"
          ]
        ]
      }
    ]
  }
}
```
