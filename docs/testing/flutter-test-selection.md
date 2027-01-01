# Connect Flutter Test Events and LCOV Data for Test Selection

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart flutter-selection input.json
```

For events, read the JSON events of a single Flutter test run as a list. coverage contains the separately measured LCOV output for each suite ID and test ID. An aggregated report cannot replace this assignment. With unknown coverage, dynamic calls, critical paths and deviant revision, the full suite is recommended. The identifier refers only to the respective run.

Example of input.json

```json
{
  "root": "/project",
  "commit": "abc",
  "coverageCommit": "abc",
  "events": [
    {
      "type": "testStart",
      "test": {
        "id": 1,
        "suiteID": 0
      }
    },
    {
      "type": "testDone",
      "testID": 1,
      "result": "success"
    },
    {
      "type": "testStart",
      "test": {
        "id": 2,
        "suiteID": 0
      }
    },
    {
      "type": "testDone",
      "testID": 2,
      "result": "failure"
    }
  ],
  "coverage": {
    "0:1": "SF:/project/lib/a.dart\nDA:1,1\nend_of_record",
    "0:2": "SF:lib/b.dart\nDA:1,1\nend_of_record"
  },
  "changed": [
    "lib/helper.dart"
  ],
  "imports": {
    "lib/a.dart": [
      "lib/helper.dart"
    ]
  },
  "critical": [
    "lib/auth/*"
  ]
}
```
