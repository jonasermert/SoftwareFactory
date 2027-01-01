# Check layout change and condition in Flutter forms

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart layout-session input.json
```

A minimum dimension for columns is stored per route. The measurement series contains logical pixels, text scaling and optionally the unusable hinge area. For fields only synthetic state identifiers are transferred. Comparison and simulation work on measurement data without generating device images.

Example of input.json

```json
{
  "pages": {
    "form": {
      "minColumn": 300
    }
  },
  "frames": [
    {
      "route": "form",
      "width": 340,
      "focus": "name",
      "fields": "hash-A",
      "scroll": 90,
      "widgets": []
    },
    {
      "route": "form",
      "width": 760,
      "hinge": [
        370,
        390
      ],
      "focus": "name",
      "fields": "hash-A",
      "scroll": 50,
      "maxScroll": 50,
      "widgets": [
        {
          "path": "Form/name",
          "left": 350,
          "width": 80
        }
      ]
    }
  ]
}
```
