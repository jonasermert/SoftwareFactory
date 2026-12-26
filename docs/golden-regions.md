# Spatially group deviations in Flutter-Goldens and limit masks

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart golden-regions input.json
```

For before and after, enter a rectangular matrix with integer pixel values. regions containing left upper corner, width, height and number of contiguous deviations. The area proportion of masked pixels is checked over the unification surface. A documented consent must relate to the returned digest. There is no automatic publication or identity verification.

Example of input.json

```json
{
  "before": [
    [
      0,
      0,
      0
    ],
    [
      0,
      0,
      0
    ],
    [
      0,
      0,
      0
    ]
  ],
  "after": [
    [
      1,
      1,
      0
    ],
    [
      0,
      0,
      0
    ],
    [
      0,
      0,
      1
    ]
  ],
  "profile": {
    "fonts": "hash",
    "renderer": "skia",
    "density": 2
  },
  "candidateProfile": {
    "fonts": "hash",
    "renderer": "skia",
    "density": 2
  },
  "author": "design",
  "maskLimit": 0.2,
  "masks": []
}
```
