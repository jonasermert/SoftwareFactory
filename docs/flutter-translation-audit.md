# Check ARB sources per Flutter package and language change

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart arb-review input.json
```

Per package the contents of the l10n configuration and the ARB documents are passed. The check compares simple parameters and their metadata, marks missing keys and checks for missing other branches. The time comparison needs an offset. Amounts of money handed over as decimal text. The edition separates commercial rounding from formatting for German or English. state contains status checksums before and after a language change. No full ICU execution.

Example of input.json

```json
{
  "packages": {
    "app": {
      "l10n": {
        "template-arb-file": "app_en.arb"
      },
      "files": {
        "lib/l10n/app_en.arb": {
          "title": "Hi {name}",
          "save": "Save",
          "@title": {
            "placeholders": {
              "name": {
                "type": "String"
              }
            }
          }
        },
        "lib/l10n/app_de.arb": {
          "title": "Hello {name}",
          "@title": {
            "placeholders": {
              "name": {
                "type": "String"
              }
            }
          }
        }
      }
    }
  },
  "instant": "2026-03-29T23:30:00+00:00",
  "zones": [
    "UTC",
    "Europe/Berlin"
  ],
  "decimals": 2,
  "locale": "en-US",
  "amount": "1234.565",
  "state": [
    "state-hash",
    "state-hash"
  ]
}
```
