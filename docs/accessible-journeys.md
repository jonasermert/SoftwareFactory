# Anonymize semantic trees and compare keyboard paths per route

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart semantics-review input.json
```

Synthetic nodes, target and actual order as well as dialogue events transferred per route. In the report, local numbers appear instead of the node IDs. Field values and texts are omitted. Use only neutral route names. The evaluation processes recorded events and does not replace a screen reader or device sample.

Example of input.json

```json
{
  "pages": [
    {
      "route": "/edit",
      "nodes": [
        {
          "id": "a",
          "role": "password",
          "actions": [
            "edit"
          ]
        },
        {
          "id": "b",
          "role": "button",
          "label": "Save",
          "actions": [
            "tap"
          ]
        }
      ],
      "expected": [
        "a",
        "b"
      ],
      "actual": [
        "a",
        "b"
      ],
      "dialogs": [
        {
          "opener": "b",
          "inside": [
            "ok"
          ],
          "during": [
            "ok"
          ],
          "after": "b"
        }
      ],
      "motion": {
        "normal": "ready",
        "reduced": "ready",
        "animated": false
      }
    }
  ]
}
```
