# Test groups with expiration date and stop limits before rollout

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart staged-distribution input.json
```

Minimum size, observation time in hours and expiration time for each test group. The error rate counts affected sessions, not individual reports. An exceeded limit blocks all subsequent stages. The compatibility of the previous version requires a separate document with a suitable schema version. The report does not start a rollout.

Example of input.json

```json
{
  "now": "2026-12-20T14:00:00Z",
  "build": "v2",
  "previous": "v1",
  "schema": 3,
  "maxError": 0.1,
  "reader": {
    "build": "v1",
    "schema": 3,
    "opened": true
  },
  "groups": [
    {
      "name": "pilot",
      "channel": "demo",
      "start": "2026-12-20T10:00:00Z",
      "expires": "2026-12-21T10:00:00Z",
      "minimum": 1,
      "hours": 2,
      "feedback": [
        {
          "build": "v2",
          "channel": "demo",
          "at": "2026-12-20T12:00:00Z",
          "journey": "save",
          "session": "a",
          "error": true
        }
      ]
    },
    {
      "name": "next",
      "channel": "demo",
      "start": "2026-12-20T10:00:00Z",
      "expires": "2026-12-21T10:00:00Z",
      "minimum": 1,
      "hours": 2,
      "feedback": [
        {
          "build": "v2",
          "channel": "demo",
          "at": "2026-12-20T12:00:00Z",
          "journey": "save",
          "session": "a",
          "error": true
        }
      ]
    }
  ]
}
```
