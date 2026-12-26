# Group Flutter errors by build, component and affected sessions

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart error-groups input.json
```

Per Event Build, Synthetic Session Identifier, Error Class, Component and Pass Frames. The output does not contain raw frames or session identifiers. Symbols are from a transferred address table per build. Unknown builds and non-resolvable events remain separate. Grouping is a heuristic. For confirmation under tests, specify test ID for each signature and before and after with build and result.

Example of input.json

```json
{
  "previous": "a",
  "current": "b",
  "events": [
    {
      "session": "test-1",
      "build": "b",
      "component": "notes",
      "type": "StateError",
      "async": true,
      "frames": [
        "/Users/sample/app/lib/a.dart:10:2",
        "0xff"
      ]
    },
    {
      "session": "test-1",
      "build": "b",
      "component": "notes",
      "type": "StateError",
      "async": true,
      "frames": [
        "C:\\Users\\other\\a.dart:1:2",
        "0xff"
      ]
    }
  ],
  "symbols": {
    "b": {
      "0xff": "lib/state.dart:4"
    }
  }
}
```
