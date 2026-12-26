# Dart-Client local generate

A trusted OpenAPI generator JAR, Java and a local OpenAPI-3-Provide JSON file. External $ref-Referrals are rejected. Use only verified contracts and tools, as the Java process runs with local user rights.

```sh
dart run packages/factory_cli/bin/factory.dart generate-dart-client api.json generator.jar ../client-next --version "$VERSION" --sha "$SHA256" --baseline ../client-current
```

The destination folder must be new. The CLI creates two separate copies and compares their file lists and SHA-256-Values. For text files, CRLF line ends are standardized for comparison. A deviating result prevents the takeover. In Phase 298 of Web and Windows use the two file directories as an association of file name and hash.
