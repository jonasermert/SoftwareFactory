# Shared design values as Flutter ThemeExtension and Tailwind CSS

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart theme-tokens input.json
```

For light and dark themes, color rolls, text style, spacings and radii are derived from the same input. dart contains the source code for both ThemeData functions and the extension, css separate tailwind blocks. Before taking over, check blocked. The tests verify the generated texts and contrast values. The generated dart was not compiled with Flutter.

Example of input.json

```json
{
  "brand": {
    "ink": "#131313",
    "paper": "#ffffff",
    "orange": "#ff862e",
    "rust": "#993400"
  },
  "spacing": {
    "gap": 8
  },
  "radii": {
    "card": 12
  },
  "fonts": {
    "body": [
      16,
      400
    ]
  },
  "modes": {
    "light": {
      "text": "ink",
      "background": "paper",
      "accent": "orange",
      "focus": "rust"
    },
    "dark": {
      "text": "paper",
      "background": "ink",
      "accent": "orange",
      "focus": "orange"
    }
  },
  "states": {
    "button": {
      "normal": "accent",
      "focused": "focus"
    }
  },
  "changed": [
    "accent"
  ],
  "uses": {
    "button": [
      "accent"
    ],
    "form": [
      "button"
    ]
  }
}
```
