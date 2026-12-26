# Calculate availability from measurement points with unknown periods

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart component-status input.json
```

Use the same time unit for start, end and ttl. A measuring point shall be valid until the next event or expiry of its validity at the most. Availability refers only to known periods. The full edition is internal. Only the public field contains shared text. A change after confirmation removes the text from the preview. The local exam does not publish anything.

Example of input.json

```json
{
  "start": 0,
  "end": 120,
  "ttl": 30,
  "components": {
    "backend": {
      "owner": "ops",
      "features": [
        "save"
      ],
      "points": [
        [
          0,
          "up"
        ],
        [
          60,
          "down"
        ],
        [
          80,
          "up"
        ]
      ]
    }
  },
  "incidents": [
    {
      "id": "internal",
      "components": [
        "backend"
      ],
      "notes": "private",
      "public": "Saving delayed"
    }
  ]
}
```
