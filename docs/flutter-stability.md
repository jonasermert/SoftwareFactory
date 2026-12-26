# Evaluate unstable tests by environment and type of defect

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart suite-stability input.json
```

The order of runs in runs determines the course. Commit, SDK, Platform and Fixture are separated for each test. Only failed and passed tests are included in the sample. The edition records the original order and two repeat proposals. The calculated sequence serves for renewed test planning. The tool does not start a test process. Common write paths are test instructions, no proven simultaneous accesses.

Example of input.json

```json
{
  "date": "2026-12-20",
  "minimum": 2,
  "quarantine": {
    "load": "2026-12-19"
  },
  "runs": [
    {
      "id": "0",
      "order": [
        "save",
        "load"
      ],
      "seed": 7,
      "commit": "abc",
      "sdk": "3",
      "platform": "linux",
      "fixture": "v1",
      "host": "local",
      "results": {
        "load": "passed",
        "save": "timeout"
      },
      "writes": {
        "a": [
          "db"
        ],
        "b": [
          "db"
        ]
      },
      "open": [
        [
          "save",
          1,
          0
        ]
      ]
    },
    {
      "id": "1",
      "order": [
        "save",
        "load"
      ],
      "seed": 7,
      "commit": "abc",
      "sdk": "3",
      "platform": "linux",
      "fixture": "v1",
      "host": "local",
      "results": {
        "load": "assertion",
        "save": "timeout"
      },
      "writes": {
        "a": [
          "db"
        ],
        "b": [
          "db"
        ]
      },
      "open": [
        [
          "save",
          1,
          0
        ]
      ]
    }
  ]
}
```
