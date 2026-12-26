# Select Flutter SDK by Host

In hosts.json Provide the permitted origin names for operating system and architecture. The keys correspond to the result of platform.system() and platform.machine().

```json
{"Darwin/arm64":["stable"],"Windows/AMD64":["stable"],"Linux/x86_64":["ci"]}
```

```sh
dart run packages/factory_cli/bin/factory.dart toolchain --sdk stable=/opt/flutter --host-origins hosts.json --lock pair.json --cache /tmp/flutter-cache ../app-a ../app-b
```

The first call only generates the lock file. On a trusted host with prepared offline caches, add the same call to --build. Subsequent amendment of the policy prevents the start. both_passed distinguishes two successful builds from two same error codes. seconds_delta is the duration of the second run minus the duration of the first run.
