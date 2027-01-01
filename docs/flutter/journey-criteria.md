# Requirements from GitHub issues to tie testable user journeys

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart journey-criteria input.json
```

Each performable step combines issue numbers, a criterion, a negative test and examples. The fields under revisions identify the exact status. After the test has been completed, adopt the confirmed values in approved. results required revision, passed and negativePassed. The local audit evaluates the transferred decisions without granting clearances.

Example of input.json

```json
{
  "issues": [
    17
  ],
  "steps": [
    {
      "id": "open",
      "issues": [
        17
      ],
      "journey": "notes",
      "criterion": "List visible",
      "negative": "Error without network",
      "demo": "Load demo",
      "examples": [
        {
          "input": "offline",
          "output": "message"
        }
      ],
      "alternatives": [
        {
          "effort": 2,
          "rollback": "disable"
        }
      ]
    }
  ]
}
```

## Run a reviewed demonstration

Use `journey-criteria` to review the intended behavior before execution. For a live demonstration, supply the operator's separate record of accepted step revisions. A request cannot include saved results or approve itself.

```sh
dart run packages/factory_cli/bin/factory.dart journey-criteria criteria.json
dart run packages/factory_cli/bin/factory.dart journey-demo criteria.json approvals.json fixture.bin \
  web=/opt/qa/web-adapter desktop=/opt/qa/desktop-adapter
```

The demonstration format adds a one-based `position` and an identical `scope` on each goal. Use full commit and fixture digests. Give every step one positive and one negative example in that order. Each must define a separate action for every target. The following test case uses the exact fixture bytes `{"click":"ready","tap":"ready","error":"blocked"}` followed by a single LF. Use the [test adapter](../../packages/factory_server/test/fixtures/journey.dart) for a local protocol rehearsal only.

```json
{
  "issues": [
    1067
  ],
  "steps": [
    {
      "id": "open",
      "position": 1,
      "issues": [
        1067
      ],
      "journey": "card",
      "criterion": "Ready when available",
      "negative": "Show a blocked result on failure",
      "demo": "Open the same fixture in two adapters",
      "scope": {
        "commit": "7985c3dbafec8c52d28d787c7028a52f4e08a554",
        "fixture": "391630e8667e281d127aa55d3d192b4c4d7d132140cdcd997f1a174abc6c534e",
        "api": "v2",
        "targets": {
          "web": {
            "account": "sample-a"
          },
          "desktop": {
            "account": "sample-b"
          }
        }
      },
      "examples": [
        {
          "input": {
            "case": "positive",
            "actions": {
              "web": "click",
              "desktop": "tap"
            }
          },
          "output": "ready"
        },
        {
          "input": {
            "case": "negative",
            "actions": {
              "web": "error",
              "desktop": "error"
            }
          },
          "output": "blocked"
        }
      ]
    }
  ]
}
```

The reviewer keeps an ID-to-revision object such as `{"open":"<accepted step digest>"}` outside the submitted input. Compare the content with the intended change before storing a revision. The digest identifies the step. It does not authenticate the reviewer. Protect this file and the selected local executables independently. Never generate approvals automatically in a production run.

A missing criterion, a contradiction, changed examples, a reordered or missing step, or a stale approval stops execution before dispatch. The [runner protocol](journey-parity.md) passes only the selected account and actions to each worker. The report binds the result to the original order digest and step revisions. The entire demonstration must match on every target. On a mismatch, inspect the first affected step, for example `open.negative`. This check never authorizes a release.
