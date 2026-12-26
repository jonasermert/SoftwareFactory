# Flutter navigation with registration, tab change and deregistration

In the root directory of the factory.

```sh
dart run packages/factory_cli/bin/factory.dart route-replay input.json
```

Imported route maps are checked for ambiguity and cyclic redirects. The local test adapter keeps a history for each tab and removes private entries from all tabs when logging out. Events are simulated. The report contains the paths used, so use only synthetic identifiers.

Example of input.json

```json
{
  "routes": {
    "/": {},
    "/login": {},
    "/notes/:id": {
      "integers": [
        "id"
      ],
      "private": true
    }
  },
  "login": "/login",
  "tabs": {
    "a": "/",
    "b": "/"
  },
  "initialTab": "a",
  "events": [
    {
      "op": "cold",
      "path": "/notes/42"
    },
    {
      "op": "login"
    },
    {
      "op": "tab",
      "tab": "b"
    },
    {
      "op": "open",
      "path": "/notes/3"
    },
    {
      "op": "logout"
    },
    {
      "op": "tab",
      "tab": "a"
    }
  ]
}
```
