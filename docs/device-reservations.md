# Sharing Android test devices after failure only after cleaning

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart device-reservations input.json
```

For local occupancy planning, enter devices with aliases, API levels, shared ABIs and test release. Evaluate the event log in chronological order. After failure or deadline, a confirmed clean event must be present. The output contains only event positions and aggregated counters. Planning does not execute ADB commands and does not lock physical devices.

Example of input.json

```json
{
  "devices": [
    {
      "alias": "test-device",
      "approved": true,
      "api": 35,
      "abis": [
        "arm64-v8a"
      ]
    }
  ],
  "events": [
    {
      "at": "2026-12-20T08:00:00Z",
      "action": "reserve",
      "until": "2026-12-20T09:00:00Z",
      "job": "j1",
      "alias": "test-device",
      "minApi": 33,
      "abi": "arm64-v8a"
    },
    {
      "at": "2026-12-20T08:05:00Z",
      "action": "failure",
      "job": "j1",
      "alias": "test-device"
    }
  ]
}
```
