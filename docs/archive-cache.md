# Package archives for offline steps

Use a verified JSON file with url and sha256 from a trusted package source. The hash must be known before downloading. The CLI does not load any project paths and does not unpack any archives.

```sh
dart run packages/factory_cli/bin/factory.dart archive-cache ../cache archive.json --allow-host pub.dev
dart run packages/factory_cli/bin/factory.dart archive-cache ../cache archive.json
```

The first call allows for this command the named HTTPS host. Forwarding, foreign hosts and checksum deviations are rejected. The second call does not allow a network connection and checks the local copy again. The step in phase 425 Determine the status of the entity as offline. A separately started process requires its own network restrictions.

The maximum archive size is 64 MiB. For the built-in reference package the existing limit is 1 MiB. Both paths stream the response to a private staging directory. A digest mismatch, interrupted stream, oversized body or competing destination leaves the existing entry untouched.
