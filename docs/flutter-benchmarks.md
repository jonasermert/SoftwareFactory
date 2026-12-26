# Compare Flutter measurement series by device, user journey and start mode

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart frame-budgets input.json
```

Per run, enter time values in milliseconds and memory values in uniform bytes. The first appearance of each commit sets the order. frames contains pairs of UI and raster duration. memory contains the baseline value and at least ten other measurements. Comparisons apply only to the same device identifier, frame rate, travel and start mode. The report does not measure hardware itself.

Example of input.json

```json
{
  "limits": {
    "interactive": 450,
    "slow": 0
  },
  "runs": [
    {
      "commit": "a",
      "device": "phone",
      "mode": "cold",
      "scenario": "home",
      "firstMs": 350,
      "interactiveMs": 500,
      "frames": [
        [
          8,
          10
        ],
        [
          14,
          9
        ]
      ],
      "memory": [
        1,
        2,
        2,
        2,
        2,
        2,
        2,
        2,
        2,
        2,
        2
      ],
      "cache": [
        1,
        2,
        3
      ],
      "hz": 60
    },
    {
      "commit": "b",
      "device": "phone",
      "mode": "cold",
      "scenario": "home",
      "firstMs": 350,
      "interactiveMs": 400,
      "frames": [
        [
          8,
          10
        ],
        [
          14,
          9
        ]
      ],
      "memory": [
        1,
        2,
        2,
        2,
        2,
        2,
        2,
        2,
        2,
        2,
        2
      ],
      "cache": [
        1,
        2,
        3
      ],
      "hz": 60
    }
  ]
}
```
