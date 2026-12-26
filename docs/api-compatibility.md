# Check OpenAPI changes for Flutter clients per environment

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart api-compatibility input.json
```

For each environment, the previous and current specification is passed. The check saves both content checksums in the report. Mandatory status and permitted zero values are compared separately. Removed enum values are assigned to the callers named in consumers. Reference resolution follows local pointer chains without loading external files. Pages and delivery attempts are reproducible test inputs, not real network requests.

Example of input.json

```json
{
  "environment": "demo",
  "previous": {
    "paths": {},
    "components": {
      "schemas": {
        "Note": {
          "properties": {
            "tag": {
              "type": "string",
              "nullable": true,
              "enum": [
                "a",
                "b"
              ]
            }
          }
        }
      }
    }
  },
  "current": {
    "paths": {},
    "components": {
      "schemas": {
        "Note": {
          "required": [
            "tag"
          ],
          "properties": {
            "tag": {
              "type": "string",
              "enum": [
                "a"
              ]
            }
          }
        }
      }
    }
  },
  "consumers": {
    "Note.tag": [
      "notes"
    ]
  },
  "pages": [
    [
      1,
      2
    ],
    [
      2,
      3
    ]
  ],
  "deliveries": [
    [
      "a",
      {
        "v": 1
      }
    ],
    [
      "a",
      {
        "v": 1
      }
    ]
  ]
}
```
